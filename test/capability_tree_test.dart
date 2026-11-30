import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:life_planner/app/bootstrap.dart';
import 'package:life_planner/core/models/models.dart';

void main() {
  late AppBootstrap bootstrap;
  late Directory tempDir;

  setUpAll(() async {
    tempDir = await Directory.systemTemp.createTemp('life_planner_capability');
    bootstrap = await AppBootstrap.create(storagePath: tempDir.path);
  });

  tearDownAll(() async {
    bootstrap.dispose();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  Future<Vision> newVision(String title) =>
      bootstrap.visions.create(title: title);

  test('能力树分层创建：深度、排序与路径正确', () async {
    final Vision vision = await newVision('树测试愿景');
    final Capability domain = await bootstrap.capabilities.create(
      visionId: vision.id,
      title: '软件工程',
      kind: CapabilityKind.domain,
    );
    final Capability subject = await bootstrap.capabilities.create(
      visionId: vision.id,
      parentId: domain.id,
      title: '前端',
      kind: CapabilityKind.subject,
    );
    final Capability topic = await bootstrap.capabilities.create(
      visionId: vision.id,
      parentId: subject.id,
      title: 'React',
      kind: CapabilityKind.topic,
    );

    expect(domain.depth, 0);
    expect(domain.parentId, isNull);
    expect(domain.kind, CapabilityKind.domain);
    expect(subject.depth, 1);
    expect(subject.parentId, domain.id);
    expect(topic.depth, 2);
    expect(topic.parentId, subject.id);

    expect(bootstrap.capabilities.rootsOf(vision.id).map((c) => c.id), [
      domain.id,
    ]);
    expect(bootstrap.capabilities.childrenOf(domain.id).map((c) => c.id), [
      subject.id,
    ]);
    expect(bootstrap.capabilities.pathLabel(topic.id), '软件工程 / 前端 / React');
    expect(
      bootstrap.capabilities.subtreeOf(domain.id).map((c) => c.id).toSet(),
      <String>{domain.id, subject.id, topic.id},
    );

    await bootstrap.capabilities.save(subject.copyWith(mastery: 2));
    expect(bootstrap.capabilities.byId(subject.id)!.mastery, 2);
    expect(bootstrap.capabilities.byId(subject.id)!.masterySource, 'manual');
  });

  test('同级排序按 sortOrder 递增', () async {
    final Vision vision = await newVision('排序愿景');
    final Capability a = await bootstrap.capabilities.create(
      visionId: vision.id,
      title: '领域 A',
      kind: CapabilityKind.domain,
    );
    final Capability b = await bootstrap.capabilities.create(
      visionId: vision.id,
      title: '领域 B',
      kind: CapabilityKind.domain,
    );

    expect(b.sortOrder, greaterThan(a.sortOrder));
    expect(bootstrap.capabilities.rootsOf(vision.id).last.id, b.id);
  });

  test('移动节点会重算整棵子树深度，且拒绝形成环', () async {
    final Vision vision = await newVision('移动愿景');
    final Capability a = await bootstrap.capabilities.create(
      visionId: vision.id,
      title: 'A',
      kind: CapabilityKind.domain,
    );
    final Capability b = await bootstrap.capabilities.create(
      visionId: vision.id,
      parentId: a.id,
      title: 'B',
    );
    final Capability c = await bootstrap.capabilities.create(
      visionId: vision.id,
      parentId: b.id,
      title: 'C',
    );

    expect(bootstrap.capabilities.canMove(a.id, c.id), isFalse);
    expect(bootstrap.capabilities.canMove(a.id, a.id), isFalse);

    await bootstrap.capabilities.move(a.id, c.id);
    expect(bootstrap.capabilities.byId(a.id)!.parentId, isNull, reason: '非法移动应被忽略');

    await bootstrap.capabilities.move(c.id, a.id);
    final Capability moved = bootstrap.capabilities.byId(c.id)!;
    expect(moved.parentId, a.id);
    expect(moved.depth, 1);
  });

  test('跨愿景移动被拒绝', () async {
    final Vision one = await newVision('愿景一');
    final Vision two = await newVision('愿景二');
    final Capability a = await bootstrap.capabilities.create(
      visionId: one.id,
      title: '一号领域',
      kind: CapabilityKind.domain,
    );
    final Capability b = await bootstrap.capabilities.create(
      visionId: two.id,
      title: '二号领域',
      kind: CapabilityKind.domain,
    );

    expect(bootstrap.capabilities.canMove(a.id, b.id), isFalse);
    await bootstrap.capabilities.move(a.id, b.id);
    expect(bootstrap.capabilities.byId(a.id)!.parentId, isNull);
  });

  test('删除科目时子科目提升到上一级，行动一并清理', () async {
    final Vision vision = await newVision('删除愿景');
    final Capability parent = await bootstrap.capabilities.create(
      visionId: vision.id,
      title: '父领域',
      kind: CapabilityKind.domain,
    );
    final Capability middle = await bootstrap.capabilities.create(
      visionId: vision.id,
      parentId: parent.id,
      title: '中间科目',
    );
    final Capability leaf = await bootstrap.capabilities.create(
      visionId: vision.id,
      parentId: middle.id,
      title: '叶子主题',
      kind: CapabilityKind.topic,
    );
    final ActionItem action = await bootstrap.actions.create(
      title: '挂在中间科目上的行动',
      capabilityId: middle.id,
    );

    await bootstrap.deletions.deleteCapability(middle.id);

    expect(bootstrap.capabilities.byId(middle.id), isNull);
    final Capability promoted = bootstrap.capabilities.byId(leaf.id)!;
    expect(promoted.parentId, parent.id);
    expect(promoted.depth, 1);
    expect(bootstrap.actions.byId(action.id), isNull);
  });

  test('任务池只包含行动，不包含能力节点', () async {
    final Vision vision = await newVision('任务池愿景');
    final Capability subject = await bootstrap.capabilities.create(
      visionId: vision.id,
      title: '只作为科目的节点',
      kind: CapabilityKind.subject,
    );
    final ActionItem action = await bootstrap.actions.create(
      title: '一条真实行动',
      capabilityId: subject.id,
    );

    final List<ActionItem> inbox = bootstrap.actions.inboxItems;
    expect(inbox.any((item) => item.id == action.id), isTrue);
    expect(subject.title, isNotEmpty);
    expect(
      inbox.any((item) => item.id == subject.id),
      isFalse,
      reason: '能力节点不是 ActionItem，不应出现在任务池',
    );
  });

  test('种子数据是能力树而不是任务堆', () async {
    final Vision seedVision = bootstrap.visions.all.firstWhere(
      (vision) => vision.title.contains('软硬全栈'),
      orElse: () => bootstrap.visions.all.first,
    );
    final List<Capability> seedCapabilities =
        bootstrap.capabilities.forVision(seedVision.id);
    expect(seedCapabilities.any((item) => item.isRoot), isTrue);
    expect(
      seedCapabilities.any(
        (item) => item.parentId != null && item.depth == 1,
      ),
      isTrue,
    );
    expect(
      seedCapabilities.any((item) => item.tags.contains('横向基础')),
      isTrue,
    );
  });
}