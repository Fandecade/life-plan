import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_colors.dart';
import '../../core/ai/ai_settings_controller.dart';
import '../../core/state/ui_controller.dart';

/// 全局 AI 浮窗球：可拖动并记忆位置；点开右侧/底部 AI 面板，设置可关闭。
class AiFloatingButton extends StatefulWidget {
  const AiFloatingButton({super.key});

  @override
  State<AiFloatingButton> createState() => _AiFloatingButtonState();
}

class _AiFloatingButtonState extends State<AiFloatingButton> {
  static const double _size = 52;
  static const double _edge = 12;

  double? _x;
  double? _y;

  @override
  Widget build(BuildContext context) {
    final AiSettingsController ai = context.watch<AiSettingsController>();
    final UiController ui = context.watch<UiController>();
    if (!ai.floatingButtonEnabled || ui.aiOpen) {
      return const SizedBox.shrink();
    }

    final bool desktop = MediaQuery.sizeOf(context).width >= 900;
    final Size screen = MediaQuery.sizeOf(context);
    final double defaultX = screen.width - _size - (desktop ? 24 : 16);
    final double defaultY = screen.height - _size - (desktop ? 24 : 96);
    final double maxX = (screen.width - _size - _edge).clamp(_edge, screen.width);
    final double maxY = (screen.height - _size - _edge).clamp(
      _edge,
      screen.height,
    );

    double resolve(double? local, double? ratio, double fallback, double extent) {
      if (local != null) return local;
      if (ratio == null) return fallback;
      return ratio * (extent - _size);
    }

    final double x = resolve(_x, ai.floatingX, defaultX, screen.width).clamp(
      _edge,
      maxX,
    );
    final double y = resolve(_y, ai.floatingY, defaultY, screen.height).clamp(
      _edge,
      maxY,
    );
    final AppPalette palette = context.palette;

    return Positioned(
      left: x,
      top: y,
      child: GestureDetector(
        onTap: ui.openAi,
        onPanUpdate: (DragUpdateDetails details) {
          setState(() {
            _x = (details.globalPosition.dx - _size / 2).clamp(_edge, maxX);
            _y = (details.globalPosition.dy - _size / 2).clamp(_edge, maxY);
          });
        },
        onPanEnd: (DragEndDetails details) async {
          if (_x == null || _y == null) return;
          await ai.saveFloatingPosition(
            _x! / (screen.width - _size),
            _y! / (screen.height - _size),
          );
          if (!mounted) return;
          setState(() {
            _x = null;
            _y = null;
          });
        },
        child: Material(
          key: const ValueKey<String>('ai-floating-button'),
          color: palette.accent,
          elevation: 6,
          shape: const CircleBorder(),
          child: const SizedBox(
            width: _size,
            height: _size,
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