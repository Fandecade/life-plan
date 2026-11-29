import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_planner/app/app.dart';
import 'package:life_planner/app/bootstrap.dart';
import 'package:life_planner/core/models/models.dart';

void main() {
  late AppBootstrap bootstrap;
  late Directory tempDir;
  late ActionItem learningTask;
  late ActionItem secondTask;
  late ActionItem plainTask;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('life_planner_learn_ui');
    bootstrap = await AppBootstrap.create(storagePath: tempDir.path);
    learningTask = bootstrap.actions.all.firstWhere(
      (ActionItem item) => item.executionMode == ExecutionMode.outputLearning,
    );
    // 预置一个进行中的会话，用于验证草稿卡片与右键取消。
    await bootstrap.learningSessions.put(
      LearningSession.create(
        actionItemId: learningTask.id,
        title: learningTask.title,
      ),
    );

    // 另一个没有会话的输出式学习任务，用于验证「开始学习 → 新建计划」。
    secondTask = await bootstrap.actions.create(
      title: '读《复盘的方法》引言',
      capabilityId: learningTask.capabilityId,
      executionMode: ExecutionMode.outputLearning,
    );

    // 预置一条已归档成果（计划步骤 + 步骤输出），用于验证成果库分块展示。
    final LearningPlan archivedPlan = LearningPlan.create(
      title: secondTask.title,
      taskId: secondTask.id,
      status: LearningPlanStatus.completed,
      phases: <LearningPhase>[
        LearningPhase.create(
          title: '阶段一',
          steps: <LearningStep>[LearningStep.create(title: '课前/读前设问')],
        ),
      ],
    );
    await bootstrap.learningPlans.put(archivedPlan);
    final LearningStep archivedStep = archivedPlan.phases.first.steps.first;
    final LearningSession archived = LearningSession.create(
      actionItemId: secondTask.id,
      title: secondTask.title,
    ).copyWith(
      planId: archivedPlan.id,
      phaseId: archivedPlan.phases.first.id,
      stepId: archivedStep.id,
      stepOutputsJson: jsonEncode(<Map<String, dynamic>>[
        <String, dynamic>{
          'stepId': archivedStep.id,
          'output': '第一次要点',
          'blockers': '边界不清',
          'link': 'https://example.com/note',
        },
      ]),
      isFinished: true,
      completedAt: DateTime(2026, 11, 20),
    );
    await bootstrap.learningSessions.put(archived);

    // 普通标准任务：用于验证新建学习绑定后转为输出式学习。
    plainTask = await bootstrap.actions.create(title: '普通标准任务');
  });

  tearDownAll(() async {
    bootstrap.dispose();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  testWidgets('学习计划内合并今日待学与进行中', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(LifePlannerApp(bootstrap: bootstrap));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('输出式学习').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.textContaining('学习计划'), findsWidgets);
    expect(find.textContaining('间隔复习'), findsWidgets);
    expect(find.textContaining('输出成果库'), findsWidgets);
    expect(find.textContaining('进行中草稿'), findsNothing);
    expect(find.textContaining('今日待学'), findsWidgets);
    expect(find.textContaining('进行中 ·'), findsWidgets);

    // 开始学习会打开新建学习计划编辑器
    await tester.tap(find.text(secondTask.title).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('新建学习计划'), findsOneWidget);

    await tester.tap(find.text('取消'));
    await tester.pump();
  });


  testWidgets('进行中的草稿可右键取消，任务回到待学', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(LifePlannerApp(bootstrap: bootstrap));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('输出式学习').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));


    final LearningSession session = bootstrap.learningSessions.inProgress.first;
    final ActionItem task = bootstrap.actions.byId(session.actionItemId)!;

    await tester.tap(
      find.text(task.title).first,
      buttons: kSecondaryMouseButton,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('取消本次学习'), findsOneWidget);

    await tester.tap(find.text('取消本次学习'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('取消本次学习？'), findsOneWidget);

    await tester.tap(find.text('确认取消'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      bootstrap.learningSessions.inProgressFor(task.id),
      isNull,
      reason: '取消后草稿应从进行中移除',
    );
  });

  testWidgets('输出成果按步骤分块并可全部收起', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(LifePlannerApp(bootstrap: bootstrap));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('输出式学习').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.textContaining('输出成果库'));
    await tester.pump();

    await tester.tap(find.text('查看').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('输出成果'), findsOneWidget);
    expect(find.text('全部收起'), findsOneWidget);
    expect(find.text('1 课前/读前设问'), findsWidgets);
    expect(find.text('第一次要点'), findsWidgets);
    expect(find.text('卡点速记'), findsWidgets);

    await tester.tap(find.text('全部收起'));
    await tester.pump();
    expect(find.text('第一次要点'), findsNothing);
    expect(find.text('全部展开'), findsOneWidget);
  });

  testWidgets('新建学习可绑定普通任务并转为输出式学习', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(LifePlannerApp(bootstrap: bootstrap));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text('输出式学习').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.text('新建学习'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('新建学习计划'), findsOneWidget);
    await tester.tap(find.text('不绑定任务'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.text(plainTask.title).last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text(plainTask.title), findsWidgets);

    await tester.enterText(find.byType(TextField).first, '绑定任务学习');
    await tester.pump();

    await tester.tap(find.text('保存计划'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    for (int i = 0; i < 12; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 40)),
      );
      await tester.pump();
    }

    LearningPlan? plan;
    for (final LearningPlan item in bootstrap.learningPlans.all) {
      if (item.taskId == plainTask.id) plan = item;
    }
    expect(plan, isNotNull, reason: '计划应绑定所选任务');
    final ActionItem? saved = bootstrap.actions.byId(plainTask.id);
    expect(saved?.executionMode, ExecutionMode.outputLearning);
  });
}