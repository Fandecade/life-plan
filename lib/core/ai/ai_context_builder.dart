import '../database/repositories.dart';
import '../models/models.dart';
import '../utils/date_utils.dart';

/// 为 AI 构建精简的项目快照，避免一次性发送全部数据。
///
/// 能力树与行动分开呈现；时间盒、学习、复盘、成果都进入快照，
/// 让模型看到「今天真正排了什么」，而不是只看计划日期。
class AiContextBuilder {
  AiContextBuilder({
    required this.visions,
    required this.capabilities,
    required this.actions,
    required this.blocks,
    required this.projects,
    required this.habits,
    required this.reviewLogs,
    required this.insights,
    required this.learningPlans,
    required this.artifacts,
    required this.learningReviews,
  });

  final VisionRepository visions;
  final CapabilityRepository capabilities;
  final ActionItemRepository actions;
  final TimeBlockRepository blocks;
  final ProjectRepository projects;
  final FoggHabitRepository habits;
  final ReviewLogRepository reviewLogs;
  final InsightRepository insights;
  final LearningPlanRepository learningPlans;
  final ArtifactRepository artifacts;
  final LearningReviewRepository learningReviews;

  Map<String, dynamic> buildSnapshot({DateTime? now}) {
    final DateTime today = now ?? DateTime.now();
    final List<ActionItem> allActions = actions.all;
    final List<ActionItem> pending = allActions
        .where((ActionItem item) => !item.isCompleted)
        .toList(growable: false);

    final List<TimeBlock> todayBlocks = blocks.all
        .where((TimeBlock block) => AppDate.isSameDay(block.startAt, today))
        .toList(growable: false)
      ..sort((TimeBlock a, TimeBlock b) => a.startAt.compareTo(b.startAt));
    final List<LearningReview> pendingReviews = learningReviews.all
        .where((LearningReview review) => !review.isDone)
        .toList(growable: false)
      ..sort(
        (LearningReview a, LearningReview b) =>
            a.dueDate.compareTo(b.dueDate),
      );

    return <String, dynamic>{
      'today': AppDate.fullDateLabel(today),
      'counts': <String, dynamic>{
        'visions': visions.all.length,
        'capabilities': capabilities.all.length,
        'pendingTasks': pending.length,
        'projects': projects.all.length,
        'habits': habits.all.length,
        'todayBlocks': todayBlocks.length,
        'learningPlans': learningPlans.all.length,
        'artifacts': artifacts.all.length,
        'pendingReviews': pendingReviews.length,
      },
      'visions': visions.all
          .take(20)
          .map(
            (Vision vision) => <String, dynamic>{
              'id': vision.id,
              'title': vision.title,
              'description': vision.description,
            },
          )
          .toList(growable: false),
      'capabilities': capabilities.all
          .take(80)
          .map(
            (Capability capability) => <String, dynamic>{
              'id': capability.id,
              'visionId': capability.visionId,
              'parentId': capability.parentId,
              'path': capabilities.pathLabel(capability.id),
              'kind': capability.kind.name,
              'title': capability.title,
              'targetLevel': capability.targetLevel,
              'mastery': capability.mastery,
              'targetMastery': capability.targetMastery,
              'tags': capability.tags,
              'milestones': capability.milestones
                  .map((CapabilityMilestone item) => item.title)
                  .toList(growable: false),
            },
          )
          .toList(growable: false),
      'pendingTasks': pending
          .take(50)
          .map(
            (ActionItem item) => <String, dynamic>{
              'id': item.id,
              'title': item.title,
              'status': item.status.label,
              'scheduledDate': item.scheduledDate == null
                  ? null
                  : AppDate.dateKey(item.scheduledDate!),
              'dueDate': item.dueDate == null
                  ? null
                  : AppDate.dateKey(item.dueDate!),
              'estimatedMinutes': item.estimatedMinutes,
              'capabilityId': item.capabilityId,
              'capabilityPath': item.capabilityId == null
                  ? null
                  : capabilities.pathLabel(item.capabilityId!),
              'projectId': item.projectId,
              'projectTitle': item.projectId == null
                  ? null
                  : projects.byId(item.projectId!)?.title,
            },
          )
          .toList(growable: false),
      'todayBlocks': todayBlocks
          .map(
            (TimeBlock block) => <String, dynamic>{
              'id': block.id,
              'title': block.title,
              'startAt': block.startAt.toIso8601String(),
              'durationMinutes': block.plannedMinutes,
              'isCompleted': block.isCompleted,
              'taskTitle': block.actionItemId == null
                  ? null
                  : actions.byId(block.actionItemId!)?.title,
              'reviewId': block.learningReviewId,
            },
          )
          .toList(growable: false),
      'todayTasks': pending
          .where(
            (ActionItem item) =>
                item.scheduledDate != null &&
                AppDate.isSameDay(item.scheduledDate!, today),
          )
          .map(
            (ActionItem item) => <String, dynamic>{
              'id': item.id,
              'title': item.title,
            },
          )
          .toList(growable: false),
      'overdueTasks': pending
          .where(
            (ActionItem item) =>
                item.scheduledDate != null &&
                AppDate.startOfDay(item.scheduledDate!)
                    .isBefore(AppDate.startOfDay(today)),
          )
          .map(
            (ActionItem item) => <String, dynamic>{
              'id': item.id,
              'title': item.title,
              'scheduledDate': AppDate.dateKey(item.scheduledDate!),
            },
          )
          .toList(growable: false),
      'projects': projects.all
          .take(20)
          .map(
            (Project project) => <String, dynamic>{
              'id': project.id,
              'title': project.title,
              'status': project.status.label,
              'goal': project.goal,
              'stagesDone': project.doneStages,
              'stagesTotal': project.stages.length,
              'taskDone': actions.all
                  .where(
                    (ActionItem item) =>
                        item.projectId == project.id && item.isCompleted,
                  )
                  .length,
              'taskTotal': actions.all
                  .where((ActionItem item) => item.projectId == project.id)
                  .length,
              'artifactCount': artifacts.all
                  .where((Artifact item) => item.projectId == project.id)
                  .length,
              'capabilityPaths': project.capabilityIds
                  .map(capabilities.pathLabel)
                  .where((String path) => path.isNotEmpty)
                  .toList(growable: false),
            },
          )
          .toList(growable: false),
      'learningPlans': learningPlans.all
          .take(20)
          .map(
            (LearningPlan plan) => <String, dynamic>{
              'id': plan.id,
              'title': plan.title,
              'status': plan.status.label,
              'scenario': plan.scenario.label,
              'taskTitle': plan.taskId == null
                  ? null
                  : actions.byId(plan.taskId!)?.title,
              'capabilityPath': plan.capabilityId == null
                  ? null
                  : capabilities.pathLabel(plan.capabilityId!),
              'phases': plan.phases.length,
            },
          )
          .toList(growable: false),
      'pendingReviews': pendingReviews
          .take(20)
          .map(
            (LearningReview review) => <String, dynamic>{
              'id': review.id,
              'taskTitle': actions.byId(review.actionItemId)?.title,
              'dueDate': AppDate.dateKey(review.dueDate),
              'intervalDays': review.intervalDays,
              'isOverdue': review.isOverdue,
            },
          )
          .toList(growable: false),
      'recentArtifacts': artifacts.all
          .take(10)
          .map(
            (Artifact item) => <String, dynamic>{
              'id': item.id,
              'title': item.title,
              'type': item.type.label,
              'capabilityPath': item.capabilityId == null
                  ? null
                  : capabilities.pathLabel(item.capabilityId!),
              'projectTitle': item.projectId == null
                  ? null
                  : projects.byId(item.projectId!)?.title,
              'url': item.url,
            },
          )
          .toList(growable: false),
      'habits': habits.all
          .where((FoggHabit habit) => habit.isActive)
          .take(20)
          .map(
            (FoggHabit habit) => <String, dynamic>{
              'id': habit.id,
              'title': habit.tinyBehavior,
              'anchor': habit.anchorPrompt,
              'linkedCapabilityPath': habit.linkedCapabilityId == null
                  ? null
                  : capabilities.pathLabel(habit.linkedCapabilityId!),
              'linkedTaskTitle': habit.linkedActionItemId == null
                  ? null
                  : actions.byId(habit.linkedActionItemId!)?.title,
            },
          )
          .toList(growable: false),
      'recentReviewLogs': reviewLogs.all
          .take(3)
          .map(
            (ReviewLog log) => <String, dynamic>{
              'period': log.periodKey,
              'type': log.periodType.label,
              'wins': log.winsText,
              'blockers': log.blockersText,
              'adjustments': log.adjustmentsText,
              'focus': log.focusText,
            },
          )
          .toList(growable: false),
      'recentInsights': insights.all
          .take(5)
          .map(
            (Insight item) => <String, dynamic>{
              'id': item.id,
              'situation': item.situation,
              'approach': item.approach,
              'boundary': item.boundary,
              'verified': item.verifiedCount,
              'refuted': item.refutedCount,
            },
          )
          .toList(growable: false),
    };
  }
}