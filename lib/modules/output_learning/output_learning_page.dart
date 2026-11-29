import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../core/database/repositories.dart';
import '../../core/models/models.dart';
import '../../core/state/ui_controller.dart';
import '../../core/services/schedule_picker.dart';
import '../../core/services/schedule_service.dart';
import '../../core/utils/date_utils.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_chip.dart';

import '../../core/widgets/state_views.dart';
import 'artifact_dialog.dart';
import 'learning_common.dart';
import 'learning_plan_page.dart';
import 'learning_record.dart';
import 'learning_review_flow.dart';

enum LearningFilter { plans, reviews, archive }

/// 学习监督台：学习计划（今日待学 + 进行中）/ 间隔复习 / 输出成果库。
class OutputLearningPage extends StatefulWidget {
  const OutputLearningPage({super.key});

  @override
  State<OutputLearningPage> createState() => _OutputLearningPageState();
}

class _OutputLearningPageState extends State<OutputLearningPage> {
  LearningFilter _filter = LearningFilter.plans;

  String? _activeReviewId;

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = context.palette;
    final UiController ui = context.watch<UiController>();
    final List<ActionItem> actions = context.watch<ActionItemRepository>().all;
    final LearningSessionRepository sessions = context
        .watch<LearningSessionRepository>();
    final LearningReviewRepository reviews = context
        .watch<LearningReviewRepository>();

    final String? pendingLearning = ui.learningTaskId;
    if (pendingLearning != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _consumePending(pendingLearning, ui);
      });
    }

    final String? pendingReview = ui.learningReviewId;
    if (pendingReview != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ui.consumeLearningReview();
        setState(() => _activeReviewId = pendingReview);
      });
    }

    if (_activeReviewId != null) {
      final LearningReview? review = reviews.byId(_activeReviewId);
      final LearningSession? session = review == null
          ? null
          : sessions.byId(review.sessionId);
      final ActionItem? task = session != null
          ? _taskForSession(actions, session)
          : (review == null ? null : _findTask(actions, review.actionItemId));
      if (review != null && task != null) {
        return LearningReviewFlow(
          key: ValueKey<String>('review-${review.id}'),
          review: review,
          task: task,
          session: session,
          onClose: () => setState(() => _activeReviewId = null),
        );
      }
    }

    final List<ActionItem> learningTasks = actions
        .where(
          (ActionItem item) =>
              item.executionMode == ExecutionMode.outputLearning,
        )
        .toList(growable: false);
    final List<ActionItem> todayTasks = learningTasks
        .where(
          (ActionItem item) =>
              !item.isCompleted &&
              item.status != ActionItemStatus.consolidating &&
              sessions.inProgressFor(item.id) == null,
        )
        .toList(growable: false);
    final List<LearningSession> draftSessions = sessions.inProgress;
    final List<LearningReview> dueReviews = reviews.dueBy(DateTime.now());
    final List<LearningSession> archiveSessions = sessions.finished;

    final Map<LearningFilter, int> counts = <LearningFilter, int>{
      LearningFilter.plans: todayTasks.length + draftSessions.length,
      LearningFilter.reviews: dueReviews.length,
      LearningFilter.archive: archiveSessions.length,
    };

    return Column(
      children: <Widget>[
        _header(context, counts),
        Divider(color: palette.hairline, height: 1),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.md,
              AppSpacing.xl,
              AppSpacing.xxl,
            ),
            children: switch (_filter) {
              LearningFilter.plans => _planWidgets(
                context,
                todayTasks,
                draftSessions,
                actions,
              ),
              LearningFilter.reviews => _reviewWidgets(
                context,
                dueReviews,
                sessions,
                actions,
              ),
              LearningFilter.archive => _archiveWidgets(
                context,
                archiveSessions,
                actions,
              ),
            },
          ),
        ),
      ],
    );
  }

  Widget _header(BuildContext context, Map<LearningFilter, int> counts) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, AppSpacing.md, 0, AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    '今日待学与进行中都在这里；复习与成果按周期回看。',
                    style: context.texts.bodySmall,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                AppPrimaryButton(
                  label: '新建学习',
                  icon: Icons.add_rounded,
                  onPressed: _openNewLearning,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm + 2),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            child: SegmentBar<LearningFilter>(
              expand: true,
              options: <SegmentOption<LearningFilter>>[
                SegmentOption<LearningFilter>(
                  value: LearningFilter.plans,
                  label: '学习计划 · ${counts[LearningFilter.plans] ?? 0}',
                ),
                SegmentOption<LearningFilter>(
                  value: LearningFilter.reviews,
                  label: '间隔复习 · ${counts[LearningFilter.reviews] ?? 0}',
                ),
                SegmentOption<LearningFilter>(
                  value: LearningFilter.archive,
                  label: '输出成果库 · ${counts[LearningFilter.archive] ?? 0}',
                ),
              ],
              value: _filter,
              onChanged: (LearningFilter value) =>
                  setState(() => _filter = value),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _planWidgets(
    BuildContext context,
    List<ActionItem> todayTasks,
    List<LearningSession> draftSessions,
    List<ActionItem> actions,
  ) {
    final List<Widget> widgets = <Widget>[];
    final List<LearningPlan> soloPlans = <LearningPlan>[
      for (final LearningPlan plan in context
          .read<LearningPlanRepository>()
          .all)
        if ((plan.taskId ?? '').isEmpty &&
            plan.status != LearningPlanStatus.completed &&
            plan.scheduledDate != null)
          plan,
    ]..sort(
      (LearningPlan a, LearningPlan b) =>
          a.scheduledDate!.compareTo(b.scheduledDate!),
    );
    if (draftSessions.isNotEmpty) {
      widgets.add(SectionHeader(title: '进行中 · ${draftSessions.length}'));
      widgets.add(const SizedBox(height: AppSpacing.sm));
      for (final LearningSession session in draftSessions) {
        final ActionItem task = _taskForSession(actions, session);
        final LearningRecord record = _recordOf(context, session, task);
        final LearningPlan? plan = context
            .read<LearningPlanRepository>()
            .byId(session.planId);
        widgets.add(
          GestureDetector(
            onSecondaryTapUp: (TapUpDetails details) =>
                _openDraftMenu(details.globalPosition, session, task),
            child: _taskCard(
              context,
              title: task.title,
              scenario: record.scenario,
              meta:
                  '${record.progressLabel()} · 更新于 ${AppDate.friendlyDay(session.updatedAt)} ${AppDate.timeLabel(session.updatedAt)}',
              actionLabel: '继续',
              onTap: () => _openPlanFor(session),
              extras: <Widget>[
                AppChip(
                  label: '重学',
                  dense: true,
                  icon: Icons.restart_alt_rounded,
                  onTap: () => _restartPlan(session),
                ),
                AppChip(
                  label: '排期',
                  dense: true,
                  icon: Icons.event_outlined,
                  onTap: () => _rescheduleSession(session, plan),
                ),
              ],
            ),
          ),
        );
        widgets.add(const SizedBox(height: AppSpacing.sm));
      }
      widgets.add(const SizedBox(height: AppSpacing.md));
    }

    if (todayTasks.isNotEmpty) {
      widgets.add(SectionHeader(title: '今日待学 · ${todayTasks.length}'));
      widgets.add(const SizedBox(height: AppSpacing.sm));
      for (final ActionItem task in todayTasks) {
        widgets.add(
          _taskCard(
            context,
            title: task.title,
            scenario: null,
            meta: task.scheduledDate == null
                ? '未开始 · 可直接开始或先排期'
                : '未开始 · 计划于 ${AppDate.monthDayLabel(task.scheduledDate!)}',
            actionLabel: '开始',
            onTap: () => _startOrContinue(task),
            extras: <Widget>[
              AppChip(
                label: '排期',
                dense: true,
                icon: Icons.event_outlined,
                onTap: () => _rescheduleTask(task),
              ),
            ],
          ),
        );
        widgets.add(const SizedBox(height: AppSpacing.sm));
      }
    }

    if (soloPlans.isNotEmpty) {
      widgets.add(const SizedBox(height: AppSpacing.md));
      widgets.add(SectionHeader(title: '独立学习 · ${soloPlans.length}'));
      widgets.add(const SizedBox(height: AppSpacing.sm));
      for (final LearningPlan plan in soloPlans) {
        widgets.add(
          _taskCard(
            context,
            title: plan.title,
            scenario: plan.scenario,
            meta:
                '独立学习 · 计划于 ${AppDate.monthDayLabel(plan.scheduledDate!)}',
            actionLabel: '开始',
            onTap: () => openLearningPlanDetail(context, plan.id),
            extras: <Widget>[
              AppChip(
                label: '排期',
                dense: true,
                icon: Icons.event_outlined,
                onTap: () => _reschedulePlan(plan),
              ),
            ],
          ),
        );
        widgets.add(const SizedBox(height: AppSpacing.sm));
      }
    }

    if (widgets.isEmpty) {
      return <Widget>[
        const EmptyState(
          icon: Icons.auto_stories_outlined,
          title: '还没有学习',
          description: '新建学习，或把任务的执行模式设为「输出式学习」。',
        ),
      ];
    }

    widgets.add(const SizedBox(height: AppSpacing.md));
    widgets.add(
      Align(
        alignment: Alignment.centerLeft,
        child: AppGhostButton(
          label: '管理全部计划',
          dense: true,
          onPressed: _openPlans,
        ),
      ),
    );
    return widgets;
  }

  List<Widget> _reviewWidgets(
    BuildContext context,
    List<LearningReview> dueReviews,
    LearningSessionRepository sessions,
    List<ActionItem> actions,
  ) {
    if (dueReviews.isEmpty) {
      return <Widget>[
        const EmptyState(
          icon: Icons.event_available_outlined,
          title: '今天没有到期的复习',
          description: '完成学习后，系统会按 1/3/7/15/30 天自动排复习节点。',
        ),
      ];
    }
    final List<Widget> widgets = <Widget>[
      SectionHeader(title: '到期复习 · ${dueReviews.length}'),
      const SizedBox(height: AppSpacing.sm),
    ];
    for (final LearningReview review in dueReviews) {
      final LearningSession? session = sessions.byId(review.sessionId);
      final ActionItem? task =
          _findTask(actions, review.actionItemId) ??
          (session == null ? null : _taskForSession(actions, session));
      if (task == null) continue;
      widgets.add(
        _taskCard(
          context,
          title: task.title,
          scenario: session == null
              ? null
              : _recordOf(context, session, task).scenario,
          meta: '${reviewDueLabel(review)} · 间隔 ${review.intervalDays} 天',
          actionLabel: '开始回忆',
          onTap: () => setState(() => _activeReviewId = review.id),
        ),
      );
    }
    return widgets;
  }


  List<Widget> _archiveWidgets(
    BuildContext context,
    List<LearningSession> archiveSessions,
    List<ActionItem> actions,
  ) {
    if (archiveSessions.isEmpty) {
      return <Widget>[
        const EmptyState(
          icon: Icons.inventory_2_outlined,
          title: '还没有归档的输出',
          description: '通过自检完成一次学习后，成果卡片会归档在这里。',
        ),
      ];
    }
    final List<Widget> widgets = <Widget>[
      SectionHeader(title: '输出成果 · ${archiveSessions.length}'),
      const SizedBox(height: AppSpacing.sm),
    ];
    for (final LearningSession session in archiveSessions) {
      final ActionItem task = _taskForSession(actions, session);
      final LearningRecord record = _recordOf(context, session, task);
      final DateTime date = session.completedAt ?? session.updatedAt;
      widgets.add(
        _taskCard(
          context,
          title: task.title,
          scenario: record.scenario,
          meta: '${AppDate.monthDayLabel(date)} 完成 · ${record.summary()}',
          actionLabel: '查看',
          onTap: () => _showArchive(session, task, record),
        ),
      );
    }
    return widgets;
  }

  Widget _taskCard(
    BuildContext context, {
    required String title,
    required LearningScenario? scenario,
    required String meta,
    required String actionLabel,
    required VoidCallback onTap,
    List<Widget> extras = const <Widget>[],
  }) {
    final Color tone = scenario == null
        ? context.palette.textTertiary
        : LearningVisuals.toneOf(scenario);
    return AppCard(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md + 2,
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
      ),
      onTap: onTap,
      child: Row(
        children: <Widget>[
          Container(
            width: 2.5,
            height: 40,
            decoration: BoxDecoration(
              color: tone,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.bodyLarge,
                ),
                const SizedBox(height: 5),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    if (scenario != null)
                      AppChip(
                        label: scenario.label,
                        dense: true,
                        filled: true,
                        color: tone,
                      ),
                    ...extras,
                    MetaText(meta, maxLines: 2),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          AppGhostButton(label: actionLabel, dense: true, onPressed: onTap),
        ],
      ),
    );
  }

  Future<void> _consumePending(String taskId, UiController ui) async {
    ui.consumeLearningTask();
    final ActionItem? task = context.read<ActionItemRepository>().byId(taskId);
    if (task == null || !mounted) return;
    await _startOrContinue(task);
  }

  Future<void> _startOrContinue(ActionItem task) async {
    final LearningPlanRepository plans = context.read<LearningPlanRepository>();
    for (final LearningPlan item in plans.all) {
      if (item.taskId == task.id &&
          item.status != LearningPlanStatus.completed &&
          item.status != LearningPlanStatus.paused) {
        openLearningPlanDetail(context, item.id);
        return;
      }
    }
    final LearningPlan? created = await openLearningPlanEditor(
      context,
      taskTitle: task.title,
    );
    if (created == null || !mounted) return;
    await plans.put(created.copyWith(taskId: task.id));
    await _bindTask(task.id);
    if (!mounted) return;
    _openPlans();
  }

  void _openPlans() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => const LearningPlanPage()));
  }

  void _openPlanFor(LearningSession session) {
    final LearningPlan? plan = context
        .read<LearningPlanRepository>()
        .byId(session.planId);
    if (plan == null) {
      _openPlans();
      return;
    }
    openLearningPlanDetail(context, plan.id);
  }

  Future<void> _rescheduleTask(ActionItem task) async {
    final SchedulePickResult? result = await pickScheduleResult(
      context,
      initialDate: task.scheduledDate ?? DateTime.now(),
      allowClearDate: task.scheduledDate != null,
    );
    if (result == null || !mounted) return;
    final ScheduleService service = context.read<ScheduleService>();
    if (result.clearDate) {
      await service.assignDate(task, null);
      if (!mounted) return;
      _toast('已清除计划日期');
      return;
    }
    if (result.dateOnly) {
      await service.assignDate(task, result.start);
      if (!mounted) return;
      _toast('已安排到 ${AppDate.monthDayLabel(result.start)} 的今日待学');
      return;
    }
    await service.scheduleAction(task, result.start);
    if (!mounted) return;
    _toast(
      '已排入 ${AppDate.friendlyDay(result.start)} ${AppDate.timeLabel(result.start)}',
    );
  }

  Future<void> _rescheduleSession(
    LearningSession session,
    LearningPlan? plan,
  ) async {
    final ActionItem? task = context
        .read<ActionItemRepository>()
        .byId(session.actionItemId);
    if (task != null) {
      await _rescheduleTask(task);
      return;
    }
    if (plan == null) return;
    await _reschedulePlan(plan);
  }

  Future<void> _reschedulePlan(LearningPlan plan) async {
    final SchedulePickResult? result = await pickScheduleResult(
      context,
      initialDate: plan.scheduledDate ?? DateTime.now(),
      allowClearDate: plan.scheduledDate != null,
    );
    if (result == null || !mounted) return;
    final LearningPlanRepository plans = context
        .read<LearningPlanRepository>();
    if (result.clearDate) {
      await plans.put(plan.copyWith(clearScheduledDate: true));
      if (!mounted) return;
      _toast('已清除学习排期');
      return;
    }
    await plans.put(plan.copyWith(scheduledDate: result.start));
    if (!mounted) return;
    _toast('已安排到 ${AppDate.monthDayLabel(result.start)}');
  }

  Future<void> _restartPlan(LearningSession session) async {
    final LearningPlan? plan = context
        .read<LearningPlanRepository>()
        .byId(session.planId);
    if (plan == null) return;
    final bool? ok = await showAppSheet<bool>(
      context,
      builder: (BuildContext sheetContext) => AppSheetContent(
        title: '重新学习？',
        actions: <Widget>[
          AppGhostButton(
            label: '取消',
            onPressed: () => Navigator.of(sheetContext).pop(false),
          ),
          AppPrimaryButton(
            label: '重学',
            onPressed: () => Navigator.of(sheetContext).pop(true),
          ),
        ],
        child: Text(
          '会清空「${plan.title}」的步骤进度与已写输出，从头开始。',
          style: sheetContext.texts.bodyMedium,
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final List<LearningPhase> phases = <LearningPhase>[
      for (final LearningPhase phase in plan.phases)
        phase.copyWith(
          steps: <LearningStep>[
            for (final LearningStep step in phase.steps)
              step.copyWith(status: LearningStepStatus.notStarted),
          ],
        ),
    ];
    await context.read<LearningPlanRepository>().put(
      plan.copyWith(phases: phases, status: LearningPlanStatus.confirmed),
    );
    final LearningSessionRepository sessions = context
        .read<LearningSessionRepository>();
    for (final LearningSession item in sessions.all) {
      if (item.planId != plan.id) continue;
      await sessions.softDelete(item.id);
    }
    if (!mounted) return;
    _toast('已重置，可重新开始学习');
  }

  ActionItem _taskForSession(
    List<ActionItem> actions,
    LearningSession session,
  ) {
    return _findTask(actions, session.actionItemId) ??
        ActionItem(
          id: session.actionItemId,
          createdAt: session.createdAt,
          updatedAt: session.updatedAt,
          title: session.title.trim().isEmpty ? '独立学习' : session.title,
          executionMode: ExecutionMode.outputLearning,
        );
  }

  LearningRecord _recordOf(
    BuildContext context,
    LearningSession session,
    ActionItem task,
  ) {
    return learningRecordOf(
      session: session,
      plan: context.read<LearningPlanRepository>().byId(session.planId),
      fallbackTitle: task.title,
    );
  }

  Future<void> _openNewLearning() async {
    final LearningPlan? plan = await openLearningPlanEditor(context);
    if (plan == null || !mounted) return;
    await context.read<LearningPlanRepository>().put(plan);
    await _bindTask(plan.taskId);
    if (!mounted) return;
    _openPlans();
  }

  /// 绑定的任务会切换为「输出式学习」，从而出现在学习列表。
  Future<void> _bindTask(String? taskId) async {
    if (taskId == null) return;
    final ActionItemRepository actions = context.read<ActionItemRepository>();
    final ActionItem? task = actions.byId(taskId);
    if (task == null || task.executionMode == ExecutionMode.outputLearning) {
      return;
    }
    await actions.save(
      task.copyWith(executionMode: ExecutionMode.outputLearning),
    );
  }

  Future<void> _showArchive(
    LearningSession session,
    ActionItem task,
    LearningRecord record,
  ) {
    return showAppSheet<void>(
      context,
      builder: (BuildContext dialogContext) => _ArchiveDialog(
        session: session,
        task: task,
        record: record,
        onDelete: () {
          Navigator.of(dialogContext).pop();
          _deleteSession(session);
        },
        onRestart: () {
          Navigator.of(dialogContext).pop();
          _restartLearning(task);
        },
      ),
    );
  }

  Future<void> _openDraftMenu(
    Offset globalPosition,
    LearningSession session,
    ActionItem task,
  ) async {
    final RenderBox overlay =
        Overlay.of(context).context.findRenderObject() as RenderBox;
    final RelativeRect position = RelativeRect.fromLTRB(
      globalPosition.dx,
      globalPosition.dy,
      overlay.size.width - globalPosition.dx,
      overlay.size.height - globalPosition.dy,
    );
    final AppPalette palette = context.palette;

    final String? action = await showMenu<String>(
      context: context,
      position: position,
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: BorderSide(color: palette.border),
      ),
      items: <PopupMenuEntry<String>>[
        PopupMenuItem<String>(
          value: 'cancel',
          height: 40,
          child: Row(
            children: <Widget>[
              Icon(
                Icons.delete_outline_rounded,
                size: 15,
                color: palette.danger,
              ),
              const SizedBox(width: AppSpacing.sm),
              Text('取消本次学习', style: context.texts.bodyMedium),
            ],
          ),
        ),
      ],
    );
    if (action == 'cancel' && mounted) {
      await _cancelSession(session, task);
    }
  }

  Future<void> _cancelSession(LearningSession session, ActionItem task) async {
    final bool? confirmed = await showAppSheet<bool>(
      context,
      builder: (BuildContext sheetContext) {
        final AppPalette p = sheetContext.palette;
        return AppSheetContent(
          title: '取消本次学习？',
          heightFactor: null,
          actions: <Widget>[
            AppGhostButton(
              label: '先保留',
              onPressed: () => Navigator.of(sheetContext).pop(false),
            ),
            AppPrimaryButton(
              label: '确认取消',
              onPressed: () => Navigator.of(sheetContext).pop(true),
            ),
          ],
          child: Text(
            '已填写的步骤内容会被丢弃，任务回到「今日待学」，不会生成复习提醒。',
            style: sheetContext.texts.bodyMedium?.copyWith(
              color: p.textSecondary,
            ),
          ),
        );
      },
    );
    if (confirmed != true || !mounted) return;

    await context.read<LearningSessionRepository>().softDelete(session.id);
    if (!mounted) return;

    _toast('已取消本次学习，任务回到待学');
  }

  void _toast(String message) {
    final AppPalette palette = context.palette;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: context.texts.bodyMedium?.copyWith(color: palette.background),
        ),
        backgroundColor: palette.textPrimary,
        behavior: SnackBarBehavior.floating,
        width: 280,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _deleteSession(LearningSession session) async {
    await context.read<LearningSessionRepository>().softDelete(session.id);
    if (!mounted) return;
    _toast('已删除该条输出记录，学习状态不变');
  }

  /// 清空该任务的学习状态：会话、复习队列与复习时间块一并清理，任务回到进行中。
  Future<void> _restartLearning(ActionItem task) async {
    final LearningSessionRepository sessions = context
        .read<LearningSessionRepository>();
    final LearningReviewRepository reviews = context
        .read<LearningReviewRepository>();
    final TimeBlockRepository blocks = context.read<TimeBlockRepository>();
    final ActionItemRepository actions = context.read<ActionItemRepository>();

    for (final LearningSession item in sessions.forActionItem(task.id)) {
      await sessions.softDelete(item.id);
    }
    for (final LearningReview review in reviews.forActionItem(task.id)) {
      final TimeBlock? block = blocks.forReview(review.id);
      if (block != null) {
        await blocks.softDelete(block.id);
      }
      await reviews.softDelete(review.id);
    }
    await actions.setStatus(task.id, ActionItemStatus.inProgress);
    if (!mounted) return;
    setState(() => _filter = LearningFilter.plans);
    _toast('已清空学习记录，可从学习计划重新开始');
  }

  ActionItem? _findTask(List<ActionItem> actions, String id) {
    for (final ActionItem item in actions) {
      if (item.id == id) return item;
    }
    return null;
  }

  
}

/// 成果查看：按学习步骤分块展示，每块可独立折叠，也可一键全部展开/收起。
class _ArchiveDialog extends StatefulWidget {
  const _ArchiveDialog({
    required this.session,
    required this.task,
    required this.record,
    required this.onDelete,
    required this.onRestart,
  });

  final LearningSession session;
  final ActionItem task;
  final LearningRecord record;
  final VoidCallback onDelete;
  final VoidCallback onRestart;

  @override
  State<_ArchiveDialog> createState() => _ArchiveDialogState();
}

class _ArchiveDialogState extends State<_ArchiveDialog> {
  static const int _blockerSection = 100;
  static const int _linkSection = 101;

  late final Set<int> _expanded = <int>{
    for (int index = 0; index < widget.record.steps.length; index++) index,
    _blockerSection,
    _linkSection,
  };
  bool _allExpanded = true;

  int get _sectionCount => widget.record.steps.length + 2;

  void _toggleAll() {
    setState(() {
      _allExpanded = !_allExpanded;
      _expanded.clear();
      if (_allExpanded) {
        for (int index = 0; index < widget.record.steps.length; index++) {
          _expanded.add(index);
        }
        _expanded.addAll(<int>{_blockerSection, _linkSection});
      }
    });
  }

  void _toggleSection(int id) {
    setState(() {
      if (_expanded.contains(id)) {
        _expanded.remove(id);
      } else {
        _expanded.add(id);
      }
      _allExpanded = _expanded.length == _sectionCount;
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = context.palette;
    final Color tone = LearningVisuals.toneOf(widget.record.scenario);

    return AppSheetContent(
      title: '输出成果',
      titleTrailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          AppChip(
            label: widget.record.scenario.label,
            dense: true,
            filled: true,
            color: tone,
          ),
          const SizedBox(width: AppSpacing.xs),
          AppGhostButton(
            label: _allExpanded ? '全部收起' : '全部展开',
            dense: true,
            onPressed: _toggleAll,
          ),
        ],
      ),
      heightFactor: 0.82,
      maxWidth: 620,
      scrollable: false,
      actions: <Widget>[
        AppGhostButton(
          label: '删除记录',
          tone: palette.danger,
          onPressed: widget.onDelete,
        ),
        AppGhostButton(
          label: '重新学习',
          icon: Icons.refresh_rounded,
          onPressed: widget.onRestart,
        ),
        AppGhostButton(
          label: '记为能力成果',
          icon: Icons.workspace_premium_outlined,
          onPressed: () async {
            final Artifact? artifact = await showArtifactFromLearningDialog(
              context,
              session: widget.session,
              task: widget.task,
              link: widget.record.link,
              scenario: widget.record.scenario,
            );
            if (artifact == null || !context.mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  '已记为能力成果：${artifact.title}',
                  style: context.texts.bodyMedium?.copyWith(
                    color: palette.background,
                  ),
                ),
                backgroundColor: palette.textPrimary,
                behavior: SnackBarBehavior.floating,
                width: 320,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                duration: const Duration(seconds: 2),
              ),
            );
          },
        ),
        AppPrimaryButton(
          label: '关闭',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              widget.record.title.isNotEmpty
                  ? widget.record.title
                  : widget.task.title,
              style: context.texts.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              '完成于 ${AppDate.fullDateLabel(widget.session.completedAt ?? widget.session.updatedAt)}',
              style: context.texts.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            for (int index = 0; index < widget.record.steps.length; index++)
              _section(
                context,
                sectionId: index,
                title: '${index + 1} ${widget.record.steps[index].title}',
                content: widget.record.steps[index].output,
                tone: tone,
              ),
            _section(
              context,
              sectionId: _blockerSection,
              title: '卡点速记',
              content: widget.record.blockers,
              tone: tone,
            ),
            _section(
              context,
              sectionId: _linkSection,
              title: '外部成果链接',
              content: widget.record.link,
              tone: tone,
              selectable: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _section(
    BuildContext context, {
    required int sectionId,
    required String title,
    required String content,
    required Color tone,
    bool selectable = false,
  }) {
    final AppPalette palette = context.palette;
    final bool expanded = _expanded.contains(sectionId);
    final List<String> lines = content
        .split('\n')
        .map((String line) => line.trim())
        .where((String line) => line.isNotEmpty)
        .toList(growable: false);
    final bool hasContent = lines.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Container(
        decoration: BoxDecoration(
          color: expanded
              ? palette.surfaceMuted.withValues(alpha: 0.35)
              : palette.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: palette.hairline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            InkWell(
              onTap: () => _toggleSection(sectionId),
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
                child: Row(
                  children: <Widget>[
                    StatusDot(
                      color: hasContent ? tone : palette.textTertiary,
                      size: 4,
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(title, style: context.texts.titleSmall),
                    ),
                    Text(
                      hasContent ? '${lines.length} 条' : '未填写',
                      style: context.texts.labelSmall,
                    ),
                    const SizedBox(width: 6),
                    AnimatedRotation(
                      turns: expanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 160),
                      child: Icon(
                        Icons.expand_more_rounded,
                        size: 16,
                        color: palette.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (expanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                child: hasContent
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          for (final String line in lines)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Padding(
                                    padding: const EdgeInsets.only(top: 7),
                                    child: StatusDot(color: tone, size: 3.5),
                                  ),
                                  const SizedBox(width: AppSpacing.sm),
                                  Expanded(
                                    child: selectable
                                        ? SelectableText(
                                            line,
                                            style: context.texts.bodyMedium,
                                          )
                                        : Text(
                                            line,
                                            style: context.texts.bodyMedium,
                                          ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      )
                    : Text('（本次未填写）', style: context.texts.bodySmall),
              ),
          ],
        ),
      ),
    );
  }
}
