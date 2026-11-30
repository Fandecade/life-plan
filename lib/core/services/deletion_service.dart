import 'dart:convert';

import '../database/repositories.dart';
import '../models/models.dart';

/// 级联物理删除：本地不留记录，并清掉其他模块里的关联数据与显示。
///
/// 删除前先由各仓库 [JsonEntityRepository.purge] 写入同步删除变更，
/// 因此登录同步的设备也会同步移除，不会下次拉取时复活。
class DeletionService {
  const DeletionService({
    required this.visions,
    required this.capabilities,
    required this.actions,
    required this.timeBlocks,
    required this.learningSessions,
    required this.learningReviews,
    required this.learningPlans,
    required this.weeklyRoutines,
    required this.routineExceptions,
    required this.reviewLogs,
    required this.foggHabits,
    required this.habitLogs,
    required this.habitRecipeVersions,
    required this.artifacts,
    required this.projects,
    required this.countdowns,
  });

  final VisionRepository visions;
  final CapabilityRepository capabilities;
  final ActionItemRepository actions;
  final TimeBlockRepository timeBlocks;
  final LearningSessionRepository learningSessions;
  final LearningReviewRepository learningReviews;
  final LearningPlanRepository learningPlans;
  final WeeklyRoutineRepository weeklyRoutines;
  final RoutineExceptionRepository routineExceptions;
  final ReviewLogRepository reviewLogs;
  final FoggHabitRepository foggHabits;
  final HabitLogRepository habitLogs;
  final HabitRecipeVersionRepository habitRecipeVersions;
  final ArtifactRepository artifacts;
  final ProjectRepository projects;
  final CountdownRepository countdowns;

  /// 删除愿景：连带其能力、能力下的任务与所有引用。
  Future<void> deleteVision(String visionId) async {
    for (final Capability capability in capabilities.forVision(visionId)) {
      await deleteCapability(capability.id);
    }
    await visions.purge(visionId);
  }

  /// 删除能力：子科目提升到被删节点的父级，本节点行动与关联一并清理。
  Future<void> deleteCapability(String capabilityId) async {
    final Capability? node = capabilities.byId(capabilityId);
    for (final Capability child in capabilities.childrenOf(capabilityId)) {
      await capabilities.move(child.id, node?.parentId);
    }
    await _purgeCapability(capabilityId);
  }

  /// 删除能力：连同整棵子树一起删除。
  Future<void> deleteCapabilityCascade(String capabilityId) async {
    for (final Capability child in capabilities.childrenOf(capabilityId)) {
      await deleteCapabilityCascade(child.id);
    }
    await _purgeCapability(capabilityId);
  }

  Future<void> _purgeCapability(String capabilityId) async {
    for (final ActionItem item in actions.forCapability(capabilityId)) {
      await deleteTask(item.id);
    }
    for (final FoggHabit habit in foggHabits.all) {
      if (habit.linkedCapabilityId != capabilityId) continue;
      await foggHabits.save(habit.copyWith(clearLinkedCapability: true));
    }
    for (final Artifact artifact in artifacts.forCapability(capabilityId)) {
      await artifacts.purge(artifact.id);
    }
    for (final Project project in projects.forCapability(capabilityId)) {
      final List<String> kept = project.capabilityIds
          .where((String id) => id != capabilityId)
          .toList(growable: false);
      await projects.save(
        project.copyWith(
          capabilityIdsJson: jsonEncode(kept),
          syncStatus: SyncStatus.pendingUpdate,
        ),
      );
    }
    for (final LearningPlan plan in learningPlans.all) {
      if (plan.capabilityId != capabilityId) continue;
      await learningPlans.put(
        plan.copyWith(
          clearCapabilityId: true,
          syncStatus: SyncStatus.pendingUpdate,
        ),
      );
    }
    await capabilities.purge(capabilityId);
  }

  /// 删除任务：连带子任务、时间盒排期、固定安排、学习会话与复习、
  /// 学习计划、成果、绑定倒计时与复盘行动项。
  Future<void> deleteTask(String taskId) async {
    for (final ActionItem child in actions.childrenOf(taskId)) {
      await deleteTask(child.id);
    }
    for (final TimeBlock block in timeBlocks.blocksForActionItem(taskId)) {
      await timeBlocks.purge(block.id);
    }
    for (final WeeklyRoutine routine in weeklyRoutines.all) {
      if (routine.actionItemId != taskId) continue;
      for (final RoutineException exception
          in routineExceptions.forRoutine(routine.id)) {
        await routineExceptions.purge(exception.id);
      }
      await weeklyRoutines.purge(routine.id);
    }
    for (final LearningSession session
        in learningSessions.forActionItem(taskId)) {
      await _purgeReviewsOf(session.id);
      await learningSessions.purge(session.id);
    }
    for (final LearningReview review
        in learningReviews.forActionItem(taskId)) {
      await _purgeBlocksOfReview(review.id);
      await learningReviews.purge(review.id);
    }
    for (final LearningPlan plan in learningPlans.all) {
      if (plan.taskId == taskId) await deletePlan(plan.id);
    }
    for (final Artifact artifact in artifacts.forActionItem(taskId)) {
      await artifacts.purge(artifact.id);
    }
    for (final Countdown item in countdowns.all) {
      if (item.sourceTaskId == taskId) await countdowns.purge(item.id);
    }
    for (final FoggHabit habit in foggHabits.all) {
      if (habit.linkedActionItemId != taskId) continue;
      await foggHabits.save(habit.copyWith(clearLinkedActionItem: true));
    }
    await _dropReviewActionItem(taskId);
    await actions.purge(taskId);
  }

  /// 删除项目：任务与成果保留，只解除「所属项目」引用。
  Future<void> deleteProject(String projectId) async {
    for (final ActionItem item in actions.all) {
      if (item.projectId != projectId) continue;
      await actions.save(item.copyWith(clearProject: true));
    }
    for (final Artifact artifact in artifacts.all) {
      if (artifact.projectId != projectId) continue;
      await artifacts.save(artifact.copyWith(clearProject: true));
    }
    await projects.purge(projectId);
  }

  /// 删除学习计划：连带其下会话、复习节点与复习排期时间块。
  Future<void> deletePlan(String planId) async {
    for (final LearningSession session in learningSessions.all) {
      if (session.planId != planId) continue;
      await deleteSession(session.id);
    }
    await learningPlans.purge(planId);
  }

  /// 删除单次学习会话：连带复习与复习时间块；成果保留，只解除会话关联。
  Future<void> deleteSession(String sessionId) async {
    await _purgeReviewsOf(sessionId);
    await learningSessions.purge(sessionId);
    for (final Artifact artifact in artifacts.all) {
      if (artifact.sessionId != sessionId) continue;
      await artifacts.save(artifact.copyWith(clearSession: true));
    }
  }

  /// 清空某个任务的学习记录，保留任务本身。
  Future<void> resetLearningForTask(String taskId) async {
    for (final LearningSession session
        in learningSessions.forActionItem(taskId)) {
      await deleteSession(session.id);
    }
    for (final LearningReview review
        in learningReviews.forActionItem(taskId)) {
      await _purgeBlocksOfReview(review.id);
      await learningReviews.purge(review.id);
    }
  }

  /// 删除微习惯：连带打卡记录、配方版本与下游习惯的锚点绑定。
  Future<void> deleteHabit(String habitId) async {
    for (final HabitLog log in habitLogs.forHabit(habitId)) {
      await habitLogs.purge(log.id);
    }
    for (final HabitRecipeVersion version in habitRecipeVersions.all) {
      if (version.habitId == habitId) await habitRecipeVersions.purge(version.id);
    }
    for (final FoggHabit downstream in foggHabits.all) {
      if (downstream.anchorHabitId != habitId) continue;
      await foggHabits.save(downstream.copyWith(clearAnchorHabit: true));
    }
    await foggHabits.purge(habitId);
  }

  Future<void> _purgeReviewsOf(String sessionId) async {
    for (final LearningReview review
        in learningReviews.forSession(sessionId)) {
      await _purgeBlocksOfReview(review.id);
      await learningReviews.purge(review.id);
    }
  }

  Future<void> _purgeBlocksOfReview(String reviewId) async {
    for (final TimeBlock block in timeBlocks.all) {
      if (block.learningReviewId != reviewId) continue;
      await timeBlocks.purge(block.id);
    }
  }

  /// 复盘「本期行动」里引用该任务的条目一并移除，避免复盘页留悬空行。
  Future<void> _dropReviewActionItem(String taskId) async {
    for (final ReviewLog log in reviewLogs.all) {
      final List<Map<String, dynamic>> items = log.actionItems;
      final List<Map<String, dynamic>> kept = items
          .where((Map<String, dynamic> item) => '${item['taskId'] ?? ''}' != taskId)
          .toList(growable: false);
      if (kept.length == items.length) continue;
      await reviewLogs.save(
        log.copyWith(
          actionItemsJson: jsonEncode(kept),
          syncStatus: SyncStatus.pendingUpdate,
        ),
      );
    }
  }
}