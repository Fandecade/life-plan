import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:life_planner/app/bootstrap.dart';
import 'package:life_planner/core/ai/ai_draft_applier.dart';
import 'package:life_planner/core/ai/ai_models.dart';
import 'package:life_planner/core/database/schema_upgrade.dart';
import 'package:life_planner/core/models/models.dart';
import 'package:life_planner/core/sync/sync_api.dart';

void main() {
  late AppBootstrap bootstrap;
  late Directory tempDir;
  late AiDraftApplier applier;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('life_planner_p3');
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
      learningReviews: bootstrap.learningReviews,
      deletions: bootstrap.deletions,
      learningSessions: bootstrap.learningSessions,
      learningPlans: bootstrap.learningPlans,
      blocks: bootstrap.timeBlocks,
      countdowns: bootstrap.countdowns,
      artifacts: bootstrap.artifacts,
      insights: bootstrap.insights,
    );
  });

  tearDownAll(() async {
    bootstrap.dispose();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  AiDraft draft(String tool, Map<String, dynamic> args) => AiDraft(
    id: '${tool}_${args['title']}',
    tool: tool,
    args: args,
    summary: '$tool ${args['title']}',
  );

  test('AI 按父路径创建主题，并按完整路径挂行动', () async {
    final Capability frontend = bootstrap.capabilities.all.firstWhere(
      (Capability item) => item.title == '前端',
    );

    final AiApplyResult result = await applier.apply(<AiDraft>[
      draft('create_capability', <String, dynamic>{
        'title': 'React 进阶',
        'parentPath': '软件工程/前端',
        'kind': 'topic',
        'targetLevel': '能独立设计复杂状态管理',
      }),
      draft('create_task', <String, dynamic>{
        'title': '写一个 React 进阶 demo',
        'capabilityTitle': '软件工程/前端/React 进阶',
        'estimatedMinutes': 60,
      }),
    ]);

    expect(result.ok, isTrue, reason: result.errors.join('；'));

    final Capability created = bootstrap.capabilities.all.firstWhere(
      (Capability item) => item.title == 'React 进阶',
    );
    expect(created.parentId, frontend.id);
    expect(created.kind, CapabilityKind.topic);
    expect(bootstrap.capabilities.pathLabel(created.id), '软件工程 / 前端 / React 进阶');

    final ActionItem task = bootstrap.actions.all.firstWhere(
      (ActionItem item) => item.title == '写一个 React 进阶 demo',
    );
    expect(task.capabilityId, created.id);
  });

  test('AI 仍兼容唯一标题定位能力', () async {
    final Capability react = bootstrap.capabilities.all.firstWhere(
      (Capability item) => item.title == 'React',
    );

    final AiApplyResult result = await applier.apply(<AiDraft>[
      draft('create_task', <String, dynamic>{
        'title': '标题定位的 React 行动',
        'capabilityTitle': 'React',
      }),
    ]);

    expect(result.ok, isTrue, reason: result.errors.join('；'));
    final ActionItem task = bootstrap.actions.all.firstWhere(
      (ActionItem item) => item.title == '标题定位的 React 行动',
    );
    expect(task.capabilityId, react.id);
  });

  test('学习计划可以直接挂到主题并持久化', () {
    final Capability react = bootstrap.capabilities.all.firstWhere(
      (Capability item) => item.title == 'React',
    );
    final LearningPlan plan = LearningPlan.create(
      title: 'React 主题学习计划',
      capabilityId: react.id,
    );
    final LearningPlan restored = LearningPlan.fromJson(plan.toJson());
    expect(restored.capabilityId, react.id);
  });

  test('同步协议版本与本地数据结构版本保持一致', () {
    expect(SyncApi.schemaVersion, SchemaUpgrade.currentVersion);
  });
}