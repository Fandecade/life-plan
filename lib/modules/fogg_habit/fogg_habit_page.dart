import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../core/database/repositories.dart';
import '../../core/models/models.dart';
import '../../core/services/deletion_service.dart';
import '../../core/services/habit_service.dart';
import '../../core/state/ui_controller.dart';
import '../../core/utils/date_utils.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/state_views.dart';
import 'habit_action_line_dialog.dart';
import 'habit_recipe_dialog.dart';

enum HabitFilter { todayAnchors, all, actionLine, recipes }

/// 福格习惯系统首页：今日锚点 / 全部习惯 / 配方调整记录。
class FoggHabitPage extends StatefulWidget {
  const FoggHabitPage({super.key});

  @override
  State<FoggHabitPage> createState() => _FoggHabitPageState();
}

class _FoggHabitPageState extends State<FoggHabitPage> {
  HabitFilter _filter = HabitFilter.todayAnchors;

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = context.palette;
    final List<FoggHabit> habits = context.watch<FoggHabitRepository>().all;
    // 触发打卡变化后的重建
    context.watch<HabitLogRepository>();
    final List<HabitRecipeVersion> versions =
        context.watch<HabitRecipeVersionRepository>().all;

    final List<FoggHabit> activeHabits = habits
        .where((FoggHabit habit) => habit.isActive)
        .toList(growable: false);

    return Column(
      children: <Widget>[
        _header(context, activeHabits.length),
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
              HabitFilter.todayAnchors =>
                _todayWidgets(context, activeHabits),
              HabitFilter.all => _allWidgets(context, habits),
              HabitFilter.actionLine =>
                _actionLineWidgets(context, activeHabits, habits),
              HabitFilter.recipes => _recipeWidgets(context, versions, habits),
            },
          ),
        ),
      ],
    );
  }

  Widget _header(BuildContext context, int activeCount) {
    final AppPalette palette = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.sm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '不靠意志力：锚点之后，做一个 2 分钟内的小动作',
                  style: context.texts.bodySmall,
                ),
              ),
              AppPrimaryButton(
                label: '新建习惯',
                icon: Icons.add_rounded,
                dense: true,
                onPressed: () => _createHabit(context),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm + 2),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: <Widget>[
                AppChip(
                  label: '今日锚点 · $activeCount',
                  dense: true,
                  filled: _filter == HabitFilter.todayAnchors,
                  color: palette.accent,
                  onTap: () =>
                      setState(() => _filter = HabitFilter.todayAnchors),
                ),
                const SizedBox(width: 6),
                AppChip(
                  label: '全部习惯',
                  dense: true,
                  filled: _filter == HabitFilter.all,
                  color: palette.accent,
                  onTap: () => setState(() => _filter = HabitFilter.all),
                ),
                const SizedBox(width: 6),
                AppChip(
                  label: '行动线诊断',
                  dense: true,
                  filled: _filter == HabitFilter.actionLine,
                  color: palette.accent,
                  onTap: () => setState(() => _filter = HabitFilter.actionLine),
                ),
                const SizedBox(width: 6),
                AppChip(
                  label: '配方调整记录',
                  dense: true,
                  filled: _filter == HabitFilter.recipes,
                  color: palette.accent,
                  onTap: () => setState(() => _filter = HabitFilter.recipes),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _todayWidgets(BuildContext context, List<FoggHabit> habits) {
    if (habits.isEmpty) {
      return <Widget>[_emptyState(context)];
    }
    final HabitService service = context.read<HabitService>();
    final int done = habits
        .where((FoggHabit habit) => service.isDoneToday(habit))
        .length;
    final List<Widget> widgets = <Widget>[
      AppFeatureCard(
        meta: '习惯',
        title: '今日打卡 $done / ${habits.length}',
        subtitle: '锚点之后，只做一个 2 分钟内的小动作',
      ),
      const SizedBox(height: AppSpacing.lg),
    ];
    for (final AnchorPeriod period in AnchorPeriod.values) {
      final List<FoggHabit> group = habits
          .where((FoggHabit habit) => habit.anchorPeriod == period)
          .toList(growable: false);
      if (group.isEmpty) continue;
      widgets.add(SectionHeader(title: period.label));
      widgets.add(const SizedBox(height: AppSpacing.sm));
      for (final FoggHabit habit in group) {
        widgets.add(_habitCard(context, habit));
      }
      widgets.add(const SizedBox(height: AppSpacing.sm));
    }
    return widgets;
  }

  List<Widget> _allWidgets(BuildContext context, List<FoggHabit> habits) {
    if (habits.isEmpty) return <Widget>[_emptyState(context)];
    final Map<String, List<FoggHabit>> groups = <String, List<FoggHabit>>{};
    for (final FoggHabit habit in habits) {
      final String key = habit.aspiration.trim().isEmpty
          ? '未写愿望'
          : habit.aspiration.trim();
      groups.putIfAbsent(key, () => <FoggHabit>[]).add(habit);
    }
    final List<Widget> widgets = <Widget>[
      SectionHeader(title: '全部习惯 · ${habits.length}'),
      const SizedBox(height: AppSpacing.sm),
    ];
    for (final MapEntry<String, List<FoggHabit>> group in groups.entries) {
      if (groups.length > 1) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 6),
            child: Text(
              '愿望：${group.key} · ${group.value.length} 个',
              style: context.texts.labelSmall,
            ),
          ),
        );
      }
      for (final FoggHabit habit in group.value) {
        widgets.add(_habitCard(context, habit, dimmed: !habit.isActive));
      }
    }
    return widgets;
  }

  List<Widget> _actionLineWidgets(
    BuildContext context,
    List<FoggHabit> activeHabits,
    List<FoggHabit> habits,
  ) {
    if (habits.isEmpty) {
      return <Widget>[
        const EmptyState(
          icon: Icons.show_chart_rounded,
          title: '还没有可诊断的习惯',
          description: '先创建一个微习惯，再来看它在行动线上的落点。',
        ),
      ];
    }
    final List<FoggHabit> pool =
        activeHabits.isNotEmpty ? activeHabits : habits;
    return <Widget>[
      HabitActionLineView(
        habit: pool.first,
        scrollable: false,
        onApplied: (HabitRecipeVersion version) =>
            _toast('已按推演生成 v${version.revision} 配方'),
      ),
    ];
  }

  List<Widget> _recipeWidgets(
    BuildContext context,
    List<HabitRecipeVersion> versions,
    List<FoggHabit> habits,
  ) {
    if (versions.isEmpty) {
      return <Widget>[
        const EmptyState(
          icon: Icons.history_rounded,
          title: '还没有配方版本',
          description: '创建或调整习惯后，每次变化都会留档，方便复盘对比。',
        ),
      ];
    }
    final List<HabitRecipeVersion> sorted = List<HabitRecipeVersion>.from(versions)
      ..sort((HabitRecipeVersion a, HabitRecipeVersion b) =>
          b.createdAt.compareTo(a.createdAt));
    final List<Widget> widgets = <Widget>[
      SectionHeader(title: '配方调整记录 · ${sorted.length}'),
      const SizedBox(height: AppSpacing.sm),
    ];
    for (final HabitRecipeVersion version in sorted) {
      String habitTitle = '已删除的习惯';
      FoggHabit? linkedHabit;
      for (final FoggHabit habit in habits) {
        if (habit.id == version.habitId) {
          habitTitle = habit.tinyBehavior;
          linkedHabit = habit;
          break;
        }
      }
      final FoggHabit? habit = linkedHabit;
      widgets.add(
        GestureDetector(
          onSecondaryTapUp: (TapUpDetails details) =>
              _openVersionMenu(context, version, details.globalPosition),
          onLongPressStart: (LongPressStartDetails details) =>
              _openVersionMenu(context, version, details.globalPosition),
          child: AppCard(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(AppSpacing.md),
            onTap: habit == null
                ? null
                : () => showHabitActionLineDialog(
                      context,
                      habit: habit,
                      compareVersion: version,
                    ),
            child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  AppChip(
                    label: 'v${version.revision}',
                    dense: true,
                    color: context.palette.accent,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      habitTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.texts.titleSmall,
                    ),
                  ),
                  if (habit != null) ...<Widget>[
                    const SizedBox(width: 4),
                    Icon(
                      Icons.show_chart_rounded,
                      size: 12,
                      color: context.palette.textTertiary,
                    ),
                  ],
                  const SizedBox(width: 6),
                  Text(
                    AppDate.monthDayWithWeekday(version.createdAt),
                    style: context.texts.labelSmall,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                '锚点：${version.anchorPrompt}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.texts.bodySmall,
              ),
              const SizedBox(height: 2),
              Text(
                '微行为：${version.tinyBehavior}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.texts.bodyMedium,
              ),
              if (version.note.isNotEmpty) ...<Widget>[
                const SizedBox(height: 4),
                Text(version.note, style: context.texts.labelSmall),
              ],
            ],
          ),
          ),
        ),
      );
    }
    return widgets;
  }

  Widget _emptyState(BuildContext context) {
    return EmptyState(
      icon: Icons.loop_outlined,
      title: '还没有微习惯',
      description: '从一个稳定锚点开始：晚饭后 → 打开书读 1 页。',
      action: AppPrimaryButton(
        label: '新建第一个微习惯',
        icon: Icons.add_rounded,
        onPressed: () => _createHabit(context),
      ),
    );
  }

  Widget _habitCard(BuildContext context, FoggHabit habit, {bool dimmed = false}) {
    final AppPalette palette = context.palette;
    final HabitService service = context.read<HabitService>();
    final bool done = service.isDoneToday(habit);
    final bool extra = service.isExtraToday(habit);
    final int streak = service.streak(habit);
    final List<bool> dots = service.dotPattern(habit);

    return Opacity(
      opacity: dimmed ? 0.55 : 1,
      child: GestureDetector(
        onSecondaryTapUp: (TapUpDetails details) => _openMenu(
          context,
          habit,
          globalPosition: details.globalPosition,
        ),
        onLongPressStart: (LongPressStartDetails details) => _openMenu(
          context,
          habit,
          globalPosition: details.globalPosition,
        ),
        child: AppCard(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(AppSpacing.md + 2),
          onTap: () => showHabitRecipeDialog(context, habit: habit),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                AppChip(
                  label: habit.anchorPeriod.label,
                  dense: true,
                  color: palette.accent,
                ),
                const SizedBox(width: 6),
                if (streak > 0)
                  Text(
                    '连续 $streak 天',
                    style: context.texts.labelSmall?.copyWith(
                      color: palette.textTertiary,
                    ),
                  ),
                if (extra) ...<Widget>[
                  const SizedBox(width: 6),
                  AppChip(
                    label: '超额',
                    dense: true,
                    filled: true,
                    color: palette.success,
                  ),
                ],
                const Spacer(),
                Builder(
                  builder: (BuildContext anchorContext) => AppIconButton(
                    icon: Icons.more_horiz_rounded,
                    iconSize: 15,
                    size: 24,
                    tooltip: '更多',
                    onPressed: () => _openMenu(anchorContext, habit),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(habit.anchorPrompt, style: context.texts.labelSmall),
            const SizedBox(height: 3),
            Text(
              habit.tinyBehavior,
              style: context.texts.bodyLarge?.copyWith(
                decoration: done ? TextDecoration.lineThrough : null,
                decorationColor: palette.textTertiary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '「在【${habit.anchorPrompt}】之后，我会【${habit.tinyBehavior}】，然后【${habit.celebration}】。」',
              style: context.texts.labelSmall?.copyWith(
                color: palette.textTertiary,
              ),
            ),
            if (habit.linkedCapabilityId != null) ...<Widget>[
              const SizedBox(height: 2),
              InkWell(
                onTap: () => context
                    .read<UiController>()
                    .openCapability(habit.linkedCapabilityId!),
                child: Text(
                  '服务能力：${context.read<CapabilityRepository>().pathLabel(habit.linkedCapabilityId!)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.labelSmall?.copyWith(
                    color: palette.accent,
                  ),
                ),
              ),
            ],
            if (habit.anchorHabitId != null) ...<Widget>[
              const SizedBox(height: 2),
              Text(
                '↳ 挂在「${_upstreamTiny(habit)}」之后',
                style: context.texts.labelSmall?.copyWith(
                  color: palette.textTertiary,
                ),
              ),
            ],
            if (_chainCount(habit) > 0) ...<Widget>[
              const SizedBox(height: 2),
              Text(
                '↳ 已挂 ${_chainCount(habit)} 个后续微习惯',
                style: context.texts.labelSmall?.copyWith(
                  color: palette.textTertiary,
                ),
              ),
            ],
            if (_missSummary(habit).isNotEmpty) ...<Widget>[
              const SizedBox(height: 2),
              Text(
                _missSummary(habit),
                style: context.texts.labelSmall?.copyWith(
                  color: palette.textTertiary,
                ),
              ),
            ],
            if (habit.aspiration.trim().isNotEmpty) ...<Widget>[
              const SizedBox(height: 2),
              Text('愿望：${habit.aspiration}', style: context.texts.labelSmall),
            ],
            const SizedBox(height: AppSpacing.sm + 2),
            Row(
              children: <Widget>[
                _dotPattern(context, dots),
                const Spacer(),
                Text(
                  done ? '今天已完成' : '点圆圈打卡',
                  style: context.texts.labelSmall,
                ),
                const SizedBox(width: 8),
                AppCheckCircle(
                  checked: done,
                  size: 26,
                  padding: 0,
                  onTap: () => _toggle(context, habit),
                ),
              ],
            ),
            if (done && !extra) ...<Widget>[
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerRight,
                child: AppGhostButton(
                  label: '今天顺势多做 · 记超额',
                  dense: true,
                  onPressed: () => _recordExtra(context, habit),
                ),
              ),
            ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _dotPattern(BuildContext context, List<bool> pattern) {
    final AppPalette palette = context.palette;
    return Row(
      children: <Widget>[
        for (int index = 0; index < pattern.length; index++) ...<Widget>[
          if (index > 0) const SizedBox(width: 3),
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              color: pattern[index]
                  ? palette.accent.withValues(alpha: 0.7)
                  : Colors.transparent,
              shape: BoxShape.circle,
              border: Border.all(
                color: pattern[index] ? Colors.transparent : palette.border,
                width: 0.8,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _toggle(BuildContext context, FoggHabit habit) async {
    final HabitService service = context.read<HabitService>();
    if (service.isDoneToday(habit)) {
      final bool confirmed = await confirmCancelHabitCheckIn(context);
      if (!confirmed || !context.mounted) return;
      await service.undoToday(habit);
      return;
    }
    await service.checkIn(habit);
    if (!mounted) return;
    _toast('已完成 · ${habit.celebration}');
  }

  Future<void> _recordExtra(BuildContext context, FoggHabit habit) async {
    await context.read<HabitService>().checkIn(habit, extra: true);
    if (!mounted) return;
    _toast('已记录超额（不会抬高明天的门槛）');
  }

  Future<void> _createHabit(BuildContext context) async {
    await showHabitRecipeDialog(context);
  }

  Future<void> _openMenu(
    BuildContext anchorContext,
    FoggHabit habit, {
    Offset? globalPosition,
  }) async {
    final AppPalette palette = anchorContext.palette;
    final RenderBox overlay =
        Overlay.of(anchorContext).context.findRenderObject()! as RenderBox;
    final RelativeRect position;
    if (globalPosition != null) {
      position = RelativeRect.fromLTRB(
        globalPosition.dx,
        globalPosition.dy,
        overlay.size.width - globalPosition.dx,
        overlay.size.height - globalPosition.dy,
      );
    } else {
      final RenderBox box = anchorContext.findRenderObject()! as RenderBox;
      position = RelativeRect.fromRect(
        Rect.fromPoints(
          box.localToGlobal(Offset.zero, ancestor: overlay),
          box.localToGlobal(
            box.size.bottomRight(Offset.zero),
            ancestor: overlay,
          ),
        ),
        Offset.zero & overlay.size,
      );
    }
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
          value: 'edit',
          height: 38,
          child: Text('调整配方', style: context.texts.bodyMedium),
        ),
        if (!context.read<HabitService>().isDoneToday(habit))
          PopupMenuItem<String>(
            value: 'miss',
            height: 38,
            child: Text('今天没做到（记录原因）', style: context.texts.bodyMedium),
          ),
        PopupMenuItem<String>(
          value: 'chainNext',
          height: 38,
          child: Text('挂下一个微习惯', style: context.texts.bodyMedium),
        ),
        PopupMenuItem<String>(
          value: 'scaleUp',
          height: 38,
          child: Text('加量（向上扩展）', style: context.texts.bodyMedium),
        ),
        PopupMenuItem<String>(
          value: 'diagnose',
          height: 38,
          child: Text('行动线诊断与推演', style: context.texts.bodyMedium),
        ),
        PopupMenuItem<String>(
          value: 'archive',
          height: 38,
          child: Text(
            '停用',
            style: context.texts.bodyMedium?.copyWith(color: palette.danger),
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          value: 'delete',
          height: 38,
          child: Text(
            '删除微习惯',
            style: context.texts.bodyMedium?.copyWith(color: palette.danger),
          ),
        ),
      ],
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'edit':
        await showHabitRecipeDialog(context, habit: habit);
      case 'miss':
        await _logMiss(habit);
      case 'chainNext':
        await showHabitRecipeDialog(
          context,
          initialAnchor: '${habit.tinyBehavior}之后',
          initialAnchorHabitId: habit.id,
        );
      case 'scaleUp':
        final HabitService service = context.read<HabitService>();
        await service.saveRecipe(
          habit.copyWith(
            tinyBehavior: _scaledUp(habit.tinyBehavior),
            motivationNote: '向上扩展：稳固后小幅加量',
          ),
          note: '稳定执行后加量（向上扩展）',
        );
        if (!mounted) return;
        _toast('已生成加量版配方，并留存版本记录');
      case 'diagnose':
        final HabitRecipeVersion? version =
            await showHabitActionLineDialog(context, habit: habit);
        if (!mounted || version == null) return;
        _toast('已按推演生成 v${version.revision} 配方');
      case 'archive':
        await context.read<FoggHabitRepository>().save(
              habit.copyWith(isActive: false),
            );
      case 'delete':
        await context.read<DeletionService>().deleteHabit(habit.id);
        if (!mounted) return;
        _toast('已删除「${habit.tinyBehavior}」及其打卡记录');
    }
  }

  Future<void> _openVersionMenu(
    BuildContext context,
    HabitRecipeVersion version,
    Offset globalPosition,
  ) async {
    final AppPalette palette = context.palette;
    final RenderBox overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final String? action = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        globalPosition.dx,
        globalPosition.dy,
        overlay.size.width - globalPosition.dx,
        overlay.size.height - globalPosition.dy,
      ),
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: BorderSide(color: palette.border),
      ),
      items: <PopupMenuEntry<String>>[
        PopupMenuItem<String>(
          value: 'delete',
          height: 38,
          child: Text(
            '删除该配方记录',
            style: context.texts.bodyMedium?.copyWith(color: palette.danger),
          ),
        ),
      ],
    );
    if (action != 'delete' || !mounted) return;
    await context.read<HabitRecipeVersionRepository>().softDelete(version.id);
    if (!mounted) return;
    _toast('已删除 v${version.revision} 配方记录');
  }

  /// 记录「今天没做到」的原因（P/A/M），并给出对应调整建议。
  Future<void> _logMiss(FoggHabit habit) async {
    final String? reason = await showAppSheet<String>(
      context,
      builder: (BuildContext sheetContext) => AppSheetContent(
        title: '今天为什么没做到？',
        actions: <Widget>[
          AppGhostButton(
            label: '取消',
            onPressed: () => Navigator.of(sheetContext).pop(),
          ),
        ],
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              '按 P → A → M 排查，不怪意志力。',
              style: sheetContext.texts.bodySmall,
            ),
            const SizedBox(height: AppSpacing.md),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                for (final (String, String) item in <(String, String)>[
                  ('prompt', 'P · 提示没来（锚点变了）'),
                  ('ability', 'A · 太难（行为变大了）'),
                  ('motivation', 'M · 不想做（状态低）'),
                ])
                  AppChip(
                    label: item.$2,
                    dense: true,
                    onTap: () => Navigator.of(sheetContext).pop(item.$1),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
    if (reason == null || !mounted) return;
    await context.read<HabitLogRepository>().logMiss(
      habit.id,
      context.read<HabitService>().todayKey,
      reason,
    );
    if (!mounted) return;
    _toast(
      switch (reason) {
        'ability' => '已记录：先把「${habit.tinyBehavior}」再缩小一点',
        'motivation' => '已记录：动机像天气，先保住锚点',
        _ => '已记录：先检查锚点「${habit.anchorPrompt}」是否还稳定',
      },
    );
  }

  /// 近 30 天「没做到」原因分布；无记录时为空串。
  String _missSummary(FoggHabit habit) {
    final Map<String, int> counts = context
        .watch<HabitLogRepository>()
        .missReasons(habit.id);
    final int total = counts.values.fold<int>(
      0,
      (int sum, int value) => sum + value,
    );
    if (total == 0) return '';
    return '未做到（30 天）：P ${counts['prompt']} · '
        'A ${counts['ability']} · M ${counts['motivation']}';
  }

  /// 向上扩展：稳固后小幅加量，仍保持可完成。
  String _scaledUp(String text) {
    final String base = text.trim();
    if (base.isEmpty) return '把微行为再做一遍';
    return '$base（再做一次，或延长 1 分钟）';
  }

  /// 链条上游：锚点来源习惯的微行为。
  String _upstreamTiny(FoggHabit habit) {
    final String? id = habit.anchorHabitId;
    if (id == null) return '';
    final FoggHabit? up = context.read<FoggHabitRepository>().byId(id);
    return up?.tinyBehavior ?? '已有习惯';
  }

  /// 链条下游：挂在本习惯之后的微习惯数量。
  int _chainCount(FoggHabit habit) {
    return context
        .read<FoggHabitRepository>()
        .all
        .where(
          (FoggHabit item) => item.anchorHabitId == habit.id && item.isActive,
        )
        .length;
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
        width: 300,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }
}