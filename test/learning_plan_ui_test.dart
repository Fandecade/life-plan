import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_planner/app/bootstrap.dart';
import 'package:life_planner/app/theme/app_theme.dart';
import 'package:life_planner/app/theme/ui_style.dart';
import 'package:life_planner/core/database/repositories.dart';
import 'package:life_planner/core/models/models.dart';
import 'package:life_planner/modules/output_learning/learning_plan_page.dart';
import 'package:provider/provider.dart';

void main() {
  late AppBootstrap bootstrap;
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('life_planner_plan_ui');
    bootstrap = await AppBootstrap.create(storagePath: tempDir.path);
  });

  tearDownAll(() async {
    bootstrap.dispose();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  Future<void> pumpPage(WidgetTester tester) async {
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
        ],
        child: MaterialApp(
          theme: AppTheme.refreshLight(AppAccentTheme.sage),
          home: const LearningPlanPage(),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('学习计划页显示空状态与新建入口', (WidgetTester tester) async {
    await pumpPage(tester);
    expect(find.text('学习计划'), findsWidgets);
    expect(find.text('还没有学习计划'), findsOneWidget);
    expect(find.byTooltip('新建计划'), findsOneWidget);
  });

  testWidgets('计划列表展示已创建的计划', (WidgetTester tester) async {
    final LearningPlan plan = LearningPlan.create(
      title: 'UI 计划',
      phases: <LearningPhase>[
        LearningPhase.create(
          title: '阶段A',
          steps: <LearningStep>[LearningStep.create(title: '步骤A')],
        ),
      ],
    );
    await tester.runAsync(() => bootstrap.learningPlans.put(plan));

    await pumpPage(tester);
    expect(find.text('UI 计划'), findsOneWidget);
    expect(find.textContaining('1 个阶段'), findsOneWidget);
  });
}
