import 'dart:convert';

import 'package:hive/hive.dart';

import '../database/repositories.dart';
import '../models/models.dart';
import '../utils/date_utils.dart';

/// 把旧「四步学习会话」迁移为 legacy 学习计划：一次性、幂等。
///
/// 迁移只补 plan/phase/step 绑定与步骤输出，不改动原有 `stepsDataJson`，
/// 因此回滚只需删除新建的计划并清空版本标记。
class LearningLegacyMigration {
  const LearningLegacyMigration._();

  static const String versionKey = 'learning.legacyMigrationVersion';
  static const int currentVersion = 1;

  /// 返回本次迁移的会话数量；已迁移过时返回 0。
  static Future<int> run({
    required LearningSessionRepository sessions,
    required LearningPlanRepository plans,
    required ActionItemRepository actions,
    required Box<dynamic> settings,
  }) async {
    final int done = (settings.get(versionKey) as num?)?.toInt() ?? 0;
    if (done >= currentVersion) return 0;

    int migrated = 0;
    for (final LearningSession session in sessions.all) {
      if (session.planId.isNotEmpty) continue;
      final ActionItem? task = actions.byId(session.actionItemId);
      final LearningDraft draft = LearningDraft.decode(
        session.stepsDataJson,
        session.learningType,
      );
      final String title = _titleOf(session, task);
      final List<LearningStep> steps = _stepsOf(session, draft);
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
        scenario: _scenarioOf(session.learningType),
        closureMode: session.mode == LearningMode.quick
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
          stepOutputsJson: jsonEncode(_outputsOf(session, draft, steps)),
        ),
      );
      migrated++;
    }
    await settings.put(versionKey, currentVersion);
    return migrated;
  }

  static String _titleOf(LearningSession session, ActionItem? task) {
    final String own = session.title.trim();
    if (own.isNotEmpty) return own;
    final String taskTitle = task?.title.trim() ?? '';
    if (taskTitle.isNotEmpty) return taskTitle;
    return '学习记录 · ${AppDate.monthDayLabel(session.createdAt)}';
  }

  static List<LearningStep> _stepsOf(
    LearningSession session,
    LearningDraft draft,
  ) {
    final bool quick = session.mode == LearningMode.quick;
    final List<String> titles = draft.customTitles.isNotEmpty
        ? draft.customTitles
        : (quick
              ? <String>[quickOutputStep.title]
              : methodOf(session.learningType).steps
                    .map((LearningStepTemplate step) => step.title)
                    .toList(growable: false));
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
          outputPrompt: quick ? quickOutputStep.guide : '',
        ).copyWith(
          status: _textAt(draft, index).trim().isEmpty
              ? LearningStepStatus.notStarted
              : LearningStepStatus.done,
        ),
    ];
  }

  static String _textAt(LearningDraft draft, int index) {
    if (draft.isQuick) {
      return draft.quickSteps.isEmpty ? '' : draft.quickSteps.first.text;
    }
    return index < draft.fullSteps.length ? draft.fullSteps[index].text : '';
  }

  static List<Map<String, dynamic>> _outputsOf(
    LearningSession session,
    LearningDraft draft,
    List<LearningStep> steps,
  ) {
    final String completedAt = (session.completedAt ?? session.updatedAt)
        .toIso8601String();
    return <Map<String, dynamic>>[
      for (int index = 0; index < steps.length; index++)
        if (_textAt(draft, index).trim().isNotEmpty)
          <String, dynamic>{
            'stepId': steps[index].id,
            'output': _textAt(draft, index),
            'blockers': draft.blocker,
            'link': draft.link,
            'completedAt': completedAt,
          },
    ];
  }

  static LearningScenario _scenarioOf(LearningType type) => switch (type) {
    LearningType.declarative => LearningScenario.course,
    LearningType.procedural => LearningScenario.project,
    LearningType.project => LearningScenario.project,
    LearningType.language => LearningScenario.language,
    LearningType.custom => LearningScenario.course,
  };
}
