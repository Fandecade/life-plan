import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_planner/app/app.dart';
import 'package:life_planner/app/bootstrap.dart';

void main() {
  late AppBootstrap bootstrap;
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('life_planner_about');
    bootstrap = await AppBootstrap.create(storagePath: tempDir.path);
  });

  tearDownAll(() async {
    bootstrap.dispose();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  testWidgets('设置页：账号管理置顶且含本地数据，关于页给出使用说明', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(LifePlannerApp(bootstrap: bootstrap));
    await tester.pumpAndSettle();

    await tester.tap(find.text('设置').first);
    await tester.pumpAndSettle();

    expect(
      tester.getTopLeft(find.text('账号管理')).dy,
      lessThan(tester.getTopLeft(find.text('外观')).dy),
      reason: '账号管理应是设置页第一项',
    );
    expect(find.text('本地数据'), findsNothing, reason: '本地数据已并入账号管理');
    expect(find.text('关于'), findsOneWidget);

    await tester.tap(find.text('账号管理'));
    await tester.pumpAndSettle();
    expect(find.text('本地数据'), findsWidgets);
    expect(find.text('数据统计'), findsOneWidget);

    await tester.tap(find.byTooltip('返回'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('关于'));
    await tester.pumpAndSettle();
    expect(find.text('模块速览'), findsOneWidget);
    expect(find.text('三条原则'), findsOneWidget);
    expect(find.text('上手顺序'), findsOneWidget);
    expect(find.text('数据与隐私'), findsOneWidget);

    await tester.tap(find.text('主页'));
    await tester.pumpAndSettle();
    expect(find.text('能做什么'), findsOneWidget);
    expect(find.text('怎么用'), findsOneWidget);
    expect(find.text('和其他模块的联动'), findsOneWidget);
  });
}
