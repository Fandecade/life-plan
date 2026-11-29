import 'dart:convert';

import 'package:hive/hive.dart';

import '../database/repositories.dart';
import '../models/models.dart';
import '../utils/date_utils.dart';

/// 把旧「四步学习会话」迁移为 legacy 学习计划：一次性、幂等。
///
/// 旧会话的 `learningType / mode / stepsDataJson` 已从模型移除，
/// 因此这里直接读取 Hive 里的原始 JSON，保证未迁移数据仍能还原。
class LearningLegacyMigration {
  const LearningLegacyMigration._();

  static const String versionKey = 'learning.legacyMigrationVersion';
  static const int currentVersion = 1;

  static const String _quickStepTitle = '5 分钟微输出';
  static const String _quickStepGuide = '合上资料，用一句话写下核心结论，再记下一个卡壳点。';

  static const List<String> _defaultTitles = <String>[
    '课前/读前设问',
    '独立输出',
    '回源修正',
    '输出校验与间隔排期',
  ];

  /// 返回本次迁移的会话数量；已迁移过时返回 0。
  static Future<int> run({
    required LearningSessionRepository sessions,
    required LearningPlanRepository plans,
    required ActionItemRepository actions,
    required Box<String> rawSessions,
    required Box<dynamic> settings,
  }) async {
    final int done = (settings.get(versionKey) as num?)?.toInt() ?? 0;
    if (done >= currentVersion) return 0;

    int migrated = 0;
    for (final LearningSession session in sessions.all) {
      if (session.planId.isNotEmpty) continue;
      final Map<String, dynamic> legacy = _legacyJson(rawSessions, session.id);
      final _LegacyDraft draft = _LegacyDraft.parse(
        legacy['stepsDataJson'] as String?,
      );
      final String typeName =
          legacy['learningType'] as String? ?? 'declarative';
      final bool quick = (legacy['mode'] as String? ?? 'full') == 'quick';
      final ActionItem? task = actions.byId(session.actionItemId);
      final String title = _titleOf(session, task);
      final List<LearningStep> steps = _stepsOf(quick, draft);

      final LearningPhase phase = LearningPhase.create(
        title: title,
        steps: steps,
      );
      final LearningPlan plan = LearningPlan.create(
        title: title,
        taskId: session.actionItemId.isEmpty ? null : session.actionItemId,
        status: session.isFinished
            ? LearningPlanStatus.completed
            : LearningPlanStatus.inProgress,
        scenario: _scenarioOf(typeName),
        closureMode: quick
            ? LearningClosureMode.quick
            : LearningClosureMode.full,
        phases: <LearningPhase>[phase],
        createdBy: 'migration',
      );
      await plans.put(plan);

      final LearningStep next = steps.firstWhere(
        (LearningStep step) => step.status != LearningStepStatus.done,
        orElse: () => steps.last,
      );
      await sessions.put(
        session.copyWith(
          planId: plan.id,
          phaseId: phase.id,
          stepId: next.id,
          stepOutputsJson: jsonEncode(
            _outputsOf(session, draft, steps, quick),
          ),
        ),
      );
      migrated++;
    }
    await settings.put(versionKey, currentVersion);
    return migrated;
  }

  static Map<String, dynamic> _legacyJson(Box<String> box, String id) {
    final String? raw = box.get(id);
    if (raw == null) return const <String, dynamic>{};
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is Map) return decoded.cast<String, dynamic>();
      return const <String, dynamic>{};
    } catch (_) {
      return const <String, dynamic>{};
    }
  }

  static String _titleOf(LearningSession session, ActionItem? task) {
    final String own = session.title.trim();
    if (own.isNotEmpty) return own;
    final String taskTitle = task?.title.trim() ?? '';
    if (taskTitle.isNotEmpty) return taskTitle;
    return '学习记录 · ${AppDate.monthDayLabel(session.createdAt)}';
  }

  static List<LearningStep> _stepsOf(bool quick, _LegacyDraft draft) {
    final List<String> titles = draft.customTitles.isNotEmpty
        ? draft.customTitles
        : (quick ? <String>[_quickStepTitle] : _defaultTitles);
    return <LearningStep>[
      for (int index = 0; index < titles.length; index++)
        LearningStep.create(
          title: titles[index],
          stepType: quick
              ? LearningStepType.output
              : (index == 0
                    ? LearningStepType.preview
                    : LearningStepType.output),
          outputType: quick
              ? LearningOutputType.blankRecall
              : (index == 1 ? LearningOutputType.feynman : null),
          outputPrompt: quick ? _quickStepGuide : '',
        ).copyWith(
          status: draft.textAt(index, quick).trim().isEmpty
              ? LearningStepStatus.notStarted
              : LearningStepStatus.done,
        ),
    ];
  }

  static List<Map<String, dynamic>> _outputsOf(
    LearningSession session,
    _LegacyDraft draft,
    List<LearningStep> steps,
    bool quick,
  ) {
    final String completedAt = (session.completedAt ?? session.updatedAt)
        .toIso8601String();
    return <Map<String, dynamic>>[
      for (int index = 0; index < steps.length; index++)
        if (draft.textAt(index, quick).trim().isNotEmpty)
          <String, dynamic>{
            'stepId': steps[index].id,
            'output': draft.textAt(index, quick),
            'blockers': draft.blocker,
            'link': draft.link,
            'completedAt': completedAt,
          },
    ];
  }

  static LearningScenario _scenarioOf(String typeName) {
    switch (typeName) {
      case 'project':
      case 'procedural':
        return LearningScenario.project;
      case 'language':
        return LearningScenario.language;
      default:
        return LearningScenario.course;
    }
  }
}

/// 旧 `LearningDraft` JSON 的最小读取器（字段已从模型移除）。
class _LegacyDraft {
  const _LegacyDraft({
    this.customTitles = const <String>[],
    this.fullTexts = const <String>[],
    this.quickText = '',
    this.blocker = '',
    this.link = '',
  });

  final List<String> customTitles;
  final List<String> fullTexts;
  final String quickText;
  final String blocker;
  final String link;

  static _LegacyDraft parse(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const _LegacyDraft();
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map) return const _LegacyDraft();
      final Map<String, dynamic> json = decoded.cast<String, dynamic>();
      final List<String> quick = _stepTexts(json['quick']);
      return _LegacyDraft(
        customTitles: _strings(json['customTitles']),
        fullTexts: _stepTexts(json['full']),
        quickText: quick.isEmpty ? '' : quick.first,
        blocker: '${json['blocker'] ?? ''}'.trim(),
        link: '${json['link'] ?? ''}'.trim(),
      );
    } catch (_) {
      return const _LegacyDraft();
    }
  }

  String textAt(int index, bool quick) {
    if (quick) return quickText;
    return index < fullTexts.length ? fullTexts[index] : '';
  }

  static List<String> _strings(Object? raw) => raw is List
      ? raw.whereType<String>().toList(growable: false)
      : const <String>[];

  static List<String> _stepTexts(Object? raw) {
    if (raw is! List) return const <String>[];
    return <String>[
      for (final Object? item in raw)
        if (item is Map) '${item['text'] ?? ''}',
    ];
  }
}