import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_colors.dart';
import '../../core/ai/ai_settings_controller.dart';
import '../../core/state/ui_controller.dart';
import 'mobile_bottom_nav.dart';

/// 全局 AI 浮窗球：可拖动、松手磁吸最近的一条边（另一轴保持自由）、长按隐藏。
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
  bool _snapping = false;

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
    // 手机端底部是悬浮导航，浮球必须停在底栏上沿之上，否则会被遮住点不到。
    final double keepOutBottom = desktop
        ? _edge
        : _edge +
              MobileBottomNav.reservedHeight +
              MediaQuery.viewPaddingOf(context).bottom;
    final double maxY = (screen.height - _size - keepOutBottom).clamp(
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
    // 拖动中即时跟手；松手磁吸与初始定位走 180ms 动画。
    final bool animating = _x == null || _snapping;

    return AnimatedPositioned(
      duration: animating
          ? const Duration(milliseconds: 180)
          : Duration.zero,
      curve: Curves.easeOutCubic,
      left: x,
      top: y,
      child: GestureDetector(
        onTap: ui.openAi,
        onLongPress: () async {
          await ai.setFloatingButton(false);
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('已隐藏 AI 浮球，可在「设置 → AI 助手」重新开启'),
              behavior: SnackBarBehavior.floating,
              duration: Duration(seconds: 3),
            ),
          );
        },
        onPanStart: (DragStartDetails details) {
          setState(() => _snapping = false);
        },
        onPanUpdate: (DragUpdateDetails details) {
          setState(() {
            _x = (details.globalPosition.dx - _size / 2).clamp(_edge, maxX);
            _y = (details.globalPosition.dy - _size / 2).clamp(_edge, maxY);
          });
        },
        onPanEnd: (DragEndDetails details) async {
          final double? localX = _x;
          final double? localY = _y;
          if (localX == null || localY == null) return;

          final double right = maxX;
          final double bottom = maxY;
          final double distanceX = math.min(localX - _edge, right - localX);
          final double distanceY = math.min(localY - _edge, bottom - localY);

          final double snappedX;
          final double snappedY;
          if (distanceX <= distanceY) {
            snappedX = (localX + _size / 2) < screen.width / 2
                ? _edge
                : right;
            snappedY = localY;
          } else {
            snappedX = localX;
            snappedY = (localY + _size / 2) < screen.height / 2
                ? _edge
                : bottom;
          }

          setState(() {
            _snapping = true;
            _x = snappedX;
            _y = snappedY;
          });
          await ai.saveFloatingPosition(
            snappedX / (screen.width - _size),
            snappedY / (screen.height - _size),
          );
          if (!mounted) return;
          setState(() {
            _x = null;
            _y = null;
            _snapping = false;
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