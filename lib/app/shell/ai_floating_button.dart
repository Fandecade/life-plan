import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_colors.dart';
import '../../core/ai/ai_settings_controller.dart';
import '../../core/state/ui_controller.dart';

/// 全局 AI 浮窗球：点开右侧/底部 AI 面板；设置里可关闭，面板打开时自动隐藏。
class AiFloatingButton extends StatelessWidget {
  const AiFloatingButton({super.key});

  @override
  Widget build(BuildContext context) {
    final AiSettingsController ai = context.watch<AiSettingsController>();
    final UiController ui = context.watch<UiController>();
    if (!ai.floatingButtonEnabled || ui.aiOpen) {
      return const SizedBox.shrink();
    }
    final bool desktop = MediaQuery.sizeOf(context).width >= 900;
    final AppPalette palette = context.palette;
    return Positioned(
      right: desktop ? 24 : 16,
      bottom: desktop ? 24 : 96,
      child: Material(
        key: const ValueKey<String>('ai-floating-button'),
        color: palette.accent,
        elevation: 6,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: ui.openAi,
          child: const SizedBox(
            width: 52,
            height: 52,
            child: Icon(
              Icons.auto_awesome_rounded,
              size: 22,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}