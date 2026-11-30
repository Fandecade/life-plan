import 'dart:convert';

import '../models/models.dart';
import 'local_db.dart';
import 'repositories.dart';

/// 首次启动的示例数据，只为让空数据库也能看到完整的「能力树 → 行动」结构；
/// 用户可在设置页一键清空或重新载入。
class SeedData {
  const SeedData._();

  static const String _flag = 'app.seeded';

  static Future<void> seedIfNeeded({
    required LocalDatabase db,
    required VisionRepository visions,
    required CapabilityRepository capabilities,
    required ActionItemRepository actions,
    required TimeBlockRepository timeBlocks,
  }) async {
    if (db.settings.get(_flag) == true) return;
    await db.settings.put(_flag, true);

    // 用户已有数据时不覆盖。
    if (db.visions.isNotEmpty || db.actionItems.isNotEmpty) return;

    final Vision vision = await visions.create(
      title: '成为软硬全栈工程师',
      description: '软件、硬件与底层地基三条线共同支撑，能独立交付软硬一体的产品。',
      timeHorizon: '5年',
      colorHex: '#4A5F7A',
    );

    final Capability software = await capabilities.create(
      visionId: vision.id,
      title: '软件工程',
      kind: CapabilityKind.domain,
      targetLevel: '能独立设计与交付完整软件系统',
      targetMastery: 4,
    );
    final Capability frontend = await capabilities.create(
      visionId: vision.id,
      parentId: software.id,
      title: '前端',
      kind: CapabilityKind.subject,
      targetLevel: '能交付可维护的 Web 应用',
      targetMastery: 3,
    );
    final Capability react = await capabilities.create(
      visionId: vision.id,
      parentId: frontend.id,
      title: 'React',
      kind: CapabilityKind.topic,
      targetLevel: '能独立完成组件设计与状态管理',
    );
    await capabilities.create(
      visionId: vision.id,
      parentId: frontend.id,
      title: 'Web 基础',
      kind: CapabilityKind.topic,
      targetLevel: '理解浏览器、DOM、CSS 布局与网络请求',
    );
    final Capability backend = await capabilities.create(
      visionId: vision.id,
      parentId: software.id,
      title: '后端',
      kind: CapabilityKind.subject,
      targetLevel: '能设计稳定的服务端与数据模型',
      targetMastery: 3,
    );
    await capabilities.create(
      visionId: vision.id,
      parentId: backend.id,
      title: 'Python / FastAPI',
      kind: CapabilityKind.topic,
    );
    await capabilities.create(
      visionId: vision.id,
      parentId: backend.id,
      title: '数据库',
      kind: CapabilityKind.topic,
    );

    final Capability hardware = await capabilities.create(
      visionId: vision.id,
      title: '硬件工程',
      kind: CapabilityKind.domain,
      targetLevel: '能独立完成从原理图到可运行样机',
      targetMastery: 4,
    );
    final Capability pcb = await capabilities.create(
      visionId: vision.id,
      parentId: hardware.id,
      title: 'PCB',
      kind: CapabilityKind.subject,
      targetLevel: '能独立完成原理图、布局与打样验证',
      targetMastery: 3,
    );
    final Capability mcu = await capabilities.create(
      visionId: vision.id,
      parentId: hardware.id,
      title: 'MCU',
      kind: CapabilityKind.subject,
      targetLevel: '能完成常见外设驱动与实时任务',
      targetMastery: 3,
    );
    await capabilities.create(
      visionId: vision.id,
      parentId: mcu.id,
      title: 'STM32',
      kind: CapabilityKind.topic,
    );

    final Capability foundation = await capabilities.create(
      visionId: vision.id,
      title: '工程地基',
      kind: CapabilityKind.domain,
      description: '横切软件与硬件的公共基础，用标签关联两条主线。',
      targetLevel: '能解释并迁移到具体工程问题',
      targetMastery: 3,
      tagsJson: jsonEncode(<String>['横向基础', '软件依赖', '硬件依赖']),
    );
    final Capability math = await capabilities.create(
      visionId: vision.id,
      parentId: foundation.id,
      title: '数学',
      kind: CapabilityKind.subject,
      tagsJson: jsonEncode(<String>['横向基础']),
    );
    await capabilities.create(
      visionId: vision.id,
      parentId: foundation.id,
      title: '电子学',
      kind: CapabilityKind.subject,
      tagsJson: jsonEncode(<String>['硬件依赖']),
    );
    await capabilities.create(
      visionId: vision.id,
      parentId: foundation.id,
      title: '计算机系统',
      kind: CapabilityKind.subject,
      tagsJson: jsonEncode(<String>['软件依赖']),
    );

    await actions.create(
      title: '完成 React Hooks 文档并写一个 Todo Demo',
      capabilityId: react.id,
      executionMode: ExecutionMode.outputLearning,
      estimatedMinutes: 90,
    );
    await actions.create(
      title: '画一块 STM32F103 最小系统板并打样',
      capabilityId: mcu.id,
      estimatedMinutes: 120,
    );
    await actions.create(
      title: '推导一遍 PID 离散化并写笔记',
      capabilityId: math.id,
      executionMode: ExecutionMode.outputLearning,
      estimatedMinutes: 45,
    );
    await actions.create(
      title: '整理前端知识地图（3 个主题）',
      capabilityId: frontend.id,
      estimatedMinutes: 30,
    );

    // 保留一个示例时间块，让时间盒模块首次打开不是空白。
    final DateTime now = DateTime.now();
    final ActionItem sampleTask = await actions.create(
      title: '写下这周最想推进的一个工程目标',
      capabilityId: pcb.id,
      estimatedMinutes: 15,
      status: ActionItemStatus.scheduled,
    );
    final TimeBlock seedBlock = await timeBlocks.schedule(
      title: sampleTask.title,
      startAt: DateTime(now.year, now.month, now.day, 21, 30),
      durationMinutes: 15,
      actionItemId: sampleTask.id,
    );
    await timeBlocks.setCompleted(seedBlock.id, true);
  }

  /// 重新载入示例数据（设置页使用）。
  static Future<void> reload({
    required LocalDatabase db,
    required VisionRepository visions,
    required CapabilityRepository capabilities,
    required ActionItemRepository actions,
    required TimeBlockRepository timeBlocks,
  }) async {
    await db.settings.put(_flag, false);
    await seedIfNeeded(
      db: db,
      visions: visions,
      capabilities: capabilities,
      actions: actions,
      timeBlocks: timeBlocks,
    );
  }
}