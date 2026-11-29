import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_planner/app/bootstrap.dart';
import 'package:life_planner/app/theme/app_theme.dart';
import 'package:life_planner/app/theme/ui_style.dart';
import 'package:life_planner/core/database/repositories.dart';
import 'package:life_planner/core/models/models.dart';
import 'package:life_planner/modules/output_learning/learning_plan_execution_page.dart';
import 'package:provider/provider.dart';

void main() {
  late AppBootstrap bootstrap;
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('life_planner_timing');
    bootstrap = await AppBootstrap.create(storagePath: tempDir.path);
  });

  tearDownAll(() async {
    bootstrap.dispose();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  testWidgets('学习计时可手动开始、暂停并写入会话', (WidgetTester tester) async {
    final LearningPlan plan = LearningPlan.create(
      title: '计时计划',
      phases: <LearningPhase>[
        LearningPhase.create(
          title: '阶段一',
          steps: <LearningStep>[
            LearningStep.create(title: '第一步'),
            LearningStep.create(title: '第二步'),
          ],
        ),
      ],
    );
    final LearningSession session = LearningSession.create(
      actionItemId: 'task-timing',
      title: '计时计划',
    ).copyWith(
      planId: plan.id,
      phaseId: plan.phases.first.id,
      stepId: plan.phases.first.steps.first.id,
    );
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

    expect(find.text('开始计时'), findsOneWidget);

    await tester.tap(find.text('开始计时'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));

    expect(find.textContaining('暂停'), findsOneWidget);
    expect(find.text('00:03 · 暂停'), findsOneWidget);

    await tester.tap(find.textContaining('暂停'));
    await tester.pump();
    for (int i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump();
    }

    final LearningSession? saved = bootstrap.learningSessions.byId(session.id);
    expect(saved?.elapsedSeconds, greaterThanOrEqualTo(3));
    expect(find.textContaining('继续'), findsOneWidget);
  });
}