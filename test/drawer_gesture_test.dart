import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_planner/app/app.dart';
import 'package:life_planner/app/bootstrap.dart';

void main() {
  late AppBootstrap bootstrap;
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('life_planner_drawer');
    bootstrap = await AppBootstrap.create(storagePath: tempDir.path);
  });

  tearDownAll(() async {
    bootstrap.dispose();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  testWidgets('手机端人生规划页禁用抽屉滑出手势，其他模块保持可用', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(LifePlannerApp(bootstrap: bootstrap));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    Scaffold shellScaffold() =>
        tester.widget<Scaffold>(find.byType(Scaffold).first);

    expect(
      shellScaffold().drawerEnableOpenDragGesture,
      isTrue,
      reason: '主页应保留抽屉滑出手势',
    );

    Future<void> selectModule(String title) async {
      tester.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text(title).last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    await selectModule('人生规划');
    expect(
      shellScaffold().drawerEnableOpenDragGesture,
      isFalse,
      reason: '人生规划页拖动画布时不应拉出左侧栏',
    );
    expect(shellScaffold().drawerEdgeDragWidth, isNull);

    await selectModule('时间盒');
    expect(
      shellScaffold().drawerEnableOpenDragGesture,
      isTrue,
      reason: '离开人生规划后手势应恢复',
    );
  });
}
