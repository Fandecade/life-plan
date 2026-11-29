import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:life_planner/app/bootstrap.dart';
import 'package:life_planner/core/models/models.dart';

void main() {
  late AppBootstrap bootstrap;
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('life_planner_cascade');
    bootstrap = await AppBootstrap.create(storagePath: tempDir.path);
  });

  tearDownAll(() async {
    bootstrap.dispose();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('删除任务：本地不留记录，排期/学习计划/成果/倒计时/复盘行动项一并清除', () async {
    final Vision vision = await bootstrap.visions.create(title: '级联愿景');
    final Capability capability = await bootstrap.capabilities.create(
      visionId: vision.id,
      title: '级联能力',
    );
    final ActionItem task = await bootstrap.actions.create(
      title: '级联任务',
      capabilityId: capability.id,
    );
    final ActionItem child = await bootstrap.actions.create(
      title: '级联子任务',
      capabilityId: capability.id,
      parentId: task.id,
    );
    await bootstrap.timeBlocks.schedule(
      title: '级联任务',
      startAt: DateTime.now(),
      durationMinutes: 30,
      actionItemId: task.id,
    );
    final LearningPlan plan = LearningPlan.create(
      title: '级联计划',
      taskId: task.id,
    );
    await bootstrap.learningPlans.put(plan);
    await bootstrap.learningSessions.put(
      LearningSession.create(actionItemId: task.id),
    );
    await bootstrap.artifacts.create(title: '级联成果', actionItemId: task.id);
    await bootstrap.countdowns.create(
      title: '级联倒计时',
      targetAt: DateTime.now().add(const Duration(days: 3)),
      sourceTaskId: task.id,
    );
    final FoggHabit habit = await bootstrap.foggHabits.create(
      anchorPrompt: '刷完牙后',
      tinyBehavior: '读一页',
      linkedActionItemId: task.id,
    );
    await bootstrap.reviewLogs.put(
      ReviewLog(
        id: 'review-cascade',
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        periodType: ReviewPeriodType.daily,
        periodKey: '2026-11-29',
        actionItemsJson: jsonEncode(<Map<String, dynamic>>[
          <String, dynamic>{'text': '级联行动', 'taskId': task.id},
          <String, dynamic>{'text': '保留行动', 'taskId': 'other-task'},
        ]),
      ),
    );

    await bootstrap.deletions.deleteTask(task.id);

    expect(bootstrap.actions.rawById(task.id), isNull);
    expect(bootstrap.actions.rawById(child.id), isNull);
    expect(
      bootstrap.timeBlocks.all.any((TimeBlock b) => b.actionItemId == task.id),
      isFalse,
    );
    expect(bootstrap.learningPlans.rawById(plan.id), isNull);
    expect(
      bootstrap.learningSessions.all.any(
        (LearningSession s) => s.actionItemId == task.id,
      ),
      isFalse,
    );
    expect(
      bootstrap.artifacts.all.any((Artifact a) => a.actionItemId == task.id),
      isFalse,
    );
    expect(
      bootstrap.countdowns.all.any((Countdown c) => c.sourceTaskId == task.id),
      isFalse,
    );
    expect(bootstrap.foggHabits.byId(habit.id)?.linkedActionItemId, isNull);
    final ReviewLog saved = bootstrap.reviewLogs.byId('review-cascade')!;
    expect(
      saved.actionItems.any((Map<String, dynamic> i) => i['taskId'] == task.id),
      isFalse,
    );
    expect(saved.actionItems.length, 1);
    expect(bootstrap.capabilities.byId(capability.id), isNotNull);
  });

  test('删除愿景：能力、任务、成果与项目关联一并清除', () async {
    final Vision vision = await bootstrap.visions.create(title: '待删愿景');
    final Capability capability = await bootstrap.capabilities.create(
      visionId: vision.id,
      title: '待删能力',
    );
    final ActionItem task = await bootstrap.actions.create(
      title: '待删任务',
      capabilityId: capability.id,
    );
    final Project project = await bootstrap.projects.create(
      title: '关联项目',
      capabilityIds: <String>[capability.id],
    );
    await bootstrap.artifacts.create(title: '能力成果', capabilityId: capability.id);

    await bootstrap.deletions.deleteVision(vision.id);

    expect(bootstrap.visions.rawById(vision.id), isNull);
    expect(bootstrap.capabilities.rawById(capability.id), isNull);
    expect(bootstrap.actions.rawById(task.id), isNull);
    expect(
      bootstrap.artifacts.all.any(
        (Artifact a) => a.capabilityId == capability.id,
      ),
      isFalse,
    );
    expect(bootstrap.projects.byId(project.id)?.capabilityIds, isEmpty);
  });

  test('删除习惯/计划/项目：打卡与下游锚点、会话复习、任务绑定同步处理', () async {
    final FoggHabit habit = await bootstrap.foggHabits.create(
      anchorPrompt: '起床后',
      tinyBehavior: '喝水',
    );
    await bootstrap.habitLogs.logDay(habit.id, '2026-11-28');
    final FoggHabit downstream = await bootstrap.foggHabits.create(
      anchorPrompt: '喝水后',
      tinyBehavior: '拉伸',
      anchorHabitId: habit.id,
    );

    await bootstrap.deletions.deleteHabit(habit.id);

    expect(bootstrap.foggHabits.rawById(habit.id), isNull);
    expect(bootstrap.habitLogs.forHabit(habit.id), isEmpty);
    expect(bootstrap.foggHabits.byId(downstream.id)?.anchorHabitId, isNull);

    final LearningPlan plan = LearningPlan.create(title: '待删计划');
    await bootstrap.learningPlans.put(plan);
    final LearningSession session = LearningSession.create(
      actionItemId: 'standalone-plan-session',
    ).copyWith(planId: plan.id);
    await bootstrap.learningSessions.put(session);
    await bootstrap.learningReviews.scheduleIntervals(
      sessionId: session.id,
      actionItemId: session.actionItemId,
      intervals: <int>[1, 3],
    );

    await bootstrap.deletions.deletePlan(plan.id);

    expect(bootstrap.learningPlans.rawById(plan.id), isNull);
    expect(bootstrap.learningSessions.rawById(session.id), isNull);
    expect(bootstrap.learningReviews.forSession(session.id), isEmpty);

    final Project project = await bootstrap.projects.create(title: '待删项目');
    final ActionItem task = await bootstrap.actions.create(
      title: '项目任务',
      projectId: project.id,
    );

    await bootstrap.deletions.deleteProject(project.id);

    expect(bootstrap.projects.rawById(project.id), isNull);
    expect(bootstrap.actions.byId(task.id)?.projectId, isNull);
  });
}