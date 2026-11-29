import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_planner/app/bootstrap.dart';
import 'package:life_planner/app/theme/app_theme.dart';
import 'package:life_planner/app/theme/ui_style.dart';
import 'package:life_planner/core/database/repositories.dart';
import 'package:life_planner/core/models/models.dart';
import 'package:life_planner/core/widgets/app_chip.dart';
import 'package:life_planner/modules/output_learning/learning_plan_execution_page.dart';
import 'package:provider/provider.dart';

void main() {
  late AppBootstrap bootstrap;
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('life_planner_blocked');
    bootstrap = await AppBootstrap.create(storagePath: tempDir.path);
  });

  tearDownAll(() async {
    bootstrap.dispose();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  testWidgets('卡住时保留计划进行中且不生成复习提醒', (WidgetTester tester) async {
    final LearningPlan plan = LearningPlan.create(
      title: '卡住计划',
      phases: <LearningPhase>[
        LearningPhase.create(
          title: '阶段二',
          steps: <LearningStep>[LearningStep.create(title: '白纸默写')],
        ),
      ],
    );
    final LearningStep step = plan.phases.first.steps.first;
    final LearningSession session = LearningSession.create(
      actionItemId: 'task-blocked',
      title: '卡住计划',
    ).copyWith(planId: plan.id, phaseId: plan.phases.first.id, stepId: step.id);
    await tester.runAsync(() => bootstrap.learningPlans.put(plan));
    await tester.runAsync(() => bootstrap.learningSessions.put(session));

    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<LearningPlanRepository>.value(
            value: bootstrap.learningPlans,
          ),
          ChangeNotifierProvider<LearningSessionRepository>.value(
            value: bootstrap.learningSessions,
          ),
          ChangeNotifierProvider<LearningReviewRepository>.value(
            value: bootstrap.learningReviews,
          ),
        ],
        child: MaterialApp(
          theme: AppTheme.refreshLight(AppAccentTheme.sage),
          home: Scaffold(
            body: Builder(
              builder: (BuildContext context) => Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => LearningPlanExecutionPage(
                        planId: plan.id,
                        phaseId: plan.phases.first.id,
                        sessionId: session.id,
                      ),
                    ),
                  ),
                  child: const Text('进入执行'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('进入执行'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.text('完成本阶段'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.widgetWithText(AppChip, '卡住'));
    await tester.pump();
    expect(find.text('错因（可选）'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppChip, '逻辑断层'));
    await tester.pump();
    await tester.tap(find.text('保存自检'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(seconds: 5));
    for (int i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump();
    }

    final LearningSession? saved = bootstrap.learningSessions.byId(session.id);
    expect(saved?.isFinished, isFalse);
    final Map<String, dynamic> closure =
        jsonDecode(saved!.closureJson) as Map<String, dynamic>;
    expect(closure['result'], 'blocked');
    expect(closure['errorType'], '逻辑断层');
    expect(bootstrap.learningReviews.forSession(session.id), isEmpty);

    final LearningPlan? savedPlan = bootstrap.learningPlans.byId(plan.id);
    expect(savedPlan?.status, LearningPlanStatus.inProgress);
  });
}
