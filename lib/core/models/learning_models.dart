import 'package:uuid/uuid.dart';

import 'sync_entity.dart';

const _uuid = Uuid();

/// 输出式学习的两种档位：完整四步 / 5 分钟微输出。
enum LearningMode {
  full('完整输出', '四步深度输出'),
  quick('微输出', '5 分钟轻量推进');

  const LearningMode(this.label, this.description);

  final String label;
  final String description;

  static LearningMode fromName(Object? value) => LearningMode.values.firstWhere(
    (mode) => mode.name == value,
    orElse: () => LearningMode.full,
  );
}

/// 五类学习目标，决定系统加载哪套方法论步骤流与复习间隔。
enum LearningType {
  declarative('陈述性知识', '概念 · 费曼', true),
  procedural('程序性知识', '实操 · 刻意练习', false),
  project('项目式学习', '项目式', false),
  language('语言学习', '语言', false),
  custom('自定义输出', '自定义', true);

  const LearningType(this.label, this.tag, this.supportsQuick);

  final String label;
  final String tag;

  /// 是否提供 5 分钟轻量微输出档（规格仅陈述性知识与自定义支持）。
  final bool supportsQuick;

  static LearningType fromName(Object? value) => LearningType.values.firstWhere(
    (type) => type.name == value,
    orElse: () => LearningType.declarative,
  );
}

/// 一次学习推进会话：只存步骤进度、简要记录、卡点与外部链接。
class LearningSession extends SyncEntity {
  const LearningSession({
    required super.id,
    required super.createdAt,
    required super.updatedAt,
    required this.actionItemId,
    this.title = '',
    this.learningType = LearningType.declarative,
    this.mode = LearningMode.full,
    this.planId = '',
    this.phaseId = '',
    this.stepId = '',
    this.stepOutputsJson = '[]',
    this.closureJson = '{}',
    this.stepsDataJson = '{}',
    this.currentStepIndex = 0,
    this.elapsedSeconds = 0,
    this.isFinished = false,
    this.completedAt,
    super.deletedAt,
    super.syncStatus,
  });

  final String actionItemId;

  /// 会话标题：无任务学习时直接使用；有任务时为空，回退到任务标题。
  final String title;
  final LearningType learningType;
  final LearningMode mode;

  /// 关联的 P0 学习计划；旧会话为空。
  final String planId;
  final String phaseId;
  final String stepId;

  /// 每步输出记录：`[{stepId, output, blockers, link, completedAt}]`。
  final String stepOutputsJson;

  /// 闭环记录：自检结果、错因、二次输出、迁移结果。
  final String closureJson;
  final String stepsDataJson;
  final int currentStepIndex;

  /// 该会话累计的真实学习秒数（由学习计时器写入，不含暂停时间）。
  final int elapsedSeconds;
  final bool isFinished;
  final DateTime? completedAt;

  factory LearningSession.create({
    required String actionItemId,
    String title = '',
    LearningType learningType = LearningType.declarative,
    LearningMode mode = LearningMode.full,
  }) {
    final now = DateTime.now();
    return LearningSession(
      id: _uuid.v4(),
      createdAt: now,
      updatedAt: now,
      actionItemId: actionItemId,
      title: title,
      learningType: learningType,
      mode: mode,
    );
  }

  LearningSession copyWith({
    String? title,
    LearningType? learningType,
    LearningMode? mode,
    String? planId,
    String? phaseId,
    String? stepId,
    String? stepOutputsJson,
    String? closureJson,
    String? stepsDataJson,
    int? currentStepIndex,
    int? elapsedSeconds,
    bool? isFinished,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
    SyncStatus? syncStatus,
  }) {
    return LearningSession(
      id: id,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      actionItemId: actionItemId,
      title: title ?? this.title,
      learningType: learningType ?? this.learningType,
      mode: mode ?? this.mode,
      planId: planId ?? this.planId,
      phaseId: phaseId ?? this.phaseId,
      stepId: stepId ?? this.stepId,
      stepOutputsJson: stepOutputsJson ?? this.stepOutputsJson,
      closureJson: closureJson ?? this.closureJson,
      stepsDataJson: stepsDataJson ?? this.stepsDataJson,
      currentStepIndex: currentStepIndex ?? this.currentStepIndex,
      elapsedSeconds: elapsedSeconds ?? this.elapsedSeconds,
      isFinished: isFinished ?? this.isFinished,
      completedAt: clearCompletedAt ? null : (completedAt ?? this.completedAt),
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    ...baseToJson(),
    'actionItemId': actionItemId,
    'title': title,
    'learningType': learningType.name,
    'mode': mode.name,
    'planId': planId,
    'phaseId': phaseId,
    'stepId': stepId,
    'stepOutputsJson': stepOutputsJson,
    'closureJson': closureJson,
    'stepsDataJson': stepsDataJson,
    'currentStepIndex': currentStepIndex,
    'elapsedSeconds': elapsedSeconds,
    'isFinished': isFinished,
    'completedAt': completedAt?.toIso8601String(),
  };

  factory LearningSession.fromJson(Map<String, dynamic> json) {
    return LearningSession(
      id: json['id'] as String? ?? _uuid.v4(),
      createdAt: parseDate(json['createdAt']),
      updatedAt: parseDate(json['updatedAt']),
      actionItemId: json['actionItemId'] as String? ?? '',
      title: json['title'] as String? ?? '',
      learningType: LearningType.fromName(json['learningType']),
      mode: LearningMode.fromName(json['mode']),
      planId: json['planId'] as String? ?? '',
      phaseId: json['phaseId'] as String? ?? '',
      stepId: json['stepId'] as String? ?? '',
      stepOutputsJson: json['stepOutputsJson'] as String? ?? '[]',
      closureJson: json['closureJson'] as String? ?? '{}',
      stepsDataJson: json['stepsDataJson'] as String? ?? '{}',
      currentStepIndex: (json['currentStepIndex'] as num?)?.toInt() ?? 0,
      elapsedSeconds: (json['elapsedSeconds'] as num?)?.toInt() ?? 0,
      isFinished: json['isFinished'] as bool? ?? false,
      completedAt: parseNullableDate(json['completedAt']),
      deletedAt: parseNullableDate(json['deletedAt']),
      syncStatus: SyncStatus.fromName(json['syncStatus']),
    );
  }
}

/// 主动回忆结果：顺畅 → 拉长间隔，模糊 → 保持，遗忘 → 回到 1 天。
enum ReviewOutcome {
  smooth('顺畅'),
  vague('模糊'),
  forgotten('遗忘');

  const ReviewOutcome(this.label);

  final String label;

  static ReviewOutcome fromName(Object? value) =>
      ReviewOutcome.values.firstWhere(
        (outcome) => outcome.name == value,
        orElse: () => ReviewOutcome.vague,
      );
}

/// 间隔复习提醒（1 / 3 / 7 / 15 / 30 天等）。
class LearningReview extends SyncEntity {
  const LearningReview({
    required super.id,
    required super.createdAt,
    required super.updatedAt,
    required this.sessionId,
    required this.actionItemId,
    required this.dueDate,
    required this.intervalDays,
    this.isDone = false,
    this.outcome,
    this.doneAt,
    super.deletedAt,
    super.syncStatus,
  });

  final String sessionId;
  final String actionItemId;
  final DateTime dueDate;
  final int intervalDays;
  final bool isDone;
  final ReviewOutcome? outcome;
  final DateTime? doneAt;

  bool get isOverdue =>
      !isDone &&
      dueDate.isBefore(DateTime.now().subtract(const Duration(days: 1)));

  factory LearningReview.create({
    required String sessionId,
    required String actionItemId,
    required DateTime dueDate,
    required int intervalDays,
  }) {
    final now = DateTime.now();
    return LearningReview(
      id: _uuid.v4(),
      createdAt: now,
      updatedAt: now,
      sessionId: sessionId,
      actionItemId: actionItemId,
      dueDate: dueDate,
      intervalDays: intervalDays,
    );
  }

  LearningReview copyWith({
    DateTime? dueDate,
    int? intervalDays,
    bool? isDone,
    ReviewOutcome? outcome,
    bool clearOutcome = false,
    DateTime? doneAt,
    bool clearDoneAt = false,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
    SyncStatus? syncStatus,
  }) {
    return LearningReview(
      id: id,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
      sessionId: sessionId,
      actionItemId: actionItemId,
      dueDate: dueDate ?? this.dueDate,
      intervalDays: intervalDays ?? this.intervalDays,
      isDone: isDone ?? this.isDone,
      outcome: clearOutcome ? null : (outcome ?? this.outcome),
      doneAt: clearDoneAt ? null : (doneAt ?? this.doneAt),
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    ...baseToJson(),
    'sessionId': sessionId,
    'actionItemId': actionItemId,
    'dueDate': dueDate.toIso8601String(),
    'intervalDays': intervalDays,
    'isDone': isDone,
    'outcome': outcome?.name,
    'doneAt': doneAt?.toIso8601String(),
  };

  factory LearningReview.fromJson(Map<String, dynamic> json) {
    return LearningReview(
      id: json['id'] as String? ?? _uuid.v4(),
      createdAt: parseDate(json['createdAt']),
      updatedAt: parseDate(json['updatedAt']),
      sessionId: json['sessionId'] as String? ?? '',
      actionItemId: json['actionItemId'] as String? ?? '',
      dueDate: parseDate(json['dueDate']),
      intervalDays: (json['intervalDays'] as num?)?.toInt() ?? 1,
      isDone: json['isDone'] as bool? ?? false,
      outcome: json['outcome'] == null
          ? null
          : ReviewOutcome.fromName(json['outcome']),
      doneAt: parseNullableDate(json['doneAt']),
      deletedAt: parseNullableDate(json['deletedAt']),
      syncStatus: SyncStatus.fromName(json['syncStatus']),
    );
  }
}
