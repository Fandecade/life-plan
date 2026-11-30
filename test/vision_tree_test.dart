import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_planner/app/app.dart';
import 'package:life_planner/app/bootstrap.dart';
import 'package:life_planner/app/shell/detail_drawer.dart';
import 'package:life_planner/core/models/models.dart';
import 'package:life_planner/modules/vision_map/vision_tree_view.dart';

void main() {
  late AppBootstrap bootstrap;
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('life_planner_tree');
    bootstrap = await AppBootstrap.create(storagePath: tempDir.path);
  });

  tearDownAll(() async {
    bootstrap.dispose();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  Future<void> openTree(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(LifePlannerApp(bootstrap: bootstrap));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('人生规划').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('树'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('树视图按层级展示领域、科目与主题', (WidgetTester tester) async {
    await openTree(tester);

    expect(find.text('软件工程'), findsWidgets);
    expect(find.text('硬件工程'), findsWidgets);

    expect(find.text('前端'), findsWidgets);
    expect(find.text('后端'), findsWidgets);
    expect(find.text('React'), findsWidgets);
    expect(find.textContaining('个节点'), findsOneWidget);
  });

  testWidgets('搜索会保留匹配节点与祖先路径', (WidgetTester tester) async {
    await openTree(tester);

    await tester.enterText(find.byType(TextField).first, 'PCB');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('PCB'), findsWidgets);
    expect(find.text('硬件工程'), findsWidgets, reason: '祖先路径应保留');
    expect(find.text('前端'), findsNothing, reason: '不相关分支应隐藏');
    expect(find.textContaining('匹配'), findsOneWidget);
  });

  testWidgets('展开全部后可以看到主题下的行动并可打开详情', (
    WidgetTester tester,
  ) async {
    await openTree(tester);

    final ActionItem reactAction = bootstrap.actions.all.firstWhere(
      (ActionItem item) => item.title.contains('React Hooks'),
    );

    await tester.tap(find.text('展开全部'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final Finder treeAction = find.descendant(
      of: find.byType(VisionTreeView),
      matching: find.text(reactAction.title),
    );
    expect(treeAction, findsOneWidget);

    await tester.tap(treeAction.first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.byType(ActionItemDetailDrawer), findsOneWidget);
  });

  testWidgets('详情抽屉用可搜索的树选择器更换归属', (WidgetTester tester) async {
    await openTree(tester);

    final ActionItem reactAction = bootstrap.actions.all.firstWhere(
      (ActionItem item) => item.title.contains('React Hooks'),
    );
    final Capability pcb = bootstrap.capabilities.all.firstWhere(
      (Capability item) => item.title == 'PCB',
    );

    await tester.tap(find.text('展开全部'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(
      find
          .descendant(
            of: find.byType(VisionTreeView),
            matching: find.text(reactAction.title),
          )
          .first,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.textContaining('软件工程 / 前端 / React').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('选择归属科目'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'PCB');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.text('PCB').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(
      bootstrap.actions.byId(reactAction.id)!.capabilityId,
      pcb.id,
      reason: '树选择器应把行动改挂到 PCB',
    );
  });
}