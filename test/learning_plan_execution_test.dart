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
    tempDir = await Directory.systemTemp.createTemp('life_planner_exec');
    bootstrap = await AppBootstrap.create(storagePath: tempDir.path);
  });

  tearDownAll(() async {
    bootstrap.dispose();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  Future<void> openExecution(
    WidgetTester tester, {
    required LearningPlan plan,
    required LearningSession session,
  }) async {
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
  }

  Future<void> settleWrites(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    for (int i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump();
    }
  }

  test('scheduleIntervals 生成 1/3/7/15/30 天节点且可重复调用去重', () async {
    await bootstrap.learningReviews.scheduleIntervals(
      sessionId: 'session-1',
      actionItemId: 'task-1',
      base: DateTime(2026, 1, 1),
    );
    final List<LearningReview> first = bootstrap.learningReviews.forSession(
      'session-1',
    );
    expect(first.length, 5);
    expect(
      first.map((LearningReview review) => review.intervalDays).toSet(),
      <int>{1, 3, 7, 15, 30},
    );
    expect(
      first.firstWhere((LearningReview item) => item.intervalDays == 1).dueDate,
      DateTime(2026, 1, 2),
    );

    await bootstrap.learningReviews.scheduleIntervals(
      sessionId: 'session-1',
      actionItemId: 'task-1',
      base: DateTime(2026, 1, 1),
    );
    expect(bootstrap.learningReviews.forSession('session-1').length, 5);
  });

  testWidgets('通过自检后完成计划并生成复习提醒', (WidgetTester tester) async {
    final LearningPlan plan = LearningPlan.create(
      title: '闭环计划',
      phases: <LearningPhase>[
        LearningPhase.create(
          title: '阶段一',
          steps: <LearningStep>[
            LearningStep.create(title: '费曼输出', processGoal: '讲给外行听'),
          ],
        ),
      ],
    );
    final LearningStep step = plan.phases.first.steps.first;
    final LearningSession session = LearningSession.create(
      actionItemId: 'task-exec',
      title: '闭环计划',
    ).copyWith(planId: plan.id, phaseId: plan.phases.first.id, stepId: step.id);
    await tester.runAsync(() => bootstrap.learningPlans.put(plan));
    await tester.runAsync(() => bootstrap.learningSessions.put(session));

    await openExecution(tester, plan: plan, session: session);

    expect(find.text('阶段 1 · 阶段一'), findsOneWidget);
    expect(find.textContaining('过程目标：讲给外行听'), findsOneWidget);

    await tester.tap(find.text('完成本阶段'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('闭环自检'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppChip, '通过'));
    await tester.pump();
    await tester.tap(find.text('保存自检'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await settleWrites(tester);

    final LearningSession? saved = bootstrap.learningSessions.byId(session.id);
    expect(saved?.isFinished, isTrue);
    final Map<String, dynamic> closure =
        jsonDecode(saved!.closureJson) as Map<String, dynamic>;
    expect(closure['result'], 'pass');

    final List<LearningReview> reviews = bootstrap.learningReviews.forSession(
      session.id,
    );
    expect(reviews.length, 5);
    expect(
      reviews.map((LearningReview review) => review.intervalDays).toSet(),
      <int>{1, 3, 7, 15, 30},
    );

    final LearningPlan? savedPlan = bootstrap.learningPlans.byId(plan.id);
    expect(savedPlan?.status, LearningPlanStatus.completed);
  });
}
