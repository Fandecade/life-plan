import 'package:uuid/uuid.dart';

import 'sync_entity.dart';

const _uuid = Uuid();

/// 执行模式：同一个行动单元可以按不同方式推进。
enum ExecutionMode {
  standard('标准任务'),
  outputLearning('输出式学习'),
  foggHabit('福格微习惯');

  const ExecutionMode(this.label);

  final String label;

  static ExecutionMode fromName(Object? value) =>
      ExecutionMode.values.firstWhere(
        (mode) => mode.name == value,
        orElse: () => ExecutionMode.standard,
      );
}

/// 认知负荷：同等时长下不同任务的脑力消耗差异。
enum CognitiveLoad {
  low('低负荷'),
  medium('中负荷'),
  high('高负荷');

  const CognitiveLoad(this.label);

  final String label;

  static CognitiveLoad fromName(Object? value) =>
      CognitiveLoad.values.firstWhere(
        (load) => load.name == value,
        orElse: () => CognitiveLoad.medium,
      );
}

enum ActionItemStatus {
  inbox('任务池'),
  scheduled('已排期'),
  inProgress('进行中'),
  consolidating('待巩固'),
  completed('已完成'),
  deferred('已延后');

  const ActionItemStatus(this.label);

  final String label;

  static ActionItemStatus fromName(Object? value) =>
      ActionItemStatus.values.firstWhere(
        (status) => status.name == value,
        orElse: () => ActionItemStatus.inbox,
      );
}

/// 统一行动单元：导图叶子节点、时间盒时间块、学习步骤、习惯任务
/// 全部指向这一份数据，避免重复录入。
class ActionItem extends SyncEntity {
  const ActionItem({
    required super.id,
    required super.createdAt,
    required super.updatedAt,
    required this.title,
    this.capabilityId,
    this.parentId,
    this.projectId,
    this.note = '',
    this.source = 'manual',
    this.executionMode = ExecutionMode.standard,
    this.estimatedMinutes,
    this.status = ActionItemStatus.inbox,
    this.posX = 0,
    this.posY = 0,
    this.completedAt,
    this.dueDate,
    this.scheduledDate,
    this.isCollapsed = false,
    this.ifThenText = '',
    this.cognitiveLoad = CognitiveLoad.medium,
    super.deletedAt,
    super.syncStatus,
  });

  final String? capabilityId;

  /// 已冻结：行动不再嵌套成任务树，复杂过程交给 LearningPlan 的阶段/步骤。
  /// 字段暂时保留以兼容旧数据与同步载荷，后续版本移除。
  final String? parentId;

  /// 可选：任务所属项目（综合实践载体）。
  final String? projectId;
  final String title;
  final String note;

  /// 任务来源：manual / review（复盘行动）/ ai 等，用于跨模块标记。
  final String source;
  final ExecutionMode executionMode;
  final int? estimatedMinutes;
  final ActionItemStatus status;
  final double posX;
  final double posY;
  final DateTime? completedAt;
  final DateTime? dueDate;

  /// 计划日期：打算哪一天做，但不指定时段（类似待办）。
  final DateTime? scheduledDate;
  final bool isCollapsed;

  /// If–Then 预案：如果遇到某个触发情境，就执行某个具体动作。
  final String ifThenText;

  /// 任务的认知负荷，用于后续的负荷结构与缓冲建议。
  final CognitiveLoad cognitiveLoad;

  bool get isCompleted => status == ActionItemStatus.completed;

  bool get isOpen =>
      status == ActionItemStatus.inbox ||
      status == ActionItemStatus.scheduled ||
      status == ActionItemStatus.inProgress;

  bool get isInbox => status == ActionItemStatus.inbox;

  factory ActionItem.create({
    required String title,
    String? capabilityId,
    String? parentId,
    String? projectId,
    String note = '',
    String source = 'manual',
    ExecutionMode executionMode = ExecutionMode.standard,
    int? estimatedMinutes,
    ActionItemStatus status = ActionItemStatus.inbox,
    DateTime? dueDate,
    DateTime? scheduledDate,
    String ifThenText = '',
    CognitiveLoad cognitiveLoad = CognitiveLoad.medium,
  }) {
    final now = DateTime.now();
    return ActionItem(
      id: _uuid.v4(),
      createdAt: now,
      updatedAt: now,
      title: title,
      capabilityId: capabilityId,
      parentId: parentId,
      projectId: projectId,
      note: note,
      source: source,
      executionMode: executionMode,
      estimatedMinutes: estimatedMinutes,
      status: status,
      dueDate: dueDate,
      scheduledDate: scheduledDate,
      ifThenText: ifThenText,
      cognitiveLoad: cognitiveLoad,
    );
  }

  ActionItem copyWith({
    String? capabilityId,
    bool clearCapability = false,
    String? parentId,
    bool clearParent = false,
    String? projectId,
    bool clearProject = false,
    String? title,
    String? note,
    String? source,
    ExecutionMode? executionMode,
    int? estimatedMinutes,
    bool clearEstimatedMinutes = false,
    ActionItemStatus? status,
    double? posX,
    double? posY,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    DateTime? dueDate,
    bool clearDueDate = false,
    DateTime? scheduledDate,
    bool clearScheduledDate = false,
    bool? isCollapsed,
    String? ifThenText,
    CognitiveLoad? cognitiveLoad,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
    SyncStatus? syncStatus,
  }) {
    return ActionItem(
      id: id,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      title: title ?? this.title,
      capabilityId: clearCapability
          ? null
          : (capabilityId ?? this.capabilityId),
      parentId: clearParent ? null : (parentId ?? this.parentId),
      projectId: clearProject ? null : (projectId ?? this.projectId),
      note: note ?? this.note,
      source: source ?? this.source,
      executionMode: executionMode ?? this.executionMode,
      estimatedMinutes: clearEstimatedMinutes
          ? null
          : (estimatedMinutes ?? this.estimatedMinutes),
      status: status ?? this.status,
      posX: posX ?? this.posX,
      posY: posY ?? this.posY,
      completedAt: clearCompletedAt ? null : (completedAt ?? this.completedAt),
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      scheduledDate: clearScheduledDate
          ? null
          : (scheduledDate ?? this.scheduledDate),
      isCollapsed: isCollapsed ?? this.isCollapsed,
      ifThenText: ifThenText ?? this.ifThenText,
      cognitiveLoad: cognitiveLoad ?? this.cognitiveLoad,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    ...baseToJson(),
    'capabilityId': capabilityId,
    'parentId': parentId,
    'projectId': projectId,
    'title': title,
    'note': note,
    'source': source,
    'executionMode': executionMode.name,
    'estimatedMinutes': estimatedMinutes,
    'status': status.name,
    'posX': posX,
    'posY': posY,
    'completedAt': completedAt?.toIso8601String(),
    'dueDate': dueDate?.toIso8601String(),
    'scheduledDate': scheduledDate?.toIso8601String(),
    'isCollapsed': isCollapsed,
    'ifThenText': ifThenText,
    'cognitiveLoad': cognitiveLoad.name,
  };

  factory ActionItem.fromJson(Map<String, dynamic> json) {
    return ActionItem(
      id: json['id'] as String? ?? _uuid.v4(),
      createdAt: parseDate(json['createdAt']),
      updatedAt: parseDate(json['updatedAt']),
      title: json['title'] as String? ?? '',
      capabilityId: json['capabilityId'] as String?,
      parentId: json['parentId'] as String?,
      projectId: json['projectId'] as String?,
      note: json['note'] as String? ?? '',
      source: json['source'] as String? ?? 'manual',
      executionMode: ExecutionMode.fromName(json['executionMode']),
      estimatedMinutes: (json['estimatedMinutes'] as num?)?.toInt(),
      status: ActionItemStatus.fromName(json['status']),
      posX: (json['posX'] as num?)?.toDouble() ?? 0,
      posY: (json['posY'] as num?)?.toDouble() ?? 0,
      completedAt: parseNullableDate(json['completedAt']),
      dueDate: parseNullableDate(json['dueDate']),
      scheduledDate: parseNullableDate(json['scheduledDate']),
      isCollapsed: json['isCollapsed'] as bool? ?? false,
      ifThenText: json['ifThenText'] as String? ?? '',
      cognitiveLoad: CognitiveLoad.fromName(json['cognitiveLoad']),
      deletedAt: parseNullableDate(json['deletedAt']),
      syncStatus: SyncStatus.fromName(json['syncStatus']),
    );
  }
}
