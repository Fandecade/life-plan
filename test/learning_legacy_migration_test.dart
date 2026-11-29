import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:life_planner/app/bootstrap.dart';
import 'package:life_planner/core/models/models.dart';
import 'package:life_planner/core/services/learning_legacy_migration.dart';

void main() {
  late AppBootstrap bootstrap;
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('life_planner_migration');
    bootstrap = await AppBootstrap.create(storagePath: tempDir.path);
  });

  tearDownAll(() async {
    bootstrap.dispose();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  Future<int> migrate() {
    return LearningLegacyMigration.run(
      sessions: bootstrap.learningSessions,
      plans: bootstrap.learningPlans,
      actions: bootstrap.actions,
      settings: bootstrap.db.settings,
    );
  }

  test('完整档旧会话迁移为 legacy 计划，进度与输出保留', () async {
    final LearningDraft draft = LearningDraft.custom(
      type: LearningType.declarative,
      steps: const <LearningStepSeed>[
        LearningStepSeed(title: '设问', content: '我已知什么？'),
        LearningStepSeed(title: '输出', content: ''),
      ],
      mode: LearningMode.full,
    );
    final LearningSession session = LearningSession.create(
      actionItemId: 'legacy-task',
      title: '贝叶斯入门',
    ).copyWith(stepsDataJson: draft.encode());
    await bootstrap.learningSessions.put(session);
    await bootstrap.db.settings.delete(LearningLegacyMigration.versionKey);

    expect(await migrate(), 1);

    final LearningSession bound = bootstrap.learningSessions.byId(session.id)!;
    expect(bound.planId, isNotEmpty);
    final LearningPlan plan = bootstrap.learningPlans.byId(bound.planId)!;
    expect(plan.title, '贝叶斯入门');
    expect(plan.status, LearningPlanStatus.inProgress);
    expect(plan.closureMode, LearningClosureMode.full);
    expect(plan.scenario, LearningScenario.course);
    expect(plan.createdBy, 'migration');
    expect(plan.phases.length, 1);
    expect(plan.phases.first.title, '贝叶斯入门');
    expect(plan.phases.first.steps.length, 2);
    expect(plan.phases.first.steps.first.status, LearningStepStatus.done);
    expect(plan.phases.first.steps.last.status, LearningStepStatus.notStarted);
    expect(plan.phases.first.steps.first.stepType, LearningStepType.preview);
    expect(bound.stepId, plan.phases.first.steps.last.id);

    final List<dynamic> outputs =
        jsonDecode(bound.stepOutputsJson) as List<dynamic>;
    expect(outputs.length, 1);
    expect((outputs.first as Map<String, dynamic>)['output'], '我已知什么？');

    expect(await migrate(), 0);
    expect(bootstrap.learningPlans.all.length, 1);
  });

  test('微输出旧会话迁移为已完成单步计划', () async {
    final LearningDraft draft = LearningDraft(
      type: LearningType.custom,
      mode: LearningMode.quick,
      quickSteps: const <LearningStepDraft>[
        LearningStepDraft(key: 'quick', text: '一句话核心结论'),
      ],
      fullSteps: const <LearningStepDraft>[
        LearningStepDraft(key: 'custom-0', text: '一句话核心结论'),
      ],
    );
    final LearningSession session =
        LearningSession.create(
          actionItemId: 'legacy-quick',
          title: '微输出记录',
          learningType: LearningType.custom,
          mode: LearningMode.quick,
        ).copyWith(
          stepsDataJson: draft.encode(),
          isFinished: true,
          completedAt: DateTime(2026, 1, 10),
        );
    await bootstrap.learningSessions.put(session);
    await bootstrap.db.settings.delete(LearningLegacyMigration.versionKey);

    expect(await migrate(), 1);

    final LearningSession bound = bootstrap.learningSessions.byId(session.id)!;
    final LearningPlan plan = bootstrap.learningPlans.byId(bound.planId)!;
    expect(plan.status, LearningPlanStatus.completed);
    expect(plan.closureMode, LearningClosureMode.quick);
    expect(plan.phases.first.steps.length, 1);
    final LearningStep step = plan.phases.first.steps.first;
    expect(step.stepType, LearningStepType.output);
    expect(step.outputType, LearningOutputType.blankRecall);
    expect(step.status, LearningStepStatus.done);

    final List<dynamic> outputs =
        jsonDecode(bound.stepOutputsJson) as List<dynamic>;
    expect(outputs.length, 1);
  });
}
