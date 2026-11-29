import 'package:flutter_test/flutter_test.dart';
import 'package:life_planner/core/models/models.dart';

void main() {
  test('LearningPlan 阶段/步骤 JSON 往返', () {
    final LearningStep step1 = LearningStep.create(
      title: '建立认知',
      stepType: LearningStepType.preview,
      outputType: LearningOutputType.blankRecall,
      processGoal: '25 分钟专注输出',
      purpose: '理解图与节点',
      actions: <String>['读介绍', '画一个简单图'],
      outputPrompt: '用自己的话解释 GCN 的应用场景',
      completionCriteria: '能说出 3 个应用场景',
      methodTags: <String>['feynman', 'activeRecall'],
      knowledgeTags: <String>['GCN'],
    );
    final LearningStep step2 = LearningStep.create(
      title: '实现传播',
      actions: <String>['写最小代码'],
    );
    final LearningPhase phase = LearningPhase.create(
      title: '阶段一：建立认知',
      summary: '先理解再动手',
      estimatedMinutes: 60,
      steps: <LearningStep>[step1, step2],
    );
    final LearningPlan plan = LearningPlan.create(
      title: 'GCN 基本原理与实现',
      goal: '理解公式并实现简单 GCN',
      basics: '图神经网络零基础',
      timeBudgetMinutes: 180,
      scenario: LearningScenario.project,
      closureMode: LearningClosureMode.full,
      phases: <LearningPhase>[phase],
      createdBy: 'ai',
    );

    final LearningPlan decoded = LearningPlan.fromJson(plan.toJson());
    expect(decoded.title, 'GCN 基本原理与实现');
    expect(decoded.status, LearningPlanStatus.draft);
    expect(decoded.createdBy, 'ai');
    expect(decoded.scenario, LearningScenario.project);
    expect(decoded.closureMode, LearningClosureMode.full);
    expect(
      decoded.phases.single.steps.first.stepType,
      LearningStepType.preview,
    );
    expect(
      decoded.phases.single.steps.first.outputType,
      LearningOutputType.blankRecall,
    );
    expect(decoded.phases.single.steps.first.processGoal, '25 分钟专注输出');
    expect(decoded.phases.single.title, '阶段一：建立认知');
    expect(decoded.phases.single.estimatedMinutes, 60);
    expect(decoded.phases.single.steps.length, 2);
    expect(decoded.phases.single.steps.first.actions, <String>[
      '读介绍',
      '画一个简单图',
    ]);
    expect(decoded.phases.single.steps.first.methodTags, <String>[
      'feynman',
      'activeRecall',
    ]);
    expect(
      decoded.phases.single.steps.first.status,
      LearningStepStatus.notStarted,
    );

    final LearningPlan copied = decoded.copyWith(
      status: LearningPlanStatus.confirmed,
      version: 2,
      phases: <LearningPhase>[
        decoded.phases.single.copyWith(steps: <LearningStep>[step2]),
      ],
    );
    expect(copied.status, LearningPlanStatus.confirmed);
    expect(copied.version, 2);
    expect(copied.phases.single.steps.single.title, '实现传播');
  });

  test('LearningSession 新增 plan/phase/step 字段 JSON 往返', () {
    final LearningSession session =
        LearningSession.create(
          actionItemId: 'task-1',
          title: 'GCN 学习',
        ).copyWith(
          planId: 'plan-1',
          phaseId: 'phase-1',
          stepId: 'step-1',
          stepOutputsJson:
              '[{"stepId":"step-1","output":"ok","blockers":"","link":""}]',
          closureJson: '{"result":"pass","errorType":""}',
        );

    final LearningSession decoded = LearningSession.fromJson(session.toJson());
    expect(decoded.planId, 'plan-1');
    expect(decoded.phaseId, 'phase-1');
    expect(decoded.stepId, 'step-1');
    expect(decoded.stepOutputsJson, contains('"output":"ok"'));
    expect(decoded.closureJson, contains('"result":"pass"'));
    expect(decoded.title, 'GCN 学习');
  });
}
