import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:life_planner/app/bootstrap.dart';
import 'package:life_planner/core/models/models.dart';
import 'package:life_planner/core/services/review_service.dart';

void main() {
  late AppBootstrap bootstrap;
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('life_planner_review4');
    bootstrap = await AppBootstrap.create(storagePath: tempDir.path);
  });

  tearDownAll(() async {
    bootstrap.dispose();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  test('ReviewLog 保存四层模板与行动项', () async {
    final ReviewLog log = ReviewLog.create(
      periodType: ReviewPeriodType.daily,
      periodKey: '2026-11-29',
    ).copyWith(
      templateJson: jsonEncode(<String, String>{
        'planned': '写完复盘模板',
        'cause': '模板太大',
      }),
      actionItemsJson: jsonEncode(<Map<String, dynamic>>[
        <String, dynamic>{
          'text': '明早先写 3 行',
          'dueDate': '',
          'taskId': 'task-1',
          'status': 'pending',
        },
      ]),
    );
    await bootstrap.reviewLogs.save(log);

    final ReviewLog reloaded = bootstrap.reviewLogs.byId(log.id)!;
    expect(reloaded.templateValue('planned'), '写完复盘模板');
    expect(reloaded.templateValue('cause'), '模板太大');
    expect(reloaded.actionItems, hasLength(1));
    expect(reloaded.actionItems.first['taskId'], 'task-1');
  });

  test('规律卡可保存、按周期查询并记录验证 / 推翻', () async {
    final Insight insight = await bootstrap.insights.addInsight(
      situation: '任务估时超过 2 小时',
      approach: '先拆成 30 分钟以内的子任务',
      boundary: '探索型任务除外',
      periodKey: '2026-W48',
      source: InsightSource.weekly,
    );

    expect(insight.sentence, contains('当任务估时超过 2 小时时'));
    expect(bootstrap.insights.forPeriod('2026-W48'), hasLength(1));

    await bootstrap.insights.markVerified(insight.id);
    expect(bootstrap.insights.byId(insight.id)?.verifiedCount, 1);

    await bootstrap.insights.markVerified(insight.id, refuted: true);
    expect(bootstrap.insights.byId(insight.id)?.refutedCount, 1);
    expect(
      bootstrap.insights.byId(insight.id)?.verifiedCount,
      1,
      reason: '推翻不等于验证通过',
    );
  });

  test('月复盘时间账按类别汇总投入', () async {
    final TimeBlock block = await bootstrap.timeBlocks.schedule(
      title: '日常块',
      startAt: DateTime(2026, 11, 10, 9),
      durationMinutes: 60,
    );
    await bootstrap.timeBlocks.setCompleted(block.id, true);
    await bootstrap.learningSessions.put(
      LearningSession.create(
        actionItemId: 'task-timing',
        title: '学习输出',
      ).copyWith(
        isFinished: true,
        completedAt: DateTime(2026, 11, 11),
        elapsedSeconds: 1800,
      ),
    );

    final ReviewWindow window = ReviewWindow.of(
      ReviewPeriodType.monthly,
      DateTime(2026, 11, 15),
    );
    final List<TimeAuditItem> items = bootstrap.reviewService.timeAudit(
      window,
    );
    expect(items, isNotEmpty);

    final TimeAuditItem daily = items.firstWhere(
      (TimeAuditItem item) => item.label == '日常',
    );
    expect(daily.minutes, 60);

    final TimeAuditItem study = items.firstWhere(
      (TimeAuditItem item) => item.label == '学习输出',
    );
    expect(study.minutes, 30);
    expect(study.ratio, greaterThan(0));
  });
}