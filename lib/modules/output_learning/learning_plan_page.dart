import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../core/database/repositories.dart';
import '../../core/models/models.dart';
import '../../core/services/deletion_service.dart';

import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/state_views.dart';
import 'learning_plan_execution_page.dart';

/// 学习计划：列表 → 阶段/步骤确认与编辑 → 逐阶段执行。
class LearningPlanPage extends StatelessWidget {
  const LearningPlanPage({super.key});

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = context.palette;
    final List<LearningPlan> plans = context
        .watch<LearningPlanRepository>()
        .all;

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text('学习计划', style: context.texts.titleLarge),
        actions: <Widget>[
          IconButton(
            tooltip: '新建计划',
            onPressed: () => _createPlan(context),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: plans.isEmpty
          ? const EmptyState(
              icon: Icons.route_outlined,
              title: '还没有学习计划',
              description: '新建计划，或让 AI 助手生成一份阶段化学习路线。',
            )
          : ListView.separated(
              padding: const EdgeInsets.all(AppSpacing.lg),
              itemCount: plans.length,
              separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
              itemBuilder: (BuildContext context, int index) =>
                  _planCard(context, plans[index]),
            ),
    );
  }

  Future<void> _createPlan(BuildContext context) async {
    final LearningPlan? plan = await openLearningPlanEditor(context);
    if (plan == null || !context.mounted) return;
    await context.read<LearningPlanRepository>().put(plan);
    if (!context.mounted) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => _PlanDetailPage(planId: plan.id)),
    );
  }

  Widget _planCard(BuildContext context, LearningPlan plan) {
    final AppPalette palette = context.palette;
    final List<LearningPhase> phases = plan.phases;
    final int total = phases.fold<int>(
      0,
      (int sum, LearningPhase phase) => sum + phase.steps.length,
    );
    final int done = phases.fold<int>(
      0,
      (int sum, LearningPhase phase) =>
          sum +
          phase.steps
              .where(
                (LearningStep step) => step.status == LearningStepStatus.done,
              )
              .length,
    );
    return AppCard(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _PlanDetailPage(planId: plan.id),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  plan.title,
                  style: context.texts.titleMedium,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              AppGhostButton(
                label: plan.status.label,
                dense: true,
                onPressed: null,
              ),
            ],
          ),
          if (plan.goal.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 4),
            Text(plan.goal, style: context.texts.bodySmall),
          ],
          const SizedBox(height: 8),
          Text(
            '${phases.length} 个阶段 · $done/$total 步完成'
            ' · ${plan.scenario.label} · ${plan.closureMode.label}'
            '${plan.timeBudgetMinutes == null ? '' : ' · 预算 ${plan.timeBudgetMinutes} 分钟'}',
            style: context.texts.labelSmall,
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.pill),
            child: Container(
              height: 6,
              color: palette.surfaceMuted,
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: total == 0
                    ? 0.001
                    : (done / total).clamp(0.001, 1.0),
                child: Container(color: palette.accent),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlanDetailPage extends StatelessWidget {
  const _PlanDetailPage({required this.planId});

  final String planId;

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = context.palette;
    final LearningPlan? plan = context.watch<LearningPlanRepository>().byId(
      planId,
    );

    if (plan == null) {
      return Scaffold(
        backgroundColor: palette.background,
        appBar: AppBar(backgroundColor: Colors.transparent),
        body: const EmptyState(
          icon: Icons.delete_outline_rounded,
          title: '计划已删除',
          description: '返回列表选择其他计划。',
        ),
      );
    }

    final InsightRepository insightRepo = context.watch<InsightRepository>();
    final List<Insight> planInsights = <Insight>[
      for (final String id in plan.insightIds)
        if (insightRepo.byId(id) != null) insightRepo.byId(id)!,
    ];
    final ActionItem? boundTask = (plan.taskId ?? '').isEmpty
        ? null
        : context.watch<ActionItemRepository>().byId(plan.taskId!);
    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(plan.title, style: context.texts.titleLarge),
        actions: <Widget>[
          IconButton(
            tooltip: '删除计划',
            onPressed: () => _deletePlan(context, plan),
            icon: Icon(Icons.delete_outline_rounded, color: palette.danger),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: <Widget>[
          if (boundTask != null) ...<Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    '绑定任务：${boundTask.title}',
                    style: context.texts.bodySmall,
                  ),
                ),
                AppGhostButton(
                  label: '解绑',
                  dense: true,
                  onPressed: () => _unbindTask(context, plan),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (planInsights.isNotEmpty) ...<Widget>[
            Text('引用的规律', style: context.texts.labelSmall),
            const SizedBox(height: 4),
            for (final Insight insight in planInsights)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '· ${insight.sentence}',
                  style: context.texts.bodySmall,
                ),
              ),
            const SizedBox(height: AppSpacing.md),
          ],
          if (plan.goal.trim().isNotEmpty)
            Text(plan.goal, style: context.texts.bodyMedium),
          if (plan.basics.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 4),
            Text('基础：${plan.basics}', style: context.texts.bodySmall),
          ],
          const SizedBox(height: AppSpacing.md),
          for (int index = 0; index < plan.phases.length; index++)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpacing.md),
              child: _phaseCard(context, plan, plan.phases[index], index),
            ),
          AppGhostButton(
            label: '添加阶段',
            icon: Icons.add_rounded,
            onPressed: () => _addPhase(context, plan),
          ),
        ],
      ),
    );
  }

  Widget _phaseCard(
    BuildContext context,
    LearningPlan plan,
    LearningPhase phase,
    int index,
  ) {
    final AppPalette palette = context.palette;
    final int done = phase.steps
        .where((LearningStep step) => step.status == LearningStepStatus.done)
        .length;
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '阶段 ${index + 1} · ${phase.title}',
                  style: context.texts.titleSmall,
                ),
              ),
              Text(
                '$done/${phase.steps.length}',
                style: context.texts.labelSmall,
              ),
            ],
          ),
          if (phase.summary.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: 4),
            Text(phase.summary, style: context.texts.bodySmall),
          ],
          const SizedBox(height: AppSpacing.sm),
          for (final LearningStep step in phase.steps)
            _stepRow(context, plan, phase, step),
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              AppGhostButton(
                label: '添加步骤',
                dense: true,
                icon: Icons.add_rounded,
                onPressed: () => _addStep(context, plan, phase),
              ),
              const Spacer(),
              AppPrimaryButton(
                label: phase.steps.isEmpty
                    ? '先添加步骤'
                    : done == phase.steps.length
                    ? '阶段已完成'
                    : '开始本阶段',
                dense: true,
                onPressed: phase.steps.isEmpty || done == phase.steps.length
                    ? null
                    : () => _startPhase(context, plan, phase),
              ),
            ],
          ),
          if (done > 0 && done == phase.steps.length)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '本阶段已完成，可继续下一阶段。',
                style: context.texts.labelSmall?.copyWith(
                  color: palette.success,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _stepRow(
    BuildContext context,
    LearningPlan plan,
    LearningPhase phase,
    LearningStep step,
  ) {
    final AppPalette palette = context.palette;
    final bool done = step.status == LearningStepStatus.done;
    return InkWell(
      onTap: () => _editStep(context, plan, phase, step),
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(
              done
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 18,
              color: done ? palette.success : palette.textTertiary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    step.title,
                    style: context.texts.bodyMedium?.copyWith(
                      decoration: done ? TextDecoration.lineThrough : null,
                      color: done ? palette.textSecondary : null,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: <Widget>[
                      AppChip(
                        label: step.stepType.label,
                        dense: true,
                        color: palette.accent,
                      ),
                      if (step.outputType != null) ...<Widget>[
                        const SizedBox(width: 4),
                        AppChip(
                          label: step.outputType!.label,
                          dense: true,
                          color: palette.accent,
                        ),
                      ],
                    ],
                  ),
                  if (step.processGoal.trim().isNotEmpty)
                    Text(
                      '过程目标：${step.processGoal}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.texts.labelSmall?.copyWith(
                        color: palette.textSecondary,
                      ),
                    ),
                  if (step.outputPrompt.trim().isNotEmpty)
                    Text(
                      step.outputPrompt,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.texts.labelSmall,
                    ),
                ],
              ),
            ),
            IconButton(
              tooltip: '删除步骤',
              visualDensity: VisualDensity.compact,
              iconSize: 14,
              onPressed: () => _deleteStep(context, plan, phase, step),
              icon: Icon(Icons.close_rounded, color: palette.textTertiary),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editStep(
    BuildContext context,
    LearningPlan plan,
    LearningPhase phase,
    LearningStep step,
  ) async {
    final LearningStep? updated = await _openStepEditor(context, step);
    if (updated == null) return;
    final List<LearningStep> steps = phase.steps
        .map((LearningStep item) => item.id == step.id ? updated : item)
        .toList(growable: false);
    await _savePhase(context, plan, phase.copyWith(steps: steps));
  }

  Future<void> _addStep(
    BuildContext context,
    LearningPlan plan,
    LearningPhase phase,
  ) async {
    final LearningStep? step = await _openStepEditor(
      context,
      LearningStep.create(title: ''),
    );
    if (step == null || step.title.trim().isEmpty) return;
    await _savePhase(
      context,
      plan,
      phase.copyWith(steps: <LearningStep>[...phase.steps, step]),
    );
  }

  Future<void> _deleteStep(
    BuildContext context,
    LearningPlan plan,
    LearningPhase phase,
    LearningStep step,
  ) async {
    final List<LearningStep> steps = phase.steps
        .where((LearningStep item) => item.id != step.id)
        .toList(growable: false);
    await _savePhase(context, plan, phase.copyWith(steps: steps));
  }

  Future<void> _addPhase(BuildContext context, LearningPlan plan) async {
    final LearningPhase? phase = await _openPhaseEditor(context);
    if (phase == null) return;
    await context.read<LearningPlanRepository>().put(
      plan.copyWith(phases: <LearningPhase>[...plan.phases, phase]),
    );
  }

  Future<void> _savePhase(
    BuildContext context,
    LearningPlan plan,
    LearningPhase phase,
  ) async {
    final List<LearningPhase> phases = plan.phases
        .map((LearningPhase item) => item.id == phase.id ? phase : item)
        .toList(growable: false);
    await context.read<LearningPlanRepository>().put(
      plan.copyWith(
        phases: phases,
        status: plan.status == LearningPlanStatus.draft
            ? LearningPlanStatus.confirmed
            : plan.status,
      ),
    );
  }

  Future<void> _unbindTask(BuildContext context, LearningPlan plan) async {
    await context.read<LearningPlanRepository>().put(
      plan.copyWith(clearTaskId: true),
    );
  }

  Future<void> _deletePlan(BuildContext context, LearningPlan plan) async {
    final bool? confirmed = await showAppSheet<bool>(
      context,
      builder: (BuildContext sheetContext) => AppSheetContent(
        title: '删除这个学习计划？',
        heightFactor: null,
        actions: <Widget>[
          AppGhostButton(
            label: '取消',
            onPressed: () => Navigator.of(sheetContext).pop(false),
          ),
          AppPrimaryButton(
            label: '删除',
            onPressed: () => Navigator.of(sheetContext).pop(true),
          ),
        ],
        child: Text(
          '计划及其学习会话、复习节点与复习排期会从本地永久删除；成果记录保留。',
          style: sheetContext.texts.bodyMedium,
        ),
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await context.read<DeletionService>().deletePlan(plan.id);
    if (!context.mounted) return;
    Navigator.of(context).pop();
  }

  Future<void> _startPhase(
    BuildContext context,
    LearningPlan plan,
    LearningPhase phase,
  ) async {
    final LearningSessionRepository sessions = context
        .read<LearningSessionRepository>();
    LearningSession? session;
    for (final LearningSession item in sessions.all) {
      if (item.planId == plan.id &&
          item.phaseId == phase.id &&
          !item.isFinished) {
        session = item;
        break;
      }
    }
    if (session == null) {
      final LearningStep first = phase.steps.firstWhere(
        (LearningStep step) => step.status != LearningStepStatus.done,
        orElse: () => phase.steps.first,
      );
      session = LearningSession.create(
        actionItemId: plan.taskId ?? 'plan-${plan.id}',
        title: '${plan.title} · ${phase.title}',
      ).copyWith(
        planId: plan.id,
        phaseId: phase.id,
        stepId: first.id,
      );
      await sessions.put(session);
    }
    if (plan.status != LearningPlanStatus.inProgress) {
      await context.read<LearningPlanRepository>().put(
        plan.copyWith(status: LearningPlanStatus.inProgress),
      );
    }
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LearningPlanExecutionPage(
          planId: plan.id,
          phaseId: phase.id,
          sessionId: session!.id,
        ),
      ),
    );
  }
}

/// 直接打开某个学习计划的详情。
Future<void> openLearningPlanDetail(BuildContext context, String planId) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => _PlanDetailPage(planId: planId)),
  );
}

/// 新建学习计划编辑器；`taskTitle` 用于从任务直接进入时预填标题。
Future<LearningPlan?> openLearningPlanEditor(
  BuildContext context, {
  String? taskTitle,
}) async {
  final TextEditingController title = TextEditingController(
    text: taskTitle ?? '',
  );
  final TextEditingController goal = TextEditingController();
  final TextEditingController basics = TextEditingController();
  final TextEditingController budget = TextEditingController();
  final TextEditingController outline = TextEditingController(
    text:
        '# 阶段一 | 先建立认知\n'
        '- 读介绍 | 理解目标 | 用自己的话解释 | 能说 3 点\n',
  );

  final List<ActionItem> bindableTasks = context
      .read<ActionItemRepository>()
      .all
      .where(
        (ActionItem item) =>
            !item.isCompleted &&
            item.status != ActionItemStatus.consolidating,
      )
      .toList(growable: false);
  final List<Insight> bindableInsights = context
      .read<InsightRepository>()
      .all
      .toList(growable: false);
  final Set<String> insightIds = <String>{};

  String? boundTaskId;


  LearningScenario scenario = LearningScenario.course;
  LearningClosureMode closureMode = LearningClosureMode.full;

  final LearningPlan? plan = await showAppSheet<LearningPlan>(
    context,
    builder: (BuildContext sheetContext) => AppSheetContent(
      title: '新建学习计划',
      heightFactor: 0.88,
      maxWidth: 640,
      actions: <Widget>[
        AppGhostButton(
          label: '取消',
          onPressed: () => Navigator.of(sheetContext).pop(),
        ),
        AppPrimaryButton(
          label: '保存计划',
          onPressed: () => Navigator.of(sheetContext).pop(
            LearningPlan.create(
              title: title.text.trim().isEmpty ? '未命名学习计划' : title.text.trim(),
              taskId: boundTaskId,
              capabilityId: boundTaskId == null
                  ? null
                  : context
                        .read<ActionItemRepository>()
                        .byId(boundTaskId!)
                        ?.capabilityId,
              insightIdsJson: jsonEncode(insightIds.toList()),
              goal: goal.text.trim(),
              basics: basics.text.trim(),
              timeBudgetMinutes: int.tryParse(budget.text.trim()),
              status: LearningPlanStatus.confirmed,
              scenario: scenario,
              closureMode: closureMode,
              phases: _parsePhases(outline.text),
              createdBy: 'user',
            ),
          ),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AppTextField(
            controller: title,
            dense: true,
            hintText: '学习主题，如：GCN 基本原理与实现',
          ),
          const SizedBox(height: 8),
          AppTextField(controller: goal, dense: true, hintText: '学习目标（可选）'),
          const SizedBox(height: 8),
          AppTextField(controller: basics, dense: true, hintText: '当前基础（可选）'),
          const SizedBox(height: 8),
          AppTextField(
            controller: budget,
            dense: true,
            keyboardType: TextInputType.number,
            hintText: '时间预算（分钟，可选）',
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              AppGhostButton(
                label: '课程模板',
                dense: true,
                icon: Icons.school_outlined,
                onPressed: () {
                  scenario = LearningScenario.course;
                  closureMode = LearningClosureMode.full;
                  outline.text = _templateOutline(scenario, closureMode);
                },
              ),
              AppGhostButton(
                label: '项目模板',
                dense: true,
                icon: Icons.build_outlined,
                onPressed: () {
                  scenario = LearningScenario.project;
                  closureMode = LearningClosureMode.full;
                  outline.text = _templateOutline(scenario, closureMode);
                },
              ),
              AppGhostButton(
                label: '简短模板',
                dense: true,
                icon: Icons.bolt_outlined,
                onPressed: () {
                  scenario = LearningScenario.course;
                  closureMode = LearningClosureMode.quick;
                  outline.text = _templateOutline(scenario, closureMode);
                },
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            '绑定任务（可选；绑定后该任务会变为输出式学习）',
            style: context.texts.labelSmall,
          ),
          const SizedBox(height: 6),
          _BindTaskDropdown(
            tasks: bindableTasks,
            initialTaskId: boundTaskId,
            onChanged: (String? taskId) => boundTaskId = taskId,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            '引用规律卡（可选；执行页会提醒你遵循）',
            style: context.texts.labelSmall,
          ),
          const SizedBox(height: 6),
          if (bindableInsights.isEmpty)
            Text(
              '还没有规律卡：在「及时复盘 → 周复盘」写一条规律即可生成。',
              style: context.texts.labelSmall,
            )
          else
            StatefulBuilder(
              builder: (BuildContext context, StateSetter setInsight) => Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <Widget>[
                  for (final Insight insight in bindableInsights)
                    AppChip(
                      label: insight.sentence.length > 18
                          ? '${insight.sentence.substring(0, 18)}…'
                          : insight.sentence,
                      dense: true,
                      filled: insightIds.contains(insight.id),
                      color: insightIds.contains(insight.id)
                          ? context.palette.accent
                          : null,
                      onTap: () => setInsight(() {
                        if (!insightIds.remove(insight.id)) {
                          insightIds.add(insight.id);
                        }
                      }),
                    ),
                ],
              ),
            ),
          const SizedBox(height: AppSpacing.md),
          Text('阶段与步骤（# 阶段，- 步骤；用 | 分隔字段）', style: context.texts.labelSmall),
          const SizedBox(height: 4),
          AppTextField(
            controller: outline,
            minLines: 6,
            maxLines: 10,
            hintText:
                '# 阶段一 | 先建立认知\n'
                '- 读介绍 | 理解目标 | 用自己的话解释 | 能说 3 点\n'
                '# 阶段二\n'
                '- 独立实现 | 动手 | 写最小代码 | 能跑通',
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '保存后可在详情页继续调整步骤；AI 助手生成的计划也会出现在这里。',
            style: context.texts.labelSmall,
          ),
        ],
      ),
    ),
  );
  title.dispose();
  goal.dispose();
  basics.dispose();
  budget.dispose();
  outline.dispose();
  return plan;
}

/// 绑定任务下拉：空串代表「不绑定任务」。
class _BindTaskDropdown extends StatefulWidget {
  const _BindTaskDropdown({
    required this.tasks,
    required this.initialTaskId,
    required this.onChanged,
  });

  final List<ActionItem> tasks;
  final String? initialTaskId;
  final ValueChanged<String?> onChanged;

  @override
  State<_BindTaskDropdown> createState() => _BindTaskDropdownState();
}

class _BindTaskDropdownState extends State<_BindTaskDropdown> {
  static const String _none = '';
  String _value = _none;

  @override
  void initState() {
    super.initState();
    _value = widget.initialTaskId ?? _none;
  }

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = context.palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: palette.hairline),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _value,
          isExpanded: true,
          borderRadius: BorderRadius.circular(AppRadius.md),
          dropdownColor: palette.surface,
          icon: Icon(
            Icons.expand_more_rounded,
            size: 18,
            color: palette.textSecondary,
          ),
          style: context.texts.bodyMedium?.copyWith(
            color: palette.textPrimary,
          ),
          items: <DropdownMenuItem<String>>[
            const DropdownMenuItem<String>(
              value: _none,
              child: Text('不绑定任务'),
            ),
            for (final ActionItem task in widget.tasks)
              DropdownMenuItem<String>(
                value: task.id,
                child: Text(task.title, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (String? value) {
            final String next = value ?? _none;
            setState(() => _value = next);
            widget.onChanged(next.isEmpty ? null : next);
          },
        ),
      ),
    );
  }
}

List<LearningPhase> _parsePhases(String raw) {
  final List<LearningPhase> phases = <LearningPhase>[];
  String phaseTitle = '';
  String phaseSummary = '';
  List<LearningStep> steps = <LearningStep>[];

  void flush() {
    if (phaseTitle.trim().isEmpty && steps.isEmpty) return;
    phases.add(
      LearningPhase.create(
        title: phaseTitle.trim().isEmpty ? '学习阶段' : phaseTitle.trim(),
        summary: phaseSummary.trim(),
        steps: steps,
      ),
    );
    steps = <LearningStep>[];
    phaseTitle = '';
    phaseSummary = '';
  }

  for (final String line in raw.split('\n')) {
    final String text = line.trim();
    if (text.isEmpty) continue;
    if (text.startsWith('#')) {
      flush();
      final List<String> parts = text
          .replaceFirst('#', '')
          .split('|')
          .map((String item) => item.trim())
          .toList();
      phaseTitle = parts.isNotEmpty ? parts[0] : '';
      phaseSummary = parts.length > 1 ? parts[1] : '';
    } else if (text.startsWith('-')) {
      final List<String> parts = text
          .replaceFirst('-', '')
          .split('|')
          .map((String item) => item.trim())
          .toList();
      steps.add(
        LearningStep.create(
          title: parts.isNotEmpty ? parts[0] : '学习步骤',
          purpose: parts.length > 1 ? parts[1] : '',
          outputPrompt: parts.length > 2 ? parts[2] : '',
          completionCriteria: parts.length > 3 ? parts[3] : '',
        ),
      );
    }
  }
  flush();
  if (phases.isEmpty) {
    phases.add(LearningPhase.create(title: '学习阶段'));
  }
  return phases;
}

String _templateOutline(LearningScenario scenario, LearningClosureMode mode) {
  if (mode == LearningClosureMode.quick) {
    return '# 快速闭环\n'
        '- 白纸输出：合上资料写出核心要点 | 主动回忆 | 独立写出核心内容 | 能不看资料讲清\n'
        '- 自检修正：标出卡壳点并回源 | 反思修正 | 写下漏洞与补法 | 能说清补了什么';
  }
  switch (scenario) {
    case LearningScenario.course:
      return '# 阶段一：课前设问\n'
          '- 课前设问：本章要回答什么 | 带着问题学 | 写下 2-3 个问题 | 问题具体可答\n'
          '# 阶段二：课中寻答\n'
          '- 课中寻答：只抓骨架 | 定向找答案 | 用一句话概括 | 能回答课前问题\n'
          '# 阶段三：课后输出与修正\n'
          '- 白纸默写：合上资料还原框架 | 主动回忆 | 写出框架/公式/要点 | 能对照出差异\n'
          '- 回源补漏：只补漏洞 | 反思修正 | 列出卡壳点与补法 | 能复述补了什么\n'
          '# 阶段四：精炼与二次输出\n'
          '- 精炼编码：类比与解释写作 | 精细化编码 | 用类比讲清概念 | 能用生活例子解释\n'
          '- 费曼讲解：讲给小白听 | 二次输出 | 三分钟讲解录音 | 讲不通处回到上一步\n'
          '# 阶段五：迁移\n'
          '- 迁移测试：换新场景应用 | 迁移 | 写出新场景下的应用 | 能说明适用边界';
    case LearningScenario.project:
      return '# 阶段一：任务拆解\n'
          '- 任务拆解：明确目标与边界 | 输入 | 列出输入输出与约束 | 边界清晰\n'
          '# 阶段二：最小原型\n'
          '- 最小原型：先跑通核心 | 项目输出 | 产出可运行的最小版本 | 能展示核心流程\n'
          '# 阶段三：反馈与修正\n'
          '- 运行对照：找失败点 | 修正 | 记录错误与修复 | 原型更稳定\n'
          '# 阶段四：精炼与二次输出\n'
          '- 精炼：写文字推导/复盘 | 精炼 | 写下原理与取舍 | 能解释为什么这样做\n'
          '- 二次输出：代码复现或讲解 | 项目输出 | 独立复现/讲清 | 不看资料能完成\n'
          '# 阶段五：迁移\n'
          '- 迁移测试：换场景/变体 | 迁移 | 在新场景跑通 | 能说明改动点';
    case LearningScenario.language:
      return '# 阶段一：输入\n'
          '- 精听/精读：抓语音与结构 | 输入 | 标出难点 | 能复述大意\n'
          '# 阶段二：输出\n'
          '- 复述：不看材料说一遍 | 二次输出 | 录音/口述 | 能连续表达\n'
          '- 听写：回听并写 | 主动回忆 | 写出原文 | 错误可控\n'
          '# 阶段三：修正\n'
          '- 对照修正：标出错误 | 修正 | 记录错误类型 | 能改对\n'
          '# 阶段四：迁移\n'
          '- 新场景表达：换话题说 | 迁移 | 用同一结构表达 | 能自然使用';
    case LearningScenario.humanities:
      return '# 阶段一：抓论证\n'
          '- 设问：作者要回答什么 | 带着问题读 | 写出核心问题 | 问题明确\n'
          '# 阶段二：论证重建\n'
          '- 论证重建：还原论点与理由 | 输出 | 写出论证链 | 逻辑连贯\n'
          '# 阶段三：精炼与二次输出\n'
          '- 类比翻译：用生活例子解释 | 精炼 | 写出类比 | 能说明对应关系\n'
          '- 二次论证：换角度再讲 | 二次输出 | 写出反驳与回应 | 能自洽\n'
          '# 阶段四：迁移\n'
          '- 迁移测试：用同一框架分析新材料 | 迁移 | 写出分析 | 能说明差异';
  }
}

Future<LearningStep?> _openStepEditor(
  BuildContext context,
  LearningStep step,
) async {
  final TextEditingController title = TextEditingController(text: step.title);
  final TextEditingController purpose = TextEditingController(
    text: step.purpose,
  );
  final TextEditingController processGoal = TextEditingController(
    text: step.processGoal,
  );
  final TextEditingController output = TextEditingController(
    text: step.outputPrompt,
  );
  final TextEditingController criteria = TextEditingController(
    text: step.completionCriteria,
  );
  LearningStepType stepType = step.stepType;
  LearningOutputType? outputType = step.outputType;

  final LearningStep? result = await showAppSheet<LearningStep>(
    context,
    builder: (BuildContext sheetContext) => StatefulBuilder(
      builder: (BuildContext sheetContext, StateSetter setSheetState) {
        final AppPalette palette = sheetContext.palette;

        Widget fieldLabel(String text) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            text,
            style: sheetContext.texts.labelSmall?.copyWith(
              color: palette.textSecondary,
            ),
          ),
        );

        return AppSheetContent(
          title: step.title.trim().isEmpty ? '添加步骤' : '编辑步骤',
          heightFactor: null,
          actions: <Widget>[
            AppGhostButton(
              label: '取消',
              onPressed: () => Navigator.of(sheetContext).pop(),
            ),
            AppPrimaryButton(
              label: '保存',
              onPressed: () => Navigator.of(sheetContext).pop(
                step.copyWith(
                  title: title.text.trim(),
                  stepType: stepType,
                  outputType: outputType,
                  clearOutputType:
                      stepType != LearningStepType.output || outputType == null,
                  processGoal: processGoal.text.trim(),
                  purpose: purpose.text.trim(),
                  outputPrompt: output.text.trim(),
                  completionCriteria: criteria.text.trim(),
                ),
              ),
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              AppTextField(controller: title, dense: true, hintText: '步骤标题'),
              const SizedBox(height: 12),
              fieldLabel('步骤类型'),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: LearningStepType.values
                    .map((LearningStepType type) {
                      final bool selected = type == stepType;
                      return AppChip(
                        label: type.label,
                        dense: true,
                        filled: selected,
                        color: selected ? palette.accent : null,
                        onTap: () => setSheetState(() {
                          stepType = type;
                          if (type != LearningStepType.output)
                            outputType = null;
                        }),
                      );
                    })
                    .toList(growable: false),
              ),
              if (stepType == LearningStepType.output) ...<Widget>[
                const SizedBox(height: 12),
                fieldLabel('输出方式（可留空）'),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: LearningOutputType.values
                      .map((LearningOutputType type) {
                        final bool selected = type == outputType;
                        return AppChip(
                          label: type.label,
                          dense: true,
                          filled: selected,
                          color: selected ? palette.accent : null,
                          onTap: () => setSheetState(() {
                            outputType = outputType == type ? null : type;
                          }),
                        );
                      })
                      .toList(growable: false),
                ),
              ],
              const SizedBox(height: 12),
              AppTextField(
                controller: processGoal,
                dense: true,
                hintText: '过程目标（如：讲给别人听 / 不看资料写出来）',
              ),
              const SizedBox(height: 8),
              AppTextField(controller: purpose, dense: true, hintText: '本步目标'),
              const SizedBox(height: 8),
              AppTextField(
                controller: output,
                dense: true,
                hintText: '输出要求（用户要独立回答什么）',
              ),
              const SizedBox(height: 8),
              AppTextField(
                controller: criteria,
                dense: true,
                hintText: '完成标准（做到什么程度算完成）',
              ),
            ],
          ),
        );
      },
    ),
  );
  title.dispose();
  purpose.dispose();
  processGoal.dispose();
  output.dispose();
  criteria.dispose();
  return result;
}

Future<LearningPhase?> _openPhaseEditor(BuildContext context) async {
  final TextEditingController title = TextEditingController();
  final TextEditingController summary = TextEditingController();
  final LearningPhase? result = await showAppSheet<LearningPhase>(
    context,
    builder: (BuildContext sheetContext) => AppSheetContent(
      title: '添加阶段',
      heightFactor: null,
      actions: <Widget>[
        AppGhostButton(
          label: '取消',
          onPressed: () => Navigator.of(sheetContext).pop(),
        ),
        AppPrimaryButton(
          label: '添加',
          onPressed: () => Navigator.of(sheetContext).pop(
            LearningPhase.create(
              title: title.text.trim().isEmpty ? '新阶段' : title.text.trim(),
              summary: summary.text.trim(),
            ),
          ),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AppTextField(controller: title, dense: true, hintText: '阶段标题'),
          const SizedBox(height: 8),
          AppTextField(controller: summary, dense: true, hintText: '阶段说明'),
        ],
      ),
    ),
  );
  title.dispose();
  summary.dispose();
  return result;
}
