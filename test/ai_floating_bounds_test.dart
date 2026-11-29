import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:life_planner/app/app.dart';
import 'package:life_planner/app/bootstrap.dart';
import 'package:life_planner/app/shell/mobile_bottom_nav.dart';

void main() {
  late AppBootstrap bootstrap;
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('life_planner_float');
    bootstrap = await AppBootstrap.create(storagePath: tempDir.path);
  });

  tearDownAll(() async {
    bootstrap.dispose();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  testWidgets('手机端浮球拖到底部后停在底栏上沿之上', (WidgetTester tester) async {
    const Size screen = Size(400, 800);
    tester.view.physicalSize = screen;
    tester.view.devicePixelRatio = 1.0;
    tester.view.padding = FakeViewPadding.zero;
    tester.view.viewPadding = FakeViewPadding.zero;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(LifePlannerApp(bootstrap: bootstrap));
    await tester.pumpAndSettle();

    final Finder ball = find.byKey(const ValueKey<String>('ai-floating-button'));
    expect(ball, findsOneWidget);

    await tester.dragFrom(tester.getCenter(ball), const Offset(0, 500));
    await tester.pumpAndSettle();

    final Rect rect = tester.getRect(ball);
    final double navTop = screen.height - MobileBottomNav.reservedHeight;
    expect(
      rect.bottom,
      lessThanOrEqualTo(navTop),
      reason: '浮球不能被底部导航盖住（底栏上沿 $navTop，浮球底部 ${rect.bottom}）',
    );
    expect(rect.top, greaterThan(screen.height - 200), reason: '浮球应已拖到下方并吸附');
  });
}