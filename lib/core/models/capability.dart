import 'dart:convert';

import 'package:uuid/uuid.dart';

import 'sync_entity.dart';

const _uuid = Uuid();

/// 能力节点在树中的语义类型，仅用于图标与文案，不参与业务判断。
enum CapabilityKind {
  domain('领域'),
  subject('科目'),
  topic('主题'),
  point('知识点');

  const CapabilityKind(this.label);

  final String label;

  static CapabilityKind fromName(Object? value) =>
      CapabilityKind.values.firstWhere(
        (item) => item.name == value,
        orElse: () => CapabilityKind.subject,
      );
}

/// 能力的阶段成果：能力达到某个水平时，可以独立完成什么（验收标准）。
///
/// 它是「能力的证据」，不是另一层待办；不计入任务完成数。
class CapabilityMilestone {
  const CapabilityMilestone({
    required this.id,
    required this.title,
    this.evidence = '',
    this.achieved = false,
    this.achievedAt,
  });

  final String id;
  final String title;
  final String evidence;
  final bool achieved;
  final DateTime? achievedAt;

  CapabilityMilestone copyWith({
    String? title,
    String? evidence,
    bool? achieved,
    DateTime? achievedAt,
    bool clearAchievedAt = false,
  }) {
    return CapabilityMilestone(
      id: id,
      title: title ?? this.title,
      evidence: evidence ?? this.evidence,
      achieved: achieved ?? this.achieved,
      achievedAt: clearAchievedAt ? null : (achievedAt ?? this.achievedAt),
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'title': title,
    'evidence': evidence,
    'achieved': achieved,
    'achievedAt': achievedAt?.toIso8601String(),
  };

  factory CapabilityMilestone.fromJson(Map<String, dynamic> json) {
    final String? achievedAt = json['achievedAt'] as String?;
    return CapabilityMilestone(
      id: json['id'] as String? ?? _uuid.v4(),
      title: json['title'] as String? ?? '',
      evidence: json['evidence'] as String? ?? '',
      achieved: json['achieved'] as bool? ?? false,
      achievedAt: achievedAt == null ? null : DateTime.tryParse(achievedAt),
    );
  }
}

/// 能力/知识树节点：愿景之下的可嵌套容器，不进入任务池、不参与排期。
///
/// 判定标准：能在一个时间盒内完成并留下证据的是行动（ActionItem），
/// 否则就是能力节点。能力进度由掌握度与证据表达，而不是任务完成数。
class Capability extends SyncEntity {
  const Capability({
    required super.id,
    required super.createdAt,
    required super.updatedAt,
    required this.visionId,
    required this.title,
    this.parentId,
    this.kind = CapabilityKind.subject,
    this.depth = 0,
    this.sortOrder = 0,
    this.mastery = 0,
    this.targetMastery = 3,
    this.masteryUpdatedAt,
    this.masterySource = 'manual',
    this.tagsJson = '[]',
    this.description = '',
    this.targetLevel = '',
    this.posX = 0,
    this.posY = 0,
    this.isCollapsed = false,
    this.milestonesJson = '[]',
    super.deletedAt,
    super.syncStatus,
  });

  final String visionId;

  /// 父能力；为空表示愿景直属的领域节点。
  final String? parentId;

  final CapabilityKind kind;

  /// 冗余层级：愿景直属为 0，写入时由仓库校正。
  final int depth;

  /// 同级排序，越小越靠前。
  final int sortOrder;

  /// 当前掌握度 0–4：未接触 / 知道 / 能复述 / 能独立产出 / 能迁移教学。
  final int mastery;

  /// 目标掌握度 0–4。
  final int targetMastery;

  final DateTime? masteryUpdatedAt;

  /// manual / derived，区分手动修正与证据推导。
  final String masterySource;

  /// 自由标签数组，用于表达「地基」这类横向关系。
  final String tagsJson;

  final String title;
  final String description;
  final String targetLevel;
  final double posX;
  final double posY;
  final bool isCollapsed;

  /// 阶段成果（Milestone）列表的快照，JSON 数组。
  final String milestonesJson;

  List<CapabilityMilestone> get milestones => decodeMilestones(milestonesJson);

  List<String> get tags {
    try {
      final Object? value = jsonDecode(tagsJson);
      if (value is List) return value.whereType<String>().toList(growable: false);
    } catch (_) {
      // 坏数据按无标签处理。
    }
    return const <String>[];
  }

  int get achievedMilestones =>
      milestones.where((CapabilityMilestone item) => item.achieved).length;

  bool get isRoot => parentId == null;

  factory Capability.create({
    required String visionId,
    required String title,
    String? parentId,
    CapabilityKind kind = CapabilityKind.subject,
    int depth = 0,
    int sortOrder = 0,
    int mastery = 0,
    int targetMastery = 3,
    String masterySource = 'manual',
    String tagsJson = '[]',
    String description = '',
    String targetLevel = '',
    String milestonesJson = '[]',
  }) {
    final now = DateTime.now();
    return Capability(
      id: _uuid.v4(),
      createdAt: now,
      updatedAt: now,
      visionId: visionId,
      title: title.trim(),
      parentId: parentId,
      kind: kind,
      depth: depth,
      sortOrder: sortOrder,
      mastery: mastery.clamp(0, 4),
      targetMastery: targetMastery.clamp(0, 4),
      masteryUpdatedAt: mastery > 0 ? now : null,
      masterySource: masterySource,
      tagsJson: tagsJson,
      description: description,
      targetLevel: targetLevel,
      milestonesJson: milestonesJson,
    );
  }

  Capability copyWith({
    String? visionId,
    String? parentId,
    bool clearParent = false,
    CapabilityKind? kind,
    int? depth,
    int? sortOrder,
    int? mastery,
    int? targetMastery,
    DateTime? masteryUpdatedAt,
    bool clearMasteryUpdatedAt = false,
    String? masterySource,
    String? tagsJson,
    String? title,
    String? description,
    String? targetLevel,
    double? posX,
    double? posY,
    bool? isCollapsed,
    String? milestonesJson,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
    SyncStatus? syncStatus,
  }) {
    final int? nextMastery = mastery;
    return Capability(
      id: id,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      visionId: visionId ?? this.visionId,
      title: title ?? this.title,
      parentId: clearParent ? null : (parentId ?? this.parentId),
      kind: kind ?? this.kind,
      depth: depth ?? this.depth,
      sortOrder: sortOrder ?? this.sortOrder,
      mastery: nextMastery == null
          ? this.mastery
          : nextMastery.clamp(0, 4),
      targetMastery: (targetMastery ?? this.targetMastery).clamp(0, 4),
      masteryUpdatedAt: nextMastery != null && nextMastery != this.mastery
          ? DateTime.now()
          : (clearMasteryUpdatedAt
                ? null
                : (masteryUpdatedAt ?? this.masteryUpdatedAt)),
      masterySource: masterySource ?? this.masterySource,
      tagsJson: tagsJson ?? this.tagsJson,
      description: description ?? this.description,
      targetLevel: targetLevel ?? this.targetLevel,
      posX: posX ?? this.posX,
      posY: posY ?? this.posY,
      isCollapsed: isCollapsed ?? this.isCollapsed,
      milestonesJson: milestonesJson ?? this.milestonesJson,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    ...baseToJson(),
    'visionId': visionId,
    'parentId': parentId,
    'kind': kind.name,
    'depth': depth,
    'sortOrder': sortOrder,
    'mastery': mastery,
    'targetMastery': targetMastery,
    'masteryUpdatedAt': masteryUpdatedAt?.toIso8601String(),
    'masterySource': masterySource,
    'tagsJson': tagsJson,
    'title': title,
    'description': description,
    'targetLevel': targetLevel,
    'posX': posX,
    'posY': posY,
    'isCollapsed': isCollapsed,
    'milestonesJson': milestonesJson,
  };

  factory Capability.fromJson(Map<String, dynamic> json) {
    return Capability(
      id: json['id'] as String? ?? _uuid.v4(),
      createdAt: parseDate(json['createdAt']),
      updatedAt: parseDate(json['updatedAt']),
      visionId: json['visionId'] as String? ?? '',
      parentId: json['parentId'] as String?,
      kind: CapabilityKind.fromName(json['kind']),
      depth: (json['depth'] as num?)?.toInt() ?? 0,
      sortOrder: (json['sortOrder'] as num?)?.toInt() ?? 0,
      mastery: ((json['mastery'] as num?)?.toInt() ?? 0).clamp(0, 4),
      targetMastery: ((json['targetMastery'] as num?)?.toInt() ?? 3).clamp(0, 4),
      masteryUpdatedAt: parseNullableDate(json['masteryUpdatedAt']),
      masterySource: json['masterySource'] as String? ?? 'manual',
      tagsJson: json['tagsJson'] as String? ?? '[]',
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      targetLevel: json['targetLevel'] as String? ?? '',
      posX: (json['posX'] as num?)?.toDouble() ?? 0,
      posY: (json['posY'] as num?)?.toDouble() ?? 0,
      isCollapsed: json['isCollapsed'] as bool? ?? false,
      milestonesJson: json['milestonesJson'] as String? ?? '[]',
      deletedAt: parseNullableDate(json['deletedAt']),
      syncStatus: SyncStatus.fromName(json['syncStatus']),
    );
  }
}

/// 容错解析阶段成果 JSON。
List<CapabilityMilestone> decodeMilestones(String raw) {
  try {
    final Object? json = jsonDecode(raw);
    if (json is List) {
      return json
          .whereType<Map>()
          .map(
            (Map item) =>
                CapabilityMilestone.fromJson(item.cast<String, dynamic>()),
          )
          .where((CapabilityMilestone item) => item.title.trim().isNotEmpty)
          .toList(growable: false);
    }
  } catch (_) {
    // 坏数据按空列表处理。
  }
  return const <CapabilityMilestone>[];
}

String encodeMilestones(List<CapabilityMilestone> milestones) => jsonEncode(
  milestones.map((CapabilityMilestone item) => item.toJson()).toList(),
);