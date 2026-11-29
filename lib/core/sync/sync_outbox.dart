import 'dart:convert';

import 'package:hive_flutter/hive_flutter.dart';

import 'sync_models.dart';

/// 待推送变更箱：同一实体多次修改只保留最新一条。
class SyncOutbox {
  SyncOutbox(this._box);

  final Box<String> _box;

  static String keyOf(String entity, String entityId) => '$entity/$entityId';

  Future<void> record(String entity, Map<String, dynamic> json) async {
    final String entityId = '${json['id'] ?? ''}';
    if (entityId.isEmpty) return;
    final String updatedAt =
        '${json['updatedAt'] ?? DateTime.now().toIso8601String()}';
    final String? deletedAt =
        json['deletedAt'] == null ? null : '${json['deletedAt']}';
    final String payload = jsonEncode(json);
    final SyncChange change = SyncChange(
      clientChangeId: '$entity:$entityId:$updatedAt',
      entity: entity,
      entityId: entityId,
      op: deletedAt == null ? 'upsert' : 'delete',
      payload: payload,
      updatedAt: updatedAt,
      deletedAt: deletedAt,
    );
    await _box.put(keyOf(entity, entityId), jsonEncode(change.toJson()));
  }

  List<SyncChange> pending({int limit = 200}) {
    final List<SyncChange> items = <SyncChange>[];
    for (final String raw in _box.values) {
      if (items.length >= limit) break;
      try {
        final Object? json = jsonDecode(raw);
        if (json is Map) {
          items.add(SyncChange.fromJson(json.cast<String, dynamic>()));
        }
      } catch (_) {
        // 坏数据跳过，不阻塞整批推送。
      }
    }
    items.sort((a, b) => a.updatedAt.compareTo(b.updatedAt));
    return items;
  }

  int get count => _box.length;

  Future<void> remove(SyncChange change) async {
    await _box.delete(keyOf(change.entity, change.entityId));
  }

  Future<void> clear() => _box.clear();
}