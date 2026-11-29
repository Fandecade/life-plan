import 'package:uuid/uuid.dart';

import 'sync_entity.dart';

const _uuid = Uuid();

/// 规律卡来源周期。
enum InsightSource {
  weekly('周'),
  monthly('月'),
  yearly('年');

  const InsightSource(this.label);

  final String label;

  static InsightSource fromName(Object? value) =>
      InsightSource.values.firstWhere(
        (source) => source.name == value,
        orElse: () => InsightSource.weekly,
      );
}

/// 复盘沉淀的「规律卡」：当…情境下，用…方法有效，边界是…
class Insight extends SyncEntity {
  const Insight({
    required super.id,
    required super.createdAt,
    required super.updatedAt,
    required this.situation,
    required this.approach,
    this.boundary = '',
    this.periodKey = '',
    this.source = InsightSource.weekly,
    this.verifiedCount = 0,
    this.refutedCount = 0,
    super.deletedAt,
    super.syncStatus,
  });

  /// 适用情境（「当……时」）。
  final String situation;

  /// 有效做法（「用……有效」）。
  final String approach;

  /// 适用边界，防止过度迁移。
  final String boundary;
  final String periodKey;
  final InsightSource source;
  final int verifiedCount;
  final int refutedCount;

  String get sentence => '当$situation时，用$approach有效';

  factory Insight.create({
    required String situation,
    required String approach,
    String boundary = '',
    String periodKey = '',
    InsightSource source = InsightSource.weekly,
  }) {
    final now = DateTime.now();
    return Insight(
      id: _uuid.v4(),
      createdAt: now,
      updatedAt: now,
      situation: situation,
      approach: approach,
      boundary: boundary,
      periodKey: periodKey,
      source: source,
    );
  }

  Insight copyWith({
    String? situation,
    String? approach,
    String? boundary,
    String? periodKey,
    InsightSource? source,
    int? verifiedCount,
    int? refutedCount,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
    SyncStatus? syncStatus,
  }) {
    return Insight(
      id: id,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      situation: situation ?? this.situation,
      approach: approach ?? this.approach,
      boundary: boundary ?? this.boundary,
      periodKey: periodKey ?? this.periodKey,
      source: source ?? this.source,
      verifiedCount: verifiedCount ?? this.verifiedCount,
      refutedCount: refutedCount ?? this.refutedCount,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    ...baseToJson(),
    'situation': situation,
    'approach': approach,
    'boundary': boundary,
    'periodKey': periodKey,
    'source': source.name,
    'verifiedCount': verifiedCount,
    'refutedCount': refutedCount,
  };

  factory Insight.fromJson(Map<String, dynamic> json) {
    return Insight(
      id: json['id'] as String? ?? _uuid.v4(),
      createdAt: parseDate(json['createdAt']),
      updatedAt: parseDate(json['updatedAt']),
      situation: json['situation'] as String? ?? '',
      approach: json['approach'] as String? ?? '',
      boundary: json['boundary'] as String? ?? '',
      periodKey: json['periodKey'] as String? ?? '',
      source: InsightSource.fromName(json['source']),
      verifiedCount: (json['verifiedCount'] as num?)?.toInt() ?? 0,
      refutedCount: (json['refutedCount'] as num?)?.toInt() ?? 0,
      deletedAt: parseNullableDate(json['deletedAt']),
      syncStatus: SyncStatus.fromName(json['syncStatus']),
    );
  }
}