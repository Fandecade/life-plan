import 'package:flutter/material.dart';

import '../../core/models/models.dart';
import '../../core/utils/date_utils.dart';

/// 学习场景的类型色，与导图/时间盒的低饱和风格保持一致。
class LearningVisuals {
  const LearningVisuals._();

  static const Map<LearningScenario, Color> _tones =
      <LearningScenario, Color>{
        LearningScenario.course: Color(0xFF5C7290),
        LearningScenario.project: Color(0xFF9A795C),
        LearningScenario.language: Color(0xFF8A6E86),
        LearningScenario.humanities: Color(0xFF6B7F62),
      };

  static Color toneOf(LearningScenario scenario) =>
      _tones[scenario] ?? const Color(0xFF5C7290);
}

/// 复习状态：逾期 / 今天 / N 天后。
String reviewDueLabel(LearningReview review, {DateTime? now}) {
  final DateTime today = AppDate.startOfDay(now ?? DateTime.now());
  final DateTime due = AppDate.startOfDay(review.dueDate);
  final int days = due.difference(today).inDays;
  if (days < 0) return '逾期 ${-days} 天';
  if (days == 0) return '今天该复习';
  return '$days 天后复习';
}
