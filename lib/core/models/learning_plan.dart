import 'dart:convert';

import 'package:uuid/uuid.dart';

import 'sync_entity.dart';

const _uuid = Uuid();

/// 学习计划状态：草稿 → 已确认 → 进行中 → 已完成（可暂停）。
enum LearningPlanStatus {
  draft('草稿'),
  confirmed('已确认'),
  inProgress('进行中'),
  completed('已完成'),
  paused('已暂停');

  const LearningPlanStatus(this.label);

  final String label;

  static LearningPlanStatus fromName(Object? value) =>
      LearningPlanStatus.values.firstWhere(
        (LearningPlanStatus item) => item.name == value,
        orElse: () => LearningPlanStatus.draft,
      );
}

/// 单个学习步骤的完成状态。
enum LearningStepStatus {
  notStarted('未开始'),
  inProgress('进行中'),
  done('已完成'),
  skipped('已跳过');

  const LearningStepStatus(this.label);

  final String label;

  static LearningStepStatus fromName(Object? value) =>
      LearningStepStatus.values.firstWhere(
        (LearningStepStatus item) => item.name == value,
        orElse: () => LearningStepStatus.notStarted,
      );
}

/// 步骤类型：课前设问 / 输入 / 输出 / 修正 / 精炼 / 迁移。
enum LearningStepType {
  preview('课前设问'),
  input('输入'),
  output('输出'),
  fix('修正'),
  refine('精炼'),
  transfer('迁移');

  const LearningStepType(this.label);

  final String label;

  static LearningStepType fromName(Object? value) =>
      LearningStepType.values.firstWhere(
        (LearningStepType item) => item.name == value,
        orElse: () => LearningStepType.output,
      );
}

/// 输出方式（仅 output 步使用）。
enum LearningOutputType {
  feynman('费曼讲解'),
  blankRecall('白纸默写'),
  selfQuiz('自己出题'),
  analogy('类比翻译'),
  projectOutput('项目输出'),
  qa('问答式');

  const LearningOutputType(this.label);

  final String label;

  static LearningOutputType? fromName(Object? value) {
    for (final LearningOutputType item in LearningOutputType.values) {
      if (item.name == value) return item;
    }
    return null;
  }
}

/// 学习场景：决定默认步骤模板。
enum LearningScenario {
  course('课程/理论'),
  project('项目/技能'),
  language('语言'),
  humanities('人文');

  const LearningScenario(this.label);

  final String label;

  static LearningScenario fromName(Object? value) =>
      LearningScenario.values.firstWhere(
        (LearningScenario item) => item.name == value,
        orElse: () => LearningScenario.course,
      );
}

/// 闭环强度：简短轻闭环 / 完整全闭环。
enum LearningClosureMode {
  quick('简短'),
  full('完整');

  const LearningClosureMode(this.label);

  final String label;

  static LearningClosureMode fromName(Object? value) =>
      LearningClosureMode.values.firstWhere(
        (LearningClosureMode item) => item.name == value,
        orElse: () => LearningClosureMode.quick,
      );
}

/// 学习步骤：目标 + 具体操作 + 输出要求 + 完成标准 + 方法标签。
class LearningStep {
  const LearningStep({
    required this.id,
    required this.title,
    this.stepType = LearningStepType.output,
    this.outputType,
    this.processGoal = '',
    this.purpose = '',
    this.actions = const <String>[],
    this.outputPrompt = '',
    this.completionCriteria = '',
    this.methodTags = const <String>[],
    this.knowledgeTags = const <String>[],
    this.status = LearningStepStatus.notStarted,
  });

  final String id;
  final String title;
  final LearningStepType stepType;
  final LearningOutputType? outputType;
  final String processGoal;
  final String purpose;
  final List<String> actions;
  final String outputPrompt;
  final String completionCriteria;
  final List<String> methodTags;
  final List<String> knowledgeTags;
  final LearningStepStatus status;

  factory LearningStep.create({
    required String title,
    LearningStepType stepType = LearningStepType.output,
    LearningOutputType? outputType,
    String processGoal = '',
    String purpose = '',
    List<String> actions = const <String>[],
    String outputPrompt = '',
    String completionCriteria = '',
    List<String> methodTags = const <String>[],
    List<String> knowledgeTags = const <String>[],
  }) => LearningStep(
    id: _uuid.v4(),
    title: title,
    stepType: stepType,
    outputType: outputType,
    processGoal: processGoal,
    purpose: purpose,
    actions: actions,
    outputPrompt: outputPrompt,
    completionCriteria: completionCriteria,
    methodTags: methodTags,
    knowledgeTags: knowledgeTags,
  );

  LearningStep copyWith({
    String? title,
    LearningStepType? stepType,
    LearningOutputType? outputType,
    bool clearOutputType = false,
    String? processGoal,
    String? purpose,
    List<String>? actions,
    String? outputPrompt,
    String? completionCriteria,
    List<String>? methodTags,
    List<String>? knowledgeTags,
    LearningStepStatus? status,
  }) => LearningStep(
    id: id,
    title: title ?? this.title,
    stepType: stepType ?? this.stepType,
    outputType: clearOutputType ? null : (outputType ?? this.outputType),
    processGoal: processGoal ?? this.processGoal,
    purpose: purpose ?? this.purpose,
    actions: actions ?? this.actions,
    outputPrompt: outputPrompt ?? this.outputPrompt,
    completionCriteria: completionCriteria ?? this.completionCriteria,
    methodTags: methodTags ?? this.methodTags,
    knowledgeTags: knowledgeTags ?? this.knowledgeTags,
    status: status ?? this.status,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'title': title,
    'stepType': stepType.name,
    'outputType': outputType?.name,
    'processGoal': processGoal,
    'purpose': purpose,
    'actions': actions,
    'outputPrompt': outputPrompt,
    'completionCriteria': completionCriteria,
    'methodTags': methodTags,
    'knowledgeTags': knowledgeTags,
    'status': status.name,
  };

  factory LearningStep.fromJson(Map<String, dynamic> json) => LearningStep(
    id: json['id'] as String? ?? _uuid.v4(),
    title: json['title'] as String? ?? '',
    stepType: LearningStepType.fromName(json['stepType']),
    outputType: LearningOutputType.fromName(json['outputType']),
    processGoal: json['processGoal'] as String? ?? '',
    purpose: json['purpose'] as String? ?? '',
    actions:
        (json['actions'] as List<dynamic>?)?.whereType<String>().toList(
          growable: false,
        ) ??
        const <String>[],
    outputPrompt: json['outputPrompt'] as String? ?? '',
    completionCriteria: json['completionCriteria'] as String? ?? '',
    methodTags:
        (json['methodTags'] as List<dynamic>?)?.whereType<String>().toList(
          growable: false,
        ) ??
        const <String>[],
    knowledgeTags:
        (json['knowledgeTags'] as List<dynamic>?)?.whereType<String>().toList(
          growable: false,
        ) ??
        const <String>[],
    status: LearningStepStatus.fromName(json['status']),
  );
}

/// 学习阶段：若干步骤组成一个可检查的阶段。
class LearningPhase {
  const LearningPhase({
    required this.id,
    required this.title,
    this.summary = '',
    this.estimatedMinutes,
    this.steps = const <LearningStep>[],
  });

  final String id;
  final String title;
  final String summary;
  final int? estimatedMinutes;
  final List<LearningStep> steps;

  factory LearningPhase.create({
    required String title,
    String summary = '',
    int? estimatedMinutes,
    List<LearningStep> steps = const <LearningStep>[],
  }) => LearningPhase(
    id: _uuid.v4(),
    title: title,
    summary: summary,
    estimatedMinutes: estimatedMinutes,
    steps: steps,
  );

  LearningPhase copyWith({
    String? title,
    String? summary,
    int? estimatedMinutes,
    List<LearningStep>? steps,
  }) => LearningPhase(
    id: id,
    title: title ?? this.title,
    summary: summary ?? this.summary,
    estimatedMinutes: estimatedMinutes ?? this.estimatedMinutes,
    steps: steps ?? this.steps,
  );

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'title': title,
    'summary': summary,
    'estimatedMinutes': estimatedMinutes,
    'steps': steps
        .map((LearningStep item) => item.toJson())
        .toList(growable: false),
  };

  factory LearningPhase.fromJson(Map<String, dynamic> json) => LearningPhase(
    id: json['id'] as String? ?? _uuid.v4(),
    title: json['title'] as String? ?? '',
    summary: json['summary'] as String? ?? '',
    estimatedMinutes: (json['estimatedMinutes'] as num?)?.toInt(),
    steps:
        (json['steps'] as List<dynamic>?)
            ?.whereType<Map>()
            .map(
              (Map item) => LearningStep.fromJson(item.cast<String, dynamic>()),
            )
            .toList(growable: false) ??
        const <LearningStep>[],
  );

  static String encodeList(List<LearningPhase> phases) => jsonEncode(
    phases.map((LearningPhase item) => item.toJson()).toList(growable: false),
  );

  static List<LearningPhase> decodeList(String raw) {
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List) return const <LearningPhase>[];
      return decoded
          .whereType<Map>()
          .map(
            (Map item) => LearningPhase.fromJson(item.cast<String, dynamic>()),
          )
          .toList(growable: false);
    } catch (_) {
      return const <LearningPhase>[];
    }
  }
}

/// AI 学习计划：阶段路线 + 步骤，独立持久化。
class LearningPlan extends SyncEntity {
  const LearningPlan({
    required super.id,
    required super.createdAt,
    required super.updatedAt,
    required this.title,
    this.taskId,
    this.capabilityId,
    this.scheduledDate,
    this.goal = '',
    this.basics = '',
    this.timeBudgetMinutes,
    this.status = LearningPlanStatus.draft,
    this.scenario = LearningScenario.course,
    this.closureMode = LearningClosureMode.quick,
    this.version = 1,
    this.phasesJson = '[]',
    this.createdBy = 'user',
    this.insightIdsJson = '[]',
    super.deletedAt,
    super.syncStatus,
  });

  final String? taskId;

  /// 计划归属的能力/主题；独立学习计划也可以直接挂到主题。
  final String? capabilityId;

  /// 计划自身的排期日期：独立学习（无绑定任务）用它进入今日待学。
  final DateTime? scheduledDate;
  final String title;
  final String goal;
  final String basics;
  final int? timeBudgetMinutes;
  final LearningPlanStatus status;
  final LearningScenario scenario;
  final LearningClosureMode closureMode;
  final int version;
  final String phasesJson;

  /// ai / user
  final String createdBy;

  /// 引用的规律卡 id（JSON 数组字符串）。
  final String insightIdsJson;

  List<String> get insightIds {
    try {
      final Object? value = jsonDecode(insightIdsJson);
      if (value is List) {
        return value.whereType<String>().toList(growable: false);
      }
    } catch (_) {
      // 坏数据按未引用处理。
    }
    return const <String>[];
  }

  List<LearningPhase> get phases => LearningPhase.decodeList(phasesJson);

  factory LearningPlan.create({
    required String title,
    String? taskId,
    String? capabilityId,
    DateTime? scheduledDate,
    String goal = '',
    String basics = '',
    int? timeBudgetMinutes,
    LearningPlanStatus status = LearningPlanStatus.draft,
    LearningScenario scenario = LearningScenario.course,
    LearningClosureMode closureMode = LearningClosureMode.quick,
    List<LearningPhase> phases = const <LearningPhase>[],
    String createdBy = 'user',
    String insightIdsJson = '[]',
  }) {
    final DateTime now = DateTime.now();
    return LearningPlan(
      id: _uuid.v4(),
      createdAt: now,
      updatedAt: now,
      title: title,
      taskId: taskId,
      capabilityId: capabilityId,
      scheduledDate: scheduledDate,
      goal: goal,
      basics: basics,
      timeBudgetMinutes: timeBudgetMinutes,
      status: status,
      scenario: scenario,
      closureMode: closureMode,
      phasesJson: LearningPhase.encodeList(phases),
      createdBy: createdBy,
      insightIdsJson: insightIdsJson,
    );
  }

  LearningPlan copyWith({
    String? title,
    String? taskId,
    bool clearTaskId = false,
    String? capabilityId,
    bool clearCapabilityId = false,
    DateTime? scheduledDate,
    bool clearScheduledDate = false,
    String? goal,
    String? basics,
    int? timeBudgetMinutes,
    LearningPlanStatus? status,
    LearningScenario? scenario,
    LearningClosureMode? closureMode,
    int? version,
    List<LearningPhase>? phases,
    String? phasesJson,
    String? createdBy,
    String? insightIdsJson,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
    SyncStatus? syncStatus,
  }) => LearningPlan(
    id: id,
    createdAt: createdAt,
    updatedAt: updatedAt ?? DateTime.now(),
    taskId: clearTaskId ? null : (taskId ?? this.taskId),
    capabilityId: clearCapabilityId
        ? null
        : (capabilityId ?? this.capabilityId),
    scheduledDate: clearScheduledDate
        ? null
        : (scheduledDate ?? this.scheduledDate),
    title: title ?? this.title,
    goal: goal ?? this.goal,
    basics: basics ?? this.basics,
    timeBudgetMinutes: timeBudgetMinutes ?? this.timeBudgetMinutes,
    status: status ?? this.status,
    scenario: scenario ?? this.scenario,
    closureMode: closureMode ?? this.closureMode,
    version: version ?? this.version,
    phasesJson:
        phasesJson ??
        (phases == null ? this.phasesJson : LearningPhase.encodeList(phases)),
    createdBy: createdBy ?? this.createdBy,
    insightIdsJson: insightIdsJson ?? this.insightIdsJson,
    deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
    syncStatus: syncStatus ?? this.syncStatus,
  );

  @override
  Map<String, dynamic> toJson() => <String, dynamic>{
    ...baseToJson(),
    'taskId': taskId,
    'capabilityId': capabilityId,
    'scheduledDate': scheduledDate?.toIso8601String(),
    'title': title,
    'goal': goal,
    'basics': basics,
    'timeBudgetMinutes': timeBudgetMinutes,
    'status': status.name,
    'scenario': scenario.name,
    'closureMode': closureMode.name,
    'version': version,
    'phasesJson': phasesJson,
    'createdBy': createdBy,
    'insightIdsJson': insightIdsJson,
  };

  factory LearningPlan.fromJson(Map<String, dynamic> json) => LearningPlan(
    id: json['id'] as String? ?? _uuid.v4(),
    createdAt: parseDate(json['createdAt']),
    updatedAt: parseDate(json['updatedAt']),
    taskId: json['taskId'] as String?,
    capabilityId: json['capabilityId'] as String?,
    scheduledDate: parseNullableDate(json['scheduledDate']),
    title: json['title'] as String? ?? '',
    goal: json['goal'] as String? ?? '',
    basics: json['basics'] as String? ?? '',
    timeBudgetMinutes: (json['timeBudgetMinutes'] as num?)?.toInt(),
    status: LearningPlanStatus.fromName(json['status']),
    scenario: LearningScenario.fromName(json['scenario']),
    closureMode: LearningClosureMode.fromName(json['closureMode']),
    version: (json['version'] as num?)?.toInt() ?? 1,
    phasesJson: json['phasesJson'] as String? ?? '[]',
    createdBy: json['createdBy'] as String? ?? 'user',
    insightIdsJson: json['insightIdsJson'] as String? ?? '[]',
    deletedAt: parseNullableDate(json['deletedAt']),
    syncStatus: SyncStatus.fromName(json['syncStatus']),
  );
}
