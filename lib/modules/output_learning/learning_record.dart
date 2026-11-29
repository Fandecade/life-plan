import 'dart:convert';

import '../../core/models/models.dart';

/// 单个学习步骤的可展示记录。
class LearningStepRecord {
  const LearningStepRecord({
    required this.title,
    this.output = '',
    this.stepType,
    this.outputType,
  });

  final String title;
  final String output;
  final LearningStepType? stepType;
  final LearningOutputType? outputType;

  bool get isFilled => output.trim().isNotEmpty;
}

/// 一次学习会话的展示视图：由计划与步骤输出组装。
class LearningRecord {
  const LearningRecord({
    this.title = '',
    this.steps = const <LearningStepRecord>[],
    this.blockers = '',
    this.link = '',
    this.scenario = LearningScenario.course,
  });

  final String title;
  final List<LearningStepRecord> steps;
  final String blockers;
  final String link;
  final LearningScenario scenario;

  int get totalSteps => steps.length;

  int get filledSteps =>
      steps.where((LearningStepRecord step) => step.isFilled).length;

  bool get hasContent =>
      filledSteps > 0 || blockers.trim().isNotEmpty || link.trim().isNotEmpty;

  /// `●●○○ 2/4` 形式的步骤进度；未指定当前位置时按已填步数。
  String progressLabel({int? currentIndex}) {
    final int total = totalSteps;
    if (total == 0) return '○ 0/0';
    final int current = (currentIndex ?? filledSteps).clamp(0, total);
    final String dots = List<String>.generate(
      total,
      (int index) => index < current ? '●' : '○',
    ).join();
    return '$dots $current/$total';
  }

  /// 成果摘要：取第一个有内容的步骤，截断 60 字。
  String summary() {
    for (final LearningStepRecord step in steps) {
      final String text = step.output.trim().replaceAll('\n', ' ');
      if (text.isEmpty) continue;
      return text.length > 60 ? '${text.substring(0, 60)}…' : text;
    }
    final String blocker = blockers.trim();
    return blocker.isEmpty ? '（未填写摘要）' : blocker;
  }
}

/// 由会话与学习计划构造展示记录。
LearningRecord learningRecordOf({
  required LearningSession session,
  LearningPlan? plan,
  String fallbackTitle = '',
}) {
  if (plan == null || plan.phases.isEmpty) {
    final String title = fallbackTitle.trim().isNotEmpty
        ? fallbackTitle.trim()
        : session.title.trim();
    return LearningRecord(title: title);
  }

  final List<Map<String, dynamic>> entries = _decodeEntries(
    session.stepOutputsJson,
  );
  final List<LearningStepRecord> steps = <LearningStepRecord>[
    for (final LearningPhase phase in plan.phases)
      for (final LearningStep step in phase.steps)
        LearningStepRecord(
          title: step.title,
          output: '${_find(entries, step.id)?['output'] ?? ''}',
          stepType: step.stepType,
          outputType: step.outputType,
        ),
  ];
  return LearningRecord(
    title: plan.title,
    steps: steps,
    blockers: _firstFilled(entries, 'blockers'),
    link: _firstFilled(entries, 'link'),
    scenario: plan.scenario,
  );
}

List<Map<String, dynamic>> _decodeEntries(String raw) {
  try {
    final Object? decoded = jsonDecode(raw);
    if (decoded is! List) return <Map<String, dynamic>>[];
    return decoded
        .whereType<Map>()
        .map((Map item) => item.cast<String, dynamic>())
        .toList(growable: false);
  } catch (_) {
    return <Map<String, dynamic>>[];
  }
}

Map<String, dynamic>? _find(List<Map<String, dynamic>> entries, String stepId) {
  for (final Map<String, dynamic> entry in entries) {
    if (entry['stepId'] == stepId) return entry;
  }
  return null;
}

String _firstFilled(List<Map<String, dynamic>> entries, String key) {
  for (final Map<String, dynamic> entry in entries) {
    final String value = '${entry[key] ?? ''}'.trim();
    if (value.isNotEmpty) return value;
  }
  return '';
}