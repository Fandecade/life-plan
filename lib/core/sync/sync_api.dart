import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'sync_models.dart';

/// 同步服务 HTTP 客户端：不做业务合并，只负责协议与错误映射。
class SyncApi {
  SyncApi({required String baseUrl}) : _baseUrl = baseUrl.trim();

  String _baseUrl;
  static const Duration _timeout = Duration(seconds: 20);

  /// 与本地 `SchemaUpgrade.currentVersion` 保持一致；
  /// 旧客户端不携带该字段时服务端按 1 处理并拒绝写入。
  static const int schemaVersion = 2;

  String get baseUrl => _baseUrl;

  set baseUrl(String value) => _baseUrl = value.trim();

  Uri _uri(String path, [Map<String, String>? query]) {
    final String base = _baseUrl.endsWith('/')
        ? _baseUrl.substring(0, _baseUrl.length - 1)
        : _baseUrl;
    return Uri.parse('$base$path').replace(queryParameters: query);
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? query,
    String? token,
  }) async {
    final http.Request request = http.Request(method, _uri(path, query));
    request.headers['Content-Type'] = 'application/json; charset=utf-8';
    if (token != null && token.isNotEmpty) {
      request.headers['Authorization'] = 'Bearer $token';
    }
    if (body != null) request.body = jsonEncode(body);

    http.Response response;
    try {
      final http.StreamedResponse streamed = await request
          .send()
          .timeout(_timeout);
      response = await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw const SyncApiException('连接超时，请检查服务器地址与网络');
    } catch (error) {
      throw SyncApiException('无法连接服务器：$error');
    }

    final String text = utf8.decode(response.bodyBytes);
    Map<String, dynamic> payload = const <String, dynamic>{};
    if (text.trim().isNotEmpty) {
      try {
        final Object? decoded = jsonDecode(text);
        if (decoded is Map) payload = decoded.cast<String, dynamic>();
      } catch (_) {
        // 非 JSON 响应按通用错误处理。
      }
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final Object? detail = payload['detail'];
      throw SyncApiException(
        detail == null ? '请求失败（${response.statusCode}）' : '$detail',
        statusCode: response.statusCode,
      );
    }
    return payload;
  }

  Future<SyncAuth> register(String email, String password) async {
    final Map<String, dynamic> payload = await _request(
      'POST',
      '/auth/register',
      body: <String, dynamic>{'email': email, 'password': password},
    );
    return SyncAuth.fromJson(payload);
  }

  Future<SyncAuth> login(String email, String password) async {
    final Map<String, dynamic> payload = await _request(
      'POST',
      '/auth/login',
      body: <String, dynamic>{'email': email, 'password': password},
    );
    return SyncAuth.fromJson(payload);
  }

  Future<SyncAuth> refresh(String refreshToken) async {
    final Map<String, dynamic> payload = await _request(
      'POST',
      '/auth/refresh',
      body: <String, dynamic>{'refresh_token': refreshToken},
    );
    return SyncAuth.fromJson(payload);
  }

  Future<String> createDevice(
    String token, {
    required String name,
    required String platform,
  }) async {
    final Map<String, dynamic> payload = await _request(
      'POST',
      '/devices',
      body: <String, dynamic>{'name': name, 'platform': platform},
      token: token,
    );
    return '${payload['id'] ?? ''}';
  }

  Future<SyncPushResult> push(
    String token, {
    required String deviceId,
    required List<SyncChange> changes,
  }) async {
    final Map<String, dynamic> payload = await _request(
      'POST',
      '/sync/push',
      token: token,
      body: <String, dynamic>{
        'device_id': deviceId,
        'schema_version': schemaVersion,
        'changes': <Map<String, dynamic>>[
          for (final SyncChange change in changes) change.toJson(),
        ],
      },
    );
    return SyncPushResult.fromJson(payload);
  }

  Future<SyncPullPage> pull(
    String token, {
    required int since,
    int limit = 200,
  }) async {
    final Map<String, dynamic> payload = await _request(
      'GET',
      '/sync/pull',
      token: token,
      query: <String, String>{'since': '$since', 'limit': '$limit'},
    );
    return SyncPullPage.fromJson(payload);
  }

  Future<List<SyncChange>> full(
    String token, {
    int page = 0,
    int size = 200,
  }) async {
    final Map<String, dynamic> payload = await _request(
      'GET',
      '/sync/full',
      token: token,
      query: <String, String>{'page': '$page', 'size': '$size'},
    );
    return <SyncChange>[
      for (final Object? item
          in (payload['records'] as List<dynamic>?) ?? const <dynamic>[])
        if (item is Map) SyncChange.fromJson(item.cast<String, dynamic>()),
    ];
  }

  Future<SyncServerState> state(String token) async {
    final Map<String, dynamic> payload = await _request(
      'GET',
      '/sync/state',
      token: token,
    );
    return SyncServerState.fromJson(payload);
  }
}