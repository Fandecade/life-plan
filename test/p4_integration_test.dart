import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:life_planner/app/bootstrap.dart';
import 'package:life_planner/core/ai/ai_context_builder.dart';
import 'package:life_planner/core/ai/ai_draft_applier.dart';
import 'package:life_planner/core/ai/ai_models.dart';
import 'package:life_planner/core/ai/ai_tool_registry.dart';
import 'package:life_planner/core/models/models.dart';

void main() {
  late AppBootstrap bootstrap;
  late Directory tempDir;
  late AiDraftApplier applier;
  late AiToolRegistry tools;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('life_planner_p4');
    bootstrap = await AppBootstrap.create(storagePath: tempDir.path);
    applier = AiDraftApplier(
      visions: bootstrap.visions,
      capabilities: bootstrap.capabilities,
      actions: bootstrap.actions,
      projects: bootstrap.projects,
      routines: bootstrap.weeklyRoutines,
      schedules: bootstrap.schedules,
      habits: bootstrap.foggHabits,
      habitLogs: bootstrap.habitLogs,
      reviewLogs: bootstrap.reviewLogs,
      learningSessions: bootstrap.learningSessions,
      learningReviews: bootstrap.learningReviews,
      learningPlans: bootstrap.learningPlans,
      blocks: bootstrap.timeBlocks,
      countdowns: bootstrap.countdowns,
      artifacts: bootstrap.artifacts,
      insights: bootstrap.insights,
      deletions: bootstrap.deletions,
    );
    tools = AiToolRegistry(
      context: AiContextBuilder(
        visions: bootstrap.visions,
        capabilities: bootstrap.capabilities,
        actions: bootstrap.actions,
        blocks: bootstrap.timeBlocks,
        projects: bootstrap.projects,
        habits: bootstrap.foggHabits,
        reviewLogs: bootstrap.reviewLogs,
        insights: bootstrap.insights,
        learningPlans: bootstrap.learningPlans,
        artifacts: bootstrap.artifacts,
        learningReviews: bootstrap.learningReviews,
      ),
      actions: bootstrap.actions,
      visions: bootstrap.visions,
      capabilities: bootstrap.capabilities,
      projects: bootstrap.projects,
      habits: bootstrap.foggHabits,
      reviewLogs: bootstrap.reviewLogs,
      timeBlocks: bootstrap.timeBlocks,
      artifacts: bootstrap.artifacts,
      learningPlans: bootstrap.learningPlans,
      learningReviews: bootstrap.learningReviews,
    );
  });

  tearDownAll(() async {
    bootstrap.dispose();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  AiDraft draft(String tool, Map<String, dynamic> args) => AiDraft(
    id: '${tool}_${args['title'] ?? args['taskTitle'] ?? args['habitTitle']}',
    tool: tool,
    args: args,
    summary: tool,
  );

  test('成果可挂项目，删除项目只解除关联', () async {
    final Project project = await bootstrap.projects.create(
      title: 'P4 项目',
      goal: '验证成果聚合',
    );
    final Artifact artifact = await bootstrap.artifacts.create(
      title: 'P4 成果',
      projectId: project.id,
    );

    expect(artifact.projectId, project.id);
    await bootstrap.deletions.deleteProject(project.id);
    expect(bootstrap.projects.byId(project.id), isNull);
    expect(bootstrap.artifacts.byId(artifact.id)!.projectId, isNull);
  });

  test('AI 可更新任务状态与习惯打卡', () async {
    final ActionItem task = await bootstrap.actions.create(
      title: 'P4 状态任务',
    );
    final FoggHabit habit = await bootstrap.foggHabits.create(
      anchorPrompt: '喝完水',
      tinyBehavior: 'P4 写一行',
    );

    final AiApplyResult result = await applier.apply(<AiDraft>[
      draft('update_task_status', <String, dynamic>{
        'taskTitle': 'P4 状态任务',
        'status': 'inProgress',
      }),
      draft('habit_checkin', <String, dynamic>{'habitTitle': 'P4 写一行'}),
    ]);

    expect(result.ok, isTrue, reason: result.errors.join('；'));
    expect(
      bootstrap.actions.byId(task.id)!.status,
      ActionItemStatus.inProgress,
    );
    expect(bootstrap.habitLogs.completedDates(habit.id), isNotEmpty);
  });

  test('AI 删除实体走统一级联', () async {
    final ActionItem task = await bootstrap.actions.create(
      title: 'P4 待删除任务',
    );

    final AiApplyResult result = await applier.apply(<AiDraft>[
      draft('delete_entity', <String, dynamic>{
        'kind': 'task',
        'title': 'P4 待删除任务',
      }),
    ]);

    expect(result.ok, isTrue, reason: result.errors.join('；'));
    expect(bootstrap.actions.byId(task.id), isNull);
  });

  test('快照包含真实时间盒、学习计划、成果与待复习', () async {
    final Capability capability = bootstrap.capabilities.all.firstWhere(
      (Capability item) => item.title == 'React',
    );
    final ActionItem task = await bootstrap.actions.create(
      title: 'P4 快照任务',
      capabilityId: capability.id,
    );
    await bootstrap.timeBlocks.schedule(
      title: 'P4 快照时间块',
      startAt: DateTime.now(),
      durationMinutes: 30,
      actionItemId: task.id,
    );
    await bootstrap.learningPlans.put(
      LearningPlan.create(title: 'P4 快照计划', capabilityId: capability.id),
    );
    await bootstrap.artifacts.create(
      title: 'P4 快照成果',
      capabilityId: capability.id,
    );
    await bootstrap.learningReviews.put(
      LearningReview.create(
        sessionId: 'p4-session',
        actionItemId: task.id,
        dueDate: DateTime.now().subtract(const Duration(days: 2)),
        intervalDays: 7,
      ),
    );

    final Map<String, dynamic> snapshot = AiContextBuilder(
      visions: bootstrap.visions,
      capabilities: bootstrap.capabilities,
      actions: bootstrap.actions,
      blocks: bootstrap.timeBlocks,
      projects: bootstrap.projects,
      habits: bootstrap.foggHabits,
      reviewLogs: bootstrap.reviewLogs,
      insights: bootstrap.insights,
      learningPlans: bootstrap.learningPlans,
      artifacts: bootstrap.artifacts,
      learningReviews: bootstrap.learningReviews,
    ).buildSnapshot();

    expect(snapshot['todayBlocks'], isA<List>());
    expect(snapshot['recentArtifacts'], isA<List>());
    expect(snapshot['learningPlans'], isA<List>());
    expect(snapshot['pendingReviews'], isA<List>());
    expect(
      (snapshot['counts'] as Map<String, dynamic>)['todayBlocks'],
      greaterThan(0),
    );
    expect(
      (snapshot['counts'] as Map<String, dynamic>)['pendingReviews'],
      greaterThan(0),
    );
  });

  test('AI 可查询时间盒与成果', () async {
    final Map<String, dynamic> blocks = await tools.execute(
      'list_time_blocks',
      <String, dynamic>{},
    );
    expect(blocks['items'], isA<List>());

    final Map<String, dynamic> artifacts = await tools.execute(
      'list_artifacts',
      <String, dynamic>{'limit': 5},
    );
    expect(artifacts['items'], isA<List>());
  });
}