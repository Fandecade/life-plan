import 'dart:math' as math;

import '../database/repositories.dart';
import '../models/models.dart';
import 'learning_mastery.dart';

/// 能力掌握度与进度的统一口径。
///
/// 掌握度优先由证据推导（行动完成、成果、阶段成果、复习顺畅），
/// 手动值可以修正甚至下调；没有手动值时直接展示推导值。
/// 能力进度按子节点的掌握度等权聚合，不再用「任务完成数」代替能力水平。
class CapabilityMasteryService {
  CapabilityMasteryService({
    required this.capabilities,
    required this.actions,
    required this.artifacts,
    required this.reviews,
    required this.plans,
  });

  final CapabilityRepository capabilities;
  final ActionItemRepository actions;
  final ArtifactRepository artifacts;
  final LearningReviewRepository reviews;
  final LearningPlanRepository plans;

  static const int maxMastery = 4;

  /// 证据推导值 0–4。
  int derivedMastery(Capability node, {DateTime? now}) {
    final List<Capability> subtree = capabilities.subtreeOf(node.id);
    final Set<String> capabilityIds = subtree
        .map((Capability item) => item.id)
        .toSet();
    final List<ActionItem> subtreeActions = actions.all
        .where(
          (ActionItem item) =>
              item.capabilityId != null &&
              capabilityIds.contains(item.capabilityId),
        )
        .toList(growable: false);
    final DateTime cutoff = (now ?? DateTime.now()).subtract(
      const Duration(days: 30),
    );

    final bool completedRecently = subtreeActions.any(
      (ActionItem item) =>
          item.isCompleted &&
          (item.completedAt ?? item.updatedAt).isAfter(cutoff),
    );
    final bool hasArtifacts = artifacts.all.any(
      (Artifact item) =>
          item.capabilityId != null &&
          capabilityIds.contains(item.capabilityId),
    );
    final bool hasMilestones = subtree.any(
      (Capability item) =>
          item.milestones.any((CapabilityMilestone milestone) => milestone.achieved),
    );
    final bool mastered = _hasMasteredReview(subtreeActions);

    int value = 0;
    if (completedRecently) value = math.max(value, 2);
    if (hasArtifacts || hasMilestones) value = math.max(value, 3);
    if (mastered) value = maxMastery;
    return value;
  }

  /// 展示用掌握度：手动值优先，手动未填写时回落到推导值。
  int effectiveMastery(Capability node, {DateTime? now}) {
    final int derived = derivedMastery(node, now: now);
    final int own;
    if (node.masterySource == 'derived') {
      own = math.max(node.mastery, derived);
    } else if (node.mastery > 0) {
      own = node.mastery.clamp(0, maxMastery);
    } else {
      own = derived;
    }

    final List<Capability> children = capabilities.childrenOf(node.id);
    if (children.isEmpty) return own;
    final int childAverage =
        (children
                    .map((Capability child) => effectiveMastery(child, now: now))
                    .fold<int>(0, (int sum, int value) => sum + value) /
                children.length)
            .round();
    return math.max(own, childAverage);
  }

  /// 能力进度 0–1：子节点掌握度 / 子节点目标掌握度，等权。
  double progressOf(Capability node, {DateTime? now}) {
    final List<Capability> children = capabilities.childrenOf(node.id);
    if (children.isEmpty) {
      final int target = node.targetMastery;
      if (target <= 0) return 0;
      return (effectiveMastery(node, now: now) / target).clamp(0.0, 1.0);
    }
    int targetSum = 0;
    int masterySum = 0;
    for (final Capability child in children) {
      if (child.targetMastery <= 0) continue;
      targetSum += child.targetMastery;
      masterySum += effectiveMastery(child, now: now);
    }
    if (targetSum == 0) return 0;
    return (masterySum / targetSum).clamp(0.0, 1.0);
  }

  /// 愿景整体进度：根节点进度平均值。
  double progressOfVision(String visionId, {DateTime? now}) {
    final List<Capability> roots = capabilities.rootsOf(visionId);
    if (roots.isEmpty) return 0;
    final double sum = roots.fold<double>(
      0,
      (double value, Capability node) =>
          value + progressOf(node, now: now),
    );
    return (sum / roots.length).clamp(0.0, 1.0);
  }

  /// 推导依据，用于掌握度弹窗解释「为什么是这个值」。
  List<String> evidenceOf(Capability node, {DateTime? now}) {
    final List<Capability> subtree = capabilities.subtreeOf(node.id);
    final Set<String> capabilityIds = subtree
        .map((Capability item) => item.id)
        .toSet();
    final List<ActionItem> subtreeActions = actions.all
        .where(
          (ActionItem item) =>
              item.capabilityId != null &&
              capabilityIds.contains(item.capabilityId),
        )
        .toList(growable: false);
    final DateTime cutoff = (now ?? DateTime.now()).subtract(
      const Duration(days: 30),
    );
    final int completedRecently = subtreeActions
        .where(
          (ActionItem item) =>
              item.isCompleted &&
              (item.completedAt ?? item.updatedAt).isAfter(cutoff),
        )
        .length;
    final int artifactCount = artifacts.all
        .where(
          (Artifact item) =>
              item.capabilityId != null &&
              capabilityIds.contains(item.capabilityId),
        )
        .length;
    final int milestoneCount = subtree.fold<int>(
      0,
      (int sum, Capability item) =>
          sum + item.achievedMilestones,
    );

    final List<String> result = <String>[];
    if (completedRecently > 0) {
      result.add('近 30 天完成 $completedRecently 个行动');
    }
    if (artifactCount > 0) result.add('成果证据 $artifactCount 份');
    if (milestoneCount > 0) result.add('已达成阶段成果 $milestoneCount 项');
    if (_hasMasteredReview(subtreeActions)) {
      result.add('复习顺畅并达到掌握标准');
    }
    return result;
  }

  bool _hasMasteredReview(List<ActionItem> subtreeActions) {
    if (subtreeActions.isEmpty) return false;
    final Map<String, LearningScenario> scenarios = <String, LearningScenario>{
      for (final LearningPlan plan in plans.all)
        if (plan.taskId != null) plan.taskId!: plan.scenario,
    };
    for (final ActionItem action in subtreeActions) {
      final List<LearningReview> list = reviews.all
          .where((LearningReview review) => review.actionItemId == action.id)
          .toList(growable: false);
      if (list.isEmpty) continue;
      final LearningScenario scenario =
          scenarios[action.id] ?? LearningScenario.course;
      if (!LearningMastery.isProjectBased(scenario) &&
          LearningMastery.isMastered(scenario, list)) {
        return true;
      }
      if (LearningMastery.canPromoteEarly(list)) return true;
    }
    return false;
  }
}