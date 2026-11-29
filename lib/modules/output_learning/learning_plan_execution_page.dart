import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../core/database/repositories.dart';
import '../../core/models/models.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/state_views.dart';

/// 逐步执行学习计划：完成本步只记录输出，不评分；阶段完成后回到计划页。
class LearningPlanExecutionPage extends StatefulWidget {
  const LearningPlanExecutionPage({
    super.key,
    required this.planId,
    required this.phaseId,
    required this.sessionId,
  });

  final String planId;
  final String phaseId;
  final String sessionId;

  @override
  State<LearningPlanExecutionPage> createState() =>
      _LearningPlanExecutionPageState();
}

class _LearningPlanExecutionPageState extends State<LearningPlanExecutionPage> {
  final TextEditingController _output = TextEditingController();
  final TextEditingController _blockers = TextEditingController();
  final TextEditingController _link = TextEditingController();
  String? _stepId;

  LearningSessionRepository? _sessions;
  Timer? _ticker;
  bool _timing = false;
  int _savedSeconds = 0;
  int _carrySeconds = 0;
  bool _elapsedLoaded = false;

  /// 本次学习累计秒数（已落库 + 待落库）。
  int get _totalSeconds => _savedSeconds + _carrySeconds;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sessions = context.read<LearningSessionRepository>();
    if (_elapsedLoaded) return;
    final LearningSession? session = _sessions?.byId(widget.sessionId);
    if (session == null) return;
    _savedSeconds = session.elapsedSeconds;
    _elapsedLoaded = true;
  }

  @override
  void dispose() {
    _flushElapsed();
    _output.dispose();
    _blockers.dispose();
    _link.dispose();
    super.dispose();
  }

  void _toggleTiming() {
    if (_timing) {
      _pauseTiming();
    } else {
      _startTiming();
    }
  }

  void _startTiming() {
    _ticker?.cancel();
    setState(() => _timing = true);
    _ticker = Timer.periodic(const Duration(seconds: 1), (Timer timer) {
      if (mounted) setState(() => _carrySeconds++);
    });
  }

  Future<void> _pauseTiming() async {
    if (!_timing) return;
    _stopTicker();
    setState(() => _timing = false);
    await _persistElapsed();
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  Future<void> _persistElapsed() async {
    if (_carrySeconds <= 0) return;
    final LearningSession? session = _sessions?.byId(widget.sessionId);
    if (session == null) return;
    final int total = session.elapsedSeconds + _carrySeconds;
    _savedSeconds = total;
    _carrySeconds = 0;
    await _sessions!.put(session.copyWith(elapsedSeconds: total));
  }

  /// 离开页面或完成步骤时结算未落库的计时。
  void _flushElapsed() {
    _stopTicker();
    _timing = false;
    if (_carrySeconds <= 0) return;
    final LearningSession? session = _sessions?.byId(widget.sessionId);
    if (session == null) return;
    final int total = session.elapsedSeconds + _carrySeconds;
    _savedSeconds = total;
    _carrySeconds = 0;
    _sessions!.put(session.copyWith(elapsedSeconds: total));
  }

  String _clock(int seconds) {
    final int value = seconds < 0 ? 0 : seconds;
    final int hours = value ~/ 3600;
    final int minutes = (value % 3600) ~/ 60;
    final int rest = value % 60;
    if (hours > 0) {
      return '${hours.toString()}:${minutes.toString().padLeft(2, '0')}:${rest.toString().padLeft(2, '0')}';
    }
    return '${minutes.toString().padLeft(2, '0')}:${rest.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = context.palette;
    final LearningPlan? plan = context.watch<LearningPlanRepository>().byId(
      widget.planId,
    );
    final LearningSession? session = context
        .watch<LearningSessionRepository>()
        .byId(widget.sessionId);
    final LearningPhase? phase = plan?.phases.firstWhereOrNull(
      (LearningPhase item) => item.id == widget.phaseId,
    );

    if (plan == null || session == null || phase == null) {
      return Scaffold(
        backgroundColor: palette.background,
        appBar: AppBar(backgroundColor: Colors.transparent),
        body: const EmptyState(
          icon: Icons.route_outlined,
          title: '计划或会话不存在',
          description: '返回学习计划重新开始。',
        ),
      );
    }

    if (phase.steps.isEmpty) {
      return Scaffold(
        backgroundColor: palette.background,
        appBar: AppBar(backgroundColor: Colors.transparent),
        body: const EmptyState(
          icon: Icons.checklist_rounded,
          title: '这个阶段还没有步骤',
          description: '回到计划页添加步骤后再开始。',
        ),
      );
    }

    final LearningStep current = _currentStep(phase, session);
    if (_stepId != current.id) {
      _stepId = current.id;
      final String stepId = current.id;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadStep(session, stepId);
      });
    }
    final int total = phase.steps.length;
    final int done = phase.steps
        .where((LearningStep step) => step.status == LearningStepStatus.done)
        .length;
    final int phaseIndex = plan.phases.indexWhere(
      (LearningPhase item) => item.id == phase.id,
    );

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          '阶段 ${phaseIndex + 1} · ${phase.title}',
          style: context.texts.titleMedium,
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: <Widget>[
          Row(
            children: <Widget>[
              Text('第 ${done + 1} / $total 步', style: context.texts.labelSmall),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(AppRadius.pill),
                  child: LinearProgressIndicator(
                    minHeight: 6,
                    value: total == 0 ? 0 : done / total,
                    backgroundColor: palette.surfaceMuted,
                    valueColor: AlwaysStoppedAnimation<Color>(palette.accent),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              AppChip(
                label: _timing
                    ? '${_clock(_totalSeconds)} · 暂停'
                    : (_totalSeconds > 0
                          ? '${_clock(_totalSeconds)} · 继续'
                          : '开始计时'),
                icon: _timing ? Icons.pause_rounded : Icons.timer_outlined,
                dense: true,
                filled: _timing,
                color: _timing ? palette.accent : palette.textSecondary,
                onTap: _toggleTiming,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(current.title, style: context.texts.titleLarge),
                const SizedBox(height: 6),
                Row(
                  children: <Widget>[
                    AppChip(
                      label: current.stepType.label,
                      dense: true,
                      color: palette.accent,
                    ),
                    if (current.outputType != null) ...<Widget>[
                      const SizedBox(width: 6),
                      AppChip(
                        label: current.outputType!.label,
                        dense: true,
                        color: palette.accent,
                      ),
                    ],
                  ],
                ),
                if (current.processGoal.trim().isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    '过程目标：${current.processGoal}',
                    style: context.texts.labelSmall,
                  ),
                ],
                if (current.purpose.trim().isNotEmpty) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(current.purpose, style: context.texts.bodyMedium),
                ],
                if (current.actions.isNotEmpty) ...<Widget>[
                  const SizedBox(height: AppSpacing.md),
                  Text('具体操作', style: context.texts.labelSmall),
                  const SizedBox(height: 4),
                  for (int index = 0; index < current.actions.length; index++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text(
                        '${index + 1}. ${current.actions[index]}',
                        style: context.texts.bodySmall,
                      ),
                    ),
                ],
                if (current.outputPrompt.trim().isNotEmpty) ...<Widget>[
                  const SizedBox(height: AppSpacing.md),
                  Text('本步骤输出', style: context.texts.labelSmall),
                  const SizedBox(height: 4),
                  Text(
                    current.outputPrompt,
                    style: context.texts.bodyMedium?.copyWith(
                      color: palette.accent,
                    ),
                  ),
                ],
                if (current.completionCriteria.trim().isNotEmpty) ...<Widget>[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    '完成标准：${current.completionCriteria}',
                    style: context.texts.labelSmall,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Text('我的输出', style: context.texts.labelSmall),
          const SizedBox(height: 4),
          AppTextField(
            controller: _output,
            minLines: 4,
            maxLines: 8,
            hintText: '独立写下这一步的输出；可稍后再补充。',
          ),
          const SizedBox(height: AppSpacing.sm),
          Text('卡点（可选）', style: context.texts.labelSmall),
          const SizedBox(height: 4),
          AppTextField(
            controller: _blockers,
            dense: true,
            hintText: '哪里卡住了、还缺什么前置知识',
          ),
          const SizedBox(height: AppSpacing.sm),
          Text('成果链接（可选）', style: context.texts.labelSmall),
          const SizedBox(height: 4),
          AppTextField(
            controller: _link,
            dense: true,
            hintText: '笔记 / GitHub / 文档链接',
          ),
          const SizedBox(height: AppSpacing.lg),
          Row(
            children: <Widget>[
              AppGhostButton(
                label: '保存进度',
                dense: true,
                onPressed: () => _saveProgress(session, current),
              ),
              const Spacer(),
              AppPrimaryButton(
                label: done + 1 >= total ? '完成本阶段' : '完成本步，进入下一步',
                onPressed: () => _complete(plan, phase, session, current),
              ),
            ],
          ),
        ],
      ),
    );
  }

  LearningStep _currentStep(LearningPhase phase, LearningSession session) {
    for (final LearningStep step in phase.steps) {
      if (step.id == session.stepId && step.status != LearningStepStatus.done) {
        return step;
      }
    }
    return phase.steps.firstWhere(
      (LearningStep step) => step.status != LearningStepStatus.done,
      orElse: () => phase.steps.last,
    );
  }

  void _loadStep(LearningSession session, String stepId) {
    final Map<String, dynamic>? item = _outputs(
      session,
    ).firstWhereOrNull((Map<String, dynamic> item) => item['stepId'] == stepId);
    _output.text = '${item?['output'] ?? ''}';
    _blockers.text = '${item?['blockers'] ?? ''}';
    _link.text = '${item?['link'] ?? ''}';
  }

  List<Map<String, dynamic>> _outputs(LearningSession session) {
    try {
      final Object? decoded = jsonDecode(session.stepOutputsJson);
      if (decoded is! List) return <Map<String, dynamic>>[];
      return decoded
          .whereType<Map>()
          .map((Map item) => item.cast<String, dynamic>())
          .toList();
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  Map<String, dynamic> _entry(LearningStep step) => <String, dynamic>{
    'stepId': step.id,
    'output': _output.text.trim(),
    'blockers': _blockers.text.trim(),
    'link': _link.text.trim(),
    'completedAt': DateTime.now().toIso8601String(),
  };

  Future<void> _saveProgress(LearningSession session, LearningStep step) async {
    final List<Map<String, dynamic>> outputs = _outputs(session)
      ..removeWhere((Map<String, dynamic> item) => item['stepId'] == step.id);
    outputs.add(_entry(step));
    await context.read<LearningSessionRepository>().put(
      session.copyWith(stepOutputsJson: jsonEncode(outputs)),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('已保存本步进度'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ),
    );
  }

  Future<void> _complete(
    LearningPlan plan,
    LearningPhase phase,
    LearningSession session,
    LearningStep step,
  ) async {
    final List<Map<String, dynamic>> outputs = _outputs(session)
      ..removeWhere((Map<String, dynamic> item) => item['stepId'] == step.id);
    outputs.add(_entry(step));

    final List<LearningStep> steps = phase.steps
        .map(
          (LearningStep item) => item.id == step.id
              ? item.copyWith(status: LearningStepStatus.done)
              : item,
        )
        .toList(growable: false);
    final List<LearningPhase> phases = plan.phases
        .map(
          (LearningPhase item) =>
              item.id == phase.id ? phase.copyWith(steps: steps) : item,
        )
        .toList(growable: false);
    final bool allDone = phases.every(
      (LearningPhase item) =>
          item.steps.isNotEmpty &&
          item.steps.every(
            (LearningStep step) => step.status == LearningStepStatus.done,
          ),
    );
    final LearningStep? next = steps.firstWhereOrNull(
      (LearningStep item) => item.status != LearningStepStatus.done,
    );
    final bool phaseDone = next == null;
    _SelfCheckResult? closure;
    if (allDone) {
      closure = await _showSelfCheck();
      if (closure == null) return;
    }
    final bool finishSession = allDone ? closure?.result == 'pass' : phaseDone;

    final int elapsedSeconds = _totalSeconds;
    final LearningSession nextSession = session.copyWith(
      phaseId: phase.id,
      stepId: next?.id ?? step.id,
      stepOutputsJson: jsonEncode(outputs),
      closureJson: closure == null
          ? session.closureJson
          : jsonEncode(closure.toJson()),
      elapsedSeconds: elapsedSeconds,
      isFinished: finishSession,
      completedAt: finishSession ? DateTime.now() : null,
      clearCompletedAt: !finishSession,
    );
    _stopTicker();
    _timing = false;
    _carrySeconds = 0;
    _savedSeconds = elapsedSeconds;
    await context.read<LearningSessionRepository>().put(nextSession);
    await context.read<LearningPlanRepository>().put(
      plan.copyWith(
        phases: phases,
        status: allDone && finishSession
            ? LearningPlanStatus.completed
            : LearningPlanStatus.inProgress,
      ),
    );
    if (!mounted) return;
    if (allDone && !finishSession) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('已记录自检结果，可稍后重试'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      setState(() => _stepId = null);
      return;
    }
    if (allDone && finishSession) {
      await _createReviews(nextSession.id, nextSession.actionItemId);
      await _closeBoundTask(plan);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('已完成，已生成 1/3/7/15/30 天复习提醒'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
    if (phaseDone) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _stepId = null);
  }

  /// 计划闭环通过后回写绑定任务：简短/项目档直接完成，完整档进入待巩固。
  Future<void> _closeBoundTask(LearningPlan plan) async {
    final String? taskId = plan.taskId;
    if (taskId == null || taskId.isEmpty) return;
    final ActionItemRepository actions = context.read<ActionItemRepository>();
    final ActionItem? task = actions.byId(taskId);
    if (task == null || task.isCompleted) return;
    final bool completeNow =
        plan.closureMode == LearningClosureMode.quick ||
        plan.scenario == LearningScenario.project;
    await actions.setStatus(
      taskId,
      completeNow ? ActionItemStatus.completed : ActionItemStatus.consolidating,
    );
  }

  Future<void> _createReviews(String sessionId, String actionItemId) async {
    await context.read<LearningReviewRepository>().scheduleIntervals(
      sessionId: sessionId,
      actionItemId: actionItemId,
    );
  }

  Future<_SelfCheckResult?> _showSelfCheck() {
    String result = 'pass';
    String errorType = '';
    return showAppSheet<_SelfCheckResult>(
      context,
      builder: (BuildContext sheetContext) => StatefulBuilder(
        builder: (BuildContext context, StateSetter setLocal) {
          Widget chip(String label, bool selected, VoidCallback onTap) {
            return Padding(
              padding: const EdgeInsets.only(right: 6, bottom: 6),
              child: AppChip(
                label: label,
                dense: true,
                filled: selected,
                color: sheetContext.palette.accent,
                onTap: onTap,
              ),
            );
          }

          return AppSheetContent(
            title: '闭环自检',
            heightFactor: 0.72,
            maxWidth: 560,
            actions: <Widget>[
              AppGhostButton(
                label: '取消',
                onPressed: () => Navigator.of(sheetContext).pop(),
              ),
              AppPrimaryButton(
                label: '保存自检',
                onPressed: () => Navigator.of(
                  sheetContext,
                ).pop(_SelfCheckResult(result: result, errorType: errorType)),
              ),
            ],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('这次输出是否能独立讲清 / 复现？', style: context.texts.titleMedium),
                const SizedBox(height: 8),
                Wrap(
                  children: <Widget>[
                    chip('通过', result == 'pass', () {
                      setLocal(() => result = 'pass');
                    }),
                    chip('卡住', result == 'blocked', () {
                      setLocal(() => result = 'blocked');
                    }),
                    chip('暂未完成', result == 'later', () {
                      setLocal(() => result = 'later');
                    }),
                  ],
                ),
                if (result != 'pass') ...<Widget>[
                  const SizedBox(height: 10),
                  Text('错因（可选）', style: context.texts.labelSmall),
                  const SizedBox(height: 4),
                  Wrap(
                    children: <Widget>[
                      for (final String item in <String>['概念不清', '粗心', '逻辑断层'])
                        chip(item, errorType == item, () {
                          setLocal(
                            () => errorType = errorType == item ? '' : item,
                          );
                        }),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '建议：记录「问题 / 我的输出 / 标准理解 + 错因」，回源补漏后再做一次输出。',
                    style: context.texts.labelSmall,
                  ),
                ] else ...<Widget>[
                  const SizedBox(height: 10),
                  Text(
                    '通过后生成 1/3/7/15/30 天复习提醒（仅提醒，不存题目/答案）。',
                    style: context.texts.labelSmall,
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  }

class _SelfCheckResult {
  const _SelfCheckResult({required this.result, required this.errorType});

  final String result;
  final String errorType;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'result': result,
    'errorType': errorType,
  };
}

extension _FirstOrNull<T> on Iterable<T> {
  T? firstWhereOrNull(bool Function(T item) test) {
    for (final T item in this) {
      if (test(item)) return item;
    }
    return null;
  }
}
