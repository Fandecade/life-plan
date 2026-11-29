import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'sync_api.dart';
import 'sync_hook.dart';
import 'sync_models.dart';
import 'sync_outbox.dart';

/// 单个实体的同步落点：应用远端变更 / 读取本地原始 JSON / 列出全部本地数据。
class SyncTarget {
  const SyncTarget({
    required this.apply,
    required this.localPayload,
    required this.allLocalJson,
  });

  final Future<void> Function(Map<String, dynamic> json, bool deleted) apply;
  final String? Function(String id) localPayload;
  final List<Map<String, dynamic>> Function() allLocalJson;
}

/// 同步编排：登录态、outbox 推送、增量拉取、冲突与自动同步。
class SyncController extends ChangeNotifier {
  SyncController({
    required Box<dynamic> settings,
    required SyncOutbox outbox,
    required Box<String> conflictsBox,
    required Map<String, SyncTarget> targets,
    SyncApi? api,
  }) : _settings = settings,
       _outbox = outbox,
       _conflictsBox = conflictsBox,
       _targets = targets,
       _api = api ?? SyncApi(baseUrl: 'http://127.0.0.1:8787');

  static const String _kBaseUrl = 'sync.baseUrl';
  static const String _kAccessToken = 'sync.accessToken';
  static const String _kRefreshToken = 'sync.refreshToken';
  static const String _kUserId = 'sync.userId';
  static const String _kEmail = 'sync.email';
  static const String _kDeviceId = 'sync.deviceId';
  static const String _kBoundUserId = 'sync.boundUserId';
  static const String _kLastPulled = 'sync.lastPulledVersion';
  static const String _kLastSyncedAt = 'sync.lastSyncedAt';

  final Box<dynamic> _settings;
  final SyncOutbox _outbox;
  final Box<String> _conflictsBox;
  final Map<String, SyncTarget> _targets;
  final SyncApi _api;

  String _baseUrl = 'http://127.0.0.1:8787';
  String _accessToken = '';
  String _refreshToken = '';
  String _userId = '';
  String _email = '';
  String _deviceId = '';
  String _boundUserId = '';
  int _lastPulledVersion = 0;
  DateTime? _lastSyncedAt;
  bool _busy = false;
  String? _error;
  Timer? _debounce;

  String get baseUrl => _baseUrl;
  String get email => _email;
  String get userId => _userId;
  bool get isLoggedIn => _userId.isNotEmpty && _accessToken.isNotEmpty;
  bool get busy => _busy;
  String? get error => _error;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  int get pendingCount => _outbox.count;
  int get conflictCount => _conflictsBox.length;
  String get boundUserId => _boundUserId;
  bool get hasBoundOtherAccount =>
      _boundUserId.isNotEmpty && _boundUserId != _userId;

  Future<void> load() async {
    _baseUrl = '${_settings.get(_kBaseUrl) ?? _baseUrl}'.trim();
    _accessToken = '${_settings.get(_kAccessToken) ?? ''}';
    _refreshToken = '${_settings.get(_kRefreshToken) ?? ''}';
    _userId = '${_settings.get(_kUserId) ?? ''}';
    _email = '${_settings.get(_kEmail) ?? ''}';
    _deviceId = '${_settings.get(_kDeviceId) ?? ''}';
    _boundUserId = '${_settings.get(_kBoundUserId) ?? ''}';
    _lastPulledVersion = (_settings.get(_kLastPulled) as num?)?.toInt() ?? 0;
    final String syncedAt = '${_settings.get(_kLastSyncedAt) ?? ''}';
    _lastSyncedAt = DateTime.tryParse(syncedAt);
    _api.baseUrl = _baseUrl;
    SyncHook.attach(_outbox);
    SyncHook.enabled = isLoggedIn;
    notifyListeners();
  }

  Future<void> setBaseUrl(String value) async {
    _baseUrl = value.trim().isEmpty ? _baseUrl : value.trim();
    _api.baseUrl = _baseUrl;
    await _settings.put(_kBaseUrl, _baseUrl);
    notifyListeners();
  }

  /// 登录；本地已绑定其他账号时拒绝，避免两个账号串数据。
  Future<void> login(String email, String password) async {
    final SyncAuth auth = await _api.login(email.trim(), password);
    await _bind(auth);
  }

  Future<void> register(String email, String password) async {
    final SyncAuth auth = await _api.register(email.trim(), password);
    await _bind(auth);
  }

  Future<void> _bind(SyncAuth auth) async {
    if (_boundUserId.isNotEmpty && _boundUserId != auth.userId) {
      throw const SyncApiException(
        '本地数据已绑定其他账号。请先导出备份并清空本地数据后再切换账号',
      );
    }
    _userId = auth.userId;
    _email = auth.email;
    _accessToken = auth.accessToken;
    _refreshToken = auth.refreshToken;
    if (_boundUserId.isEmpty) {
      _boundUserId = auth.userId;
      await _settings.put(_kBoundUserId, _boundUserId);
    }
    await _settings.put(_kUserId, _userId);
    await _settings.put(_kEmail, _email);
    await _settings.put(_kAccessToken, _accessToken);
    await _settings.put(_kRefreshToken, _refreshToken);
    SyncHook.enabled = true;
    notifyListeners();
    // 首次登录：先把本地已有数据排队上传，再拉远端。
    if (_lastPulledVersion == 0) {
      await _enqueueAllLocal();
    }
    await syncNow();
  }

  Future<void> logout() async {
    _userId = '';
    _email = '';
    _accessToken = '';
    _refreshToken = '';
    _lastPulledVersion = 0;
    await _settings.put(_kUserId, '');
    await _settings.put(_kEmail, '');
    await _settings.put(_kAccessToken, '');
    await _settings.put(_kRefreshToken, '');
    await _settings.put(_kLastPulled, 0);
    SyncHook.enabled = false;
    notifyListeners();
  }

  Future<void> _enqueueAllLocal() async {
    for (final MapEntry<String, SyncTarget> entry in _targets.entries) {
      for (final Map<String, dynamic> json in entry.value.allLocalJson()) {
        await _outbox.record(entry.key, json);
      }
    }
    notifyListeners();
  }

  Future<void> syncNow() async {
    if (!isLoggedIn || _busy) return;
    _busy = true;
    _error = null;
    notifyListeners();
    try {
      await _ensureDevice();
      await _push();
      await _pull();
      _lastSyncedAt = DateTime.now();
      await _settings.put(_kLastSyncedAt, _lastSyncedAt!.toIso8601String());
    } on SyncApiException catch (error) {
      if (error.statusCode == 401 && await _refresh()) {
        await _push();
        await _pull();
        _lastSyncedAt = DateTime.now();
      } else {
        _error = error.message;
      }
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<bool> _refresh() async {
    if (_refreshToken.isEmpty) return false;
    try {
      final SyncAuth auth = await _api.refresh(_refreshToken);
      _accessToken = auth.accessToken;
      _refreshToken = auth.refreshToken;
      await _settings.put(_kAccessToken, _accessToken);
      await _settings.put(_kRefreshToken, _refreshToken);
      return true;
    } on SyncApiException {
      await logout();
      return false;
    }
  }

  Future<void> _ensureDevice() async {
    if (_deviceId.isNotEmpty) return;
    _deviceId = await _api.createDevice(
      _accessToken,
      name: defaultTargetPlatform.name,
      platform: defaultTargetPlatform.name,
    );
    await _settings.put(_kDeviceId, _deviceId);
  }

  SyncChange? _findChange(List<SyncChange> batch, String entity, String id) {
    for (final SyncChange change in batch) {
      if (change.entity == entity && change.entityId == id) return change;
    }
    return null;
  }

  Future<void> _push() async {
    int rounds = 0;
    while (rounds < 40) {
      final List<SyncChange> batch = _outbox.pending(limit: 50);
      if (batch.isEmpty) return;
      final SyncPushResult result = await _api.push(
        _accessToken,
        deviceId: _deviceId,
        changes: batch,
      );
      for (final SyncAccepted accepted in result.accepted) {
        final SyncChange? change = _findChange(
          batch,
          accepted.entity,
          accepted.entityId,
        );
        if (change != null) await _outbox.remove(change);
      }
      for (final SyncConflict conflict in result.conflicts) {
        final SyncChange? change = _findChange(
          batch,
          conflict.entity,
          conflict.entityId,
        );
        final SyncConflict stored = change == null
            ? conflict
            : conflict.withLocal(change.payload);
        await _conflictsBox.put(
          '${stored.entity}/${stored.entityId}',
          jsonEncode(stored.toJson()),
        );
        if (change != null) await _outbox.remove(change);
      }
      if (result.accepted.isEmpty && result.conflicts.isEmpty) return;
      rounds++;
    }
  }

  Future<void> _pull() async {
    int since = _lastPulledVersion;
    int rounds = 0;
    while (rounds < 40) {
      final SyncPullPage page = await _api.pull(
        _accessToken,
        since: since,
        limit: 200,
      );
      for (final SyncChange change in page.changes) {
        final SyncTarget? target = _targets[change.entity];
        if (target == null) continue;
        Map<String, dynamic> json = const <String, dynamic>{};
        try {
          final Object? decoded = jsonDecode(change.payload);
          if (decoded is Map) json = decoded.cast<String, dynamic>();
        } catch (_) {
          continue;
        }
        await target.apply(json, change.deletedAt != null);
      }
      since = page.nextVersion;
      if (!page.hasMore) break;
      rounds++;
    }
    _lastPulledVersion = since;
    await _settings.put(_kLastPulled, since);
    notifyListeners();
  }

  /// 写后 5 秒防抖同步（未登录时忽略）。
  void scheduleSync() {
    if (!isLoggedIn) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 5), () {
      unawaited(syncNow());
    });
  }

  List<SyncConflict> pendingConflicts() {
    final List<SyncConflict> items = <SyncConflict>[];
    for (final String raw in _conflictsBox.values) {
      try {
        final Object? json = jsonDecode(raw);
        if (json is Map) {
          items.add(SyncConflict.fromJson(json.cast<String, dynamic>()));
        }
      } catch (_) {
        // 坏数据跳过。
      }
    }
    return items;
  }

  Future<void> resolveKeepLocal(SyncConflict conflict) async {
    if (conflict.localPayload.isNotEmpty) {
      try {
        final Object? json = jsonDecode(conflict.localPayload);
        if (json is Map) {
          await _outbox.record(
            conflict.entity,
            json.cast<String, dynamic>(),
          );
        }
      } catch (_) {
        // 本地 payload 损坏时只删除冲突记录。
      }
    }
    await _conflictsBox.delete('${conflict.entity}/${conflict.entityId}');
    notifyListeners();
    await syncNow();
  }

  Future<void> resolveKeepRemote(SyncConflict conflict) async {
    final SyncTarget? target = _targets[conflict.entity];
    if (target != null) {
      try {
        final Object? json = jsonDecode(conflict.serverPayload);
        if (json is Map) {
          await target.apply(json.cast<String, dynamic>(), false);
        }
      } catch (_) {
        // 服务端 payload 损坏时跳过应用。
      }
    }
    await _conflictsBox.delete('${conflict.entity}/${conflict.entityId}');
    notifyListeners();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }
}