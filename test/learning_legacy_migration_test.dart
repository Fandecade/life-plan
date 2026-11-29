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
      rawSessions: bootstrap.db.learningSessions,
      settings: bootstrap.db.settings,
    );
  }

  Future<void> seedLegacy({
    required String id,
    required String actionItemId,
    required String title,
    String learningType = 'declarative',
    String mode = 'full',
    required Map<String, dynamic> draft,
    bool finished = false,
    DateTime? completedAt,
  }) async {
    final DateTime createdAt = DateTime(2026, 1, 1);
    await bootstrap.db.learningSessions.put(
      id,
      jsonEncode(<String, dynamic>{
        'id': id,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': createdAt.toIso8601String(),
        'actionItemId': actionItemId,
        'title': title,
        'learningType': learningType,
        'mode': mode,
        'stepsDataJson': jsonEncode(draft),
        'isFinished': finished,
        if (completedAt != null) 'completedAt': completedAt.toIso8601String(),
        'syncStatus': 'localOnly',
      }),
    );
  }

  test('完整档旧会话迁移为 legacy 计划，进度与输出保留', () async {
    await seedLegacy(
      id: 'legacy-1',
      actionItemId: 'legacy-task',
      title: '贝叶斯入门',
      draft: <String, dynamic>{
        'customTitles': <String>['设问', '输出'],
        'full': <Map<String, dynamic>>[
          <String, dynamic>{'key': 'custom-0', 'text': '我已知什么？'},
          <String, dynamic>{'key': 'custom-1', 'text': ''},
        ],
      },
    );
    await bootstrap.db.settings.delete(LearningLegacyMigration.versionKey);

    expect(await migrate(), 1);

    final List<LearningPlan> plans = bootstrap.learningPlans.all;
    final LearningPlan plan = plans.firstWhere(
      (LearningPlan item) => item.title == '贝叶斯入门',
    );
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

    final LearningSession bound = bootstrap.learningSessions.byId('legacy-1')!;
    expect(bound.planId, plan.id);
    expect(bound.phaseId, plan.phases.first.id);
    expect(bound.stepId, plan.phases.first.steps.last.id);
    final List<dynamic> outputs =
        jsonDecode(bound.stepOutputsJson) as List<dynamic>;
    expect(outputs.length, 1);
    expect((outputs.first as Map<String, dynamic>)['output'], '我已知什么？');

    expect(await migrate(), 0);
    expect(
      bootstrap.learningPlans.all
          .where((LearningPlan item) => item.title == '贝叶斯入门')
          .length,
      1,
    );
  });

  test('微输出旧会话迁移为已完成单步计划', () async {
    await seedLegacy(
      id: 'legacy-2',
      actionItemId: 'legacy-quick',
      title: '微输出记录',
      learningType: 'custom',
      mode: 'quick',
      draft: <String, dynamic>{
        'quick': <Map<String, dynamic>>[
          <String, dynamic>{'key': 'quick', 'text': '一句话核心结论'},
        ],
      },
      finished: true,
      completedAt: DateTime(2026, 1, 10),
    );
    await bootstrap.db.settings.delete(LearningLegacyMigration.versionKey);

    expect(await migrate(), 1);

    final LearningSession bound = bootstrap.learningSessions.byId('legacy-2')!;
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