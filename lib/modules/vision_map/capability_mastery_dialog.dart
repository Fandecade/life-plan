import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../core/database/repositories.dart';
import '../../core/models/models.dart';
import '../../core/services/capability_mastery.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_sheet.dart';

const List<String> _masteryLabels = <String>[
  '未接触',
  '知道',
  '能复述',
  '能独立产出',
  '能迁移教学',
];

/// 掌握度弹窗：解释推导依据，允许手动修正或直接采用推导值。
Future<void> showCapabilityMasteryDialog(
  BuildContext context, {
  required Capability capability,
  required CapabilityMasteryService mastery,
}) {
  return showAppSheet<void>(
    context,
    builder: (BuildContext sheetContext) => _CapabilityMasteryDialog(
      capability: capability,
      mastery: mastery,
    ),
  );
}

class _CapabilityMasteryDialog extends StatefulWidget {
  const _CapabilityMasteryDialog({
    required this.capability,
    required this.mastery,
  });

  final Capability capability;
  final CapabilityMasteryService mastery;

  @override
  State<_CapabilityMasteryDialog> createState() =>
      _CapabilityMasteryDialogState();
}

class _CapabilityMasteryDialogState extends State<_CapabilityMasteryDialog> {
  late int _selected = widget.capability.mastery;
  late int _target = widget.capability.targetMastery;

  int get _derived => widget.mastery.derivedMastery(widget.capability);

  int get _effective => widget.mastery.effectiveMastery(widget.capability);

  Future<void> _save({required String source, required int value}) async {
    final CapabilityRepository repo = context.read<CapabilityRepository>();
    final Capability latest =
        repo.byId(widget.capability.id) ?? widget.capability;
    await repo.save(
      latest.copyWith(
        mastery: value,
        targetMastery: _target,
        masterySource: source,
      ),
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = context.palette;
    final List<String> evidence = widget.mastery.evidenceOf(widget.capability);

    return AppSheetContent(
      title: '掌握度',
      subtitle: widget.capability.title,
      heightFactor: 0.78,
      maxWidth: 560,
      scrollable: true,
      actions: <Widget>[
        AppGhostButton(
          label: '取消',
          onPressed: () => Navigator.of(context).pop(),
        ),
        AppGhostButton(
          label: '采用推导值',
          onPressed: () => _save(source: 'derived', value: _derived),
        ),
        AppPrimaryButton(
          label: '保存',
          onPressed: () => _save(source: 'manual', value: _selected),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            '掌握度由证据推导，手动值只作修正。下调会保留你的判断，'
            '但也意味着能力进度会按手动值计算。',
            style: context.texts.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: <Widget>[
              AppChip(
                label: '推导 $_derived / 4',
                dense: true,
                color: palette.accent,
              ),
              const SizedBox(width: 6),
              AppChip(label: '当前有效 $_effective / 4', dense: true),
              const SizedBox(width: 6),
              AppChip(
                label: widget.capability.masterySource == 'derived'
                    ? '来源：推导'
                    : '来源：手动',
                dense: true,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Text('推导依据', style: context.texts.labelMedium),
          const SizedBox(height: 4),
          if (evidence.isEmpty)
            Text(
              '暂无证据。完成行动、添加成果或达成阶段成果后会自动推导。',
              style: context.texts.bodySmall,
            )
          else
            for (final String item in evidence)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Row(
                  children: <Widget>[
                    Icon(
                      Icons.check_circle_outline_rounded,
                      size: 14,
                      color: palette.accent,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(item, style: context.texts.bodySmall),
                    ),
                  ],
                ),
              ),
          const SizedBox(height: AppSpacing.lg),
          Text('手动掌握度', style: context.texts.labelMedium),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (int value = 0; value <= CapabilityMasteryService.maxMastery; value++)
                AppChip(
                  label: '$value ${_masteryLabels[value]}',
                  dense: true,
                  filled: _selected == value,
                  color: palette.accent,
                  onTap: () => setState(() => _selected = value),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          Text('目标掌握度', style: context.texts.labelMedium),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              for (int value = 0; value <= CapabilityMasteryService.maxMastery; value++)
                AppChip(
                  label: '$value ${_masteryLabels[value]}',
                  dense: true,
                  filled: _target == value,
                  color: palette.accent,
                  onTap: () => setState(() => _target = value),
                ),
            ],
          ),
        ],
      ),
    );
  }
}