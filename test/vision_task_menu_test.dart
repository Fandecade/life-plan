import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_planner/app/app.dart';
import 'package:life_planner/app/bootstrap.dart';
import 'package:life_planner/modules/vision_map/vision_nodes.dart';

void main() {
  late AppBootstrap bootstrap;
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('life_planner_task_menu');
    bootstrap = await AppBootstrap.create(storagePath: tempDir.path);
  });

  tearDownAll(() async {
    bootstrap.dispose();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  testWidgets('任务卡三点菜单不再提供添加子任务', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(LifePlannerApp(bootstrap: bootstrap));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('人生规划').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final Finder card = find.byType(TaskNodeCard).first;
    expect(card, findsOneWidget);
    final Finder menu = find.descendant(
      of: card,
      matching: find.byTooltip('更多操作'),
    );
    expect(menu, findsOneWidget);

    await tester.tap(menu);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('添加子任务'), findsNothing, reason: '行动不再嵌套成任务树');
    await tester.tapAt(const Offset(10, 10));
    await tester.pump();
  });

  testWidgets('科目三点菜单提供添加子科目与添加行动', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(LifePlannerApp(bootstrap: bootstrap));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('人生规划').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final Finder card = find.byType(CapabilityNodeCard).first;
    expect(card, findsOneWidget);
    final Finder menu = find.descendant(
      of: card,
      matching: find.byTooltip('更多操作'),
    );
    expect(menu, findsOneWidget);

    await tester.tap(menu);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('添加子科目'), findsOneWidget);
    expect(find.text('添加行动'), findsOneWidget);
  });
}
