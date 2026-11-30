import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:life_planner/app/bootstrap.dart';
import 'package:life_planner/core/models/models.dart';
import 'package:life_planner/core/services/dashboard_service.dart';

void main() {
  late AppBootstrap bootstrap;
  late Directory tempDir;
  late Vision vision;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('life_planner_mastery');
    bootstrap = await AppBootstrap.create(storagePath: tempDir.path);
    vision = await bootstrap.visions.create(title: '掌握度测试愿景');
  });

  tearDownAll(() async {
    bootstrap.dispose();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  Future<Capability> newSubject(String title, {int target = 4}) =>
      bootstrap.capabilities.create(
        visionId: vision.id,
        title: title,
        kind: CapabilityKind.subject,
        targetMastery: target,
      );

  test('完成行动后推导掌握度至少为 2', () async {
    final Capability subject = await newSubject('完成行动科目');
    expect(bootstrap.mastery.derivedMastery(subject), 0);

    final ActionItem action = await bootstrap.actions.create(
      title: '完成这条行动',
      capabilityId: subject.id,
    );
    await bootstrap.actions.save(
      action.copyWith(
        status: ActionItemStatus.completed,
        completedAt: DateTime.now(),
      ),
    );

    final Capability latest = bootstrap.capabilities.byId(subject.id)!;
    expect(bootstrap.mastery.derivedMastery(latest), greaterThanOrEqualTo(2));
    expect(bootstrap.mastery.effectiveMastery(latest), greaterThanOrEqualTo(2));
  });

  test('成果证据或阶段成果把推导提升到 3', () async {
    final Capability withArtifact = await newSubject('成果证据科目');
    await bootstrap.artifacts.create(
      title: '可复用的实现',
      capabilityId: withArtifact.id,
    );
    expect(
      bootstrap.mastery.derivedMastery(
        bootstrap.capabilities.byId(withArtifact.id)!,
      ),
      greaterThanOrEqualTo(3),
    );

    final Capability withMilestone = await newSubject('阶段成果科目');
    await bootstrap.capabilities.save(
      withMilestone.copyWith(
        milestonesJson: encodeMilestones(<CapabilityMilestone>[
          CapabilityMilestone(
            id: 'm-${withMilestone.id}',
            title: '能独立完成最小系统',
            achieved: true,
          ),
        ]),
      ),
    );
    expect(
      bootstrap.mastery.derivedMastery(
        bootstrap.capabilities.byId(withMilestone.id)!,
      ),
      greaterThanOrEqualTo(3),
    );
  });

  test('复习顺畅达到核心节点后推导为 4', () async {
    final Capability subject = await newSubject('复习掌握科目');
    final ActionItem action = await bootstrap.actions.create(
      title: '复习这条行动',
      capabilityId: subject.id,
    );
    await bootstrap.learningReviews.put(
      LearningReview.create(
        sessionId: 'session-${subject.id}',
        actionItemId: action.id,
        dueDate: DateTime.now(),
        intervalDays: 7,
      ).copyWith(
        isDone: true,
        outcome: ReviewOutcome.smooth,
        doneAt: DateTime.now(),
      ),
    );

    expect(
      bootstrap.mastery.derivedMastery(
        bootstrap.capabilities.byId(subject.id)!,
      ),
      4,
    );
  });

  test('手动值可以下调并覆盖推导值', () async {
    final Capability subject = await newSubject('手动下调科目');
    await bootstrap.artifacts.create(
      title: '推导为 3 的证据',
      capabilityId: subject.id,
    );
    final Capability latest = bootstrap.capabilities.byId(subject.id)!;
    expect(bootstrap.mastery.derivedMastery(latest), greaterThanOrEqualTo(3));

    await bootstrap.capabilities.save(
      latest.copyWith(mastery: 1, masterySource: 'manual'),
    );
    final adjusted = bootstrap.capabilities.byId(subject.id)!;
    expect(bootstrap.mastery.effectiveMastery(adjusted), 1);
  });

  test('能力进度按子节点掌握度等权聚合', () async {
    final Capability domain = await bootstrap.capabilities.create(
      visionId: vision.id,
      title: '进度测试领域',
      kind: CapabilityKind.domain,
      targetMastery: 4,
    );
    final Capability low = await bootstrap.capabilities.create(
      visionId: vision.id,
      parentId: domain.id,
      title: '低掌握科目',
      targetMastery: 4,
    );
    final Capability high = await bootstrap.capabilities.create(
      visionId: vision.id,
      parentId: domain.id,
      title: '高掌握科目',
      targetMastery: 4,
    );
    await bootstrap.capabilities.save(
      bootstrap.capabilities.byId(low.id)!.copyWith(mastery: 2),
    );
    await bootstrap.capabilities.save(
      bootstrap.capabilities.byId(high.id)!.copyWith(mastery: 4),
    );

    expect(
      bootstrap.mastery.progressOf(
        bootstrap.capabilities.byId(domain.id)!,
      ),
      closeTo(0.75, 0.001),
    );
  });

  test('级联删除会移除整棵子树及其行动', () async {
    final Capability root = await bootstrap.capabilities.create(
      visionId: vision.id,
      title: '级联删除领域',
      kind: CapabilityKind.domain,
    );
    final Capability child = await bootstrap.capabilities.create(
      visionId: vision.id,
      parentId: root.id,
      title: '级联删除科目',
    );
    final Capability leaf = await bootstrap.capabilities.create(
      visionId: vision.id,
      parentId: child.id,
      title: '级联删除主题',
      kind: CapabilityKind.topic,
    );
    final ActionItem action = await bootstrap.actions.create(
      title: '会被级联删除的行动',
      capabilityId: leaf.id,
    );

    await bootstrap.deletions.deleteCapabilityCascade(root.id);

    expect(bootstrap.capabilities.byId(root.id), isNull);
    expect(bootstrap.capabilities.byId(child.id), isNull);
    expect(bootstrap.capabilities.byId(leaf.id), isNull);
    expect(bootstrap.actions.byId(action.id), isNull);
  });

  test('投入分布按时间块分钟聚合', () async {
    final Capability subject = await newSubject('投入分布科目');
    final ActionItem action = await bootstrap.actions.create(
      title: '投入分布行动',
      capabilityId: subject.id,
    );
    await bootstrap.timeBlocks.schedule(
      title: '投入分布时间块',
      startAt: DateTime.now(),
      durationMinutes: 45,
      actionItemId: action.id,
    );

    final List<CapabilityShare> shares = bootstrap.dashboard
        .capabilityShares(days: 30);
    final CapabilityShare share = shares.firstWhere(
      (CapabilityShare item) => item.name == subject.title,
    );
    expect(share.count, greaterThanOrEqualTo(45));
  });
}