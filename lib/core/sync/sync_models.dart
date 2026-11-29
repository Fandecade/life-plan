/// 同步协议模型：与服务端 `/sync/*` 契约一致。
class SyncChange {
  const SyncChange({
    required this.clientChangeId,
    required this.entity,
    required this.entityId,
    required this.op,
    required this.payload,
    required this.updatedAt,
    this.deletedAt,
    this.baseVersion = 0,
  });

  final String clientChangeId;
  final String entity;
  final String entityId;
  final String op;
  final String payload;
  final String updatedAt;
  final String? deletedAt;
  final int baseVersion;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'client_change_id': clientChangeId,
    'entity': entity,
    'entity_id': entityId,
    'op': op,
    'base_version': baseVersion,
    'payload': payload,
    'updated_at': updatedAt,
    'deleted_at': deletedAt,
  };

  factory SyncChange.fromJson(Map<String, dynamic> json) => SyncChange(
    clientChangeId: '${json['client_change_id'] ?? json['clientChangeId'] ?? ''}',
    entity: '${json['entity'] ?? ''}',
    entityId: '${json['entity_id'] ?? json['entityId'] ?? ''}',
    op: '${json['op'] ?? 'upsert'}',
    payload: '${json['payload'] ?? '{}'}',
    updatedAt: '${json['updated_at'] ?? json['updatedAt'] ?? ''}',
    deletedAt: json['deleted_at'] == null
        ? null
        : '${json['deleted_at'] ?? json['deletedAt']}',
    baseVersion: (json['base_version'] as num?)?.toInt() ?? 0,
  );
}

class SyncAccepted {
  const SyncAccepted({
    required this.entity,
    required this.entityId,
    required this.version,
  });

  final String entity;
  final String entityId;
  final int version;

  factory SyncAccepted.fromJson(Map<String, dynamic> json) => SyncAccepted(
    entity: '${json['entity'] ?? ''}',
    entityId: '${json['entity_id'] ?? ''}',
    version: (json['version'] as num?)?.toInt() ?? 0,
  );
}

class SyncConflict {
  const SyncConflict({
    required this.entity,
    required this.entityId,
    required this.serverVersion,
    required this.serverPayload,
    required this.reason,
    this.localPayload = '',
  });

  final String entity;
  final String entityId;
  final int serverVersion;
  final String serverPayload;
  final String reason;
  final String localPayload;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'entity': entity,
    'entity_id': entityId,
    'server_version': serverVersion,
    'server_payload': serverPayload,
    'reason': reason,
    'local_payload': localPayload,
  };

  factory SyncConflict.fromJson(Map<String, dynamic> json) => SyncConflict(
    entity: '${json['entity'] ?? ''}',
    entityId: '${json['entity_id'] ?? ''}',
    serverVersion: (json['server_version'] as num?)?.toInt() ?? 0,
    serverPayload: '${json['server_payload'] ?? '{}'}',
    reason: '${json['reason'] ?? ''}',
    localPayload: '${json['local_payload'] ?? ''}',
  );

  SyncConflict withLocal(String payload) => SyncConflict(
    entity: entity,
    entityId: entityId,
    serverVersion: serverVersion,
    serverPayload: serverPayload,
    reason: reason,
    localPayload: payload,
  );
}

class SyncPushResult {
  const SyncPushResult({required this.accepted, required this.conflicts});

  final List<SyncAccepted> accepted;
  final List<SyncConflict> conflicts;

  factory SyncPushResult.fromJson(Map<String, dynamic> json) => SyncPushResult(
    accepted: <SyncAccepted>[
      for (final Object? item in (json['accepted'] as List<dynamic>?) ?? const <dynamic>[])
        if (item is Map) SyncAccepted.fromJson(item.cast<String, dynamic>()),
    ],
    conflicts: <SyncConflict>[
      for (final Object? item in (json['conflicts'] as List<dynamic>?) ?? const <dynamic>[])
        if (item is Map) SyncConflict.fromJson(item.cast<String, dynamic>()),
    ],
  );
}

class SyncPullPage {
  const SyncPullPage({
    required this.changes,
    required this.nextVersion,
    required this.hasMore,
  });

  final List<SyncChange> changes;
  final int nextVersion;
  final bool hasMore;

  factory SyncPullPage.fromJson(Map<String, dynamic> json) => SyncPullPage(
    changes: <SyncChange>[
      for (final Object? item in (json['changes'] as List<dynamic>?) ?? const <dynamic>[])
        if (item is Map) SyncChange.fromJson(item.cast<String, dynamic>()),
    ],
    nextVersion: (json['next_version'] as num?)?.toInt() ?? 0,
    hasMore: json['has_more'] as bool? ?? false,
  );
}

class SyncServerState {
  const SyncServerState({required this.serverVersion, required this.recordCount});

  final int serverVersion;
  final int recordCount;

  factory SyncServerState.fromJson(Map<String, dynamic> json) => SyncServerState(
    serverVersion: (json['server_version'] as num?)?.toInt() ?? 0,
    recordCount: (json['record_count'] as num?)?.toInt() ?? 0,
  );
}

class SyncAuth {
  const SyncAuth({
    required this.userId,
    required this.email,
    required this.accessToken,
    required this.refreshToken,
  });

  final String userId;
  final String email;
  final String accessToken;
  final String refreshToken;

  factory SyncAuth.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic> user = json['user'] is Map
        ? (json['user'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};
    return SyncAuth(
      userId: '${user['id'] ?? ''}',
      email: '${user['email'] ?? ''}',
      accessToken: '${json['access_token'] ?? ''}',
      refreshToken: '${json['refresh_token'] ?? ''}',
    );
  }
}

class SyncApiException implements Exception {
  const SyncApiException(this.message, {this.statusCode = 0});

  final String message;
  final int statusCode;

  @override
  String toString() => message;
}