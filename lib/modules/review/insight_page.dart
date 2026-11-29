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

/// 规律卡列表：复盘沉淀的「当…用…」规律，可搜索、验证、推翻与删除。
class InsightPage extends StatefulWidget {
  const InsightPage({super.key});

  @override
  State<InsightPage> createState() => _InsightPageState();
}

class _InsightPageState extends State<InsightPage> {
  final TextEditingController _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  List<Insight> _filtered(List<Insight> all) {
    final String query = _query.text.trim();
    if (query.isEmpty) return all;
    return all
        .where(
          (Insight item) =>
              item.sentence.contains(query) || item.boundary.contains(query),
        )
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final List<Insight> all = context.watch<InsightRepository>().all.toList()
      ..sort((Insight a, Insight b) => b.createdAt.compareTo(a.createdAt));
    final List<Insight> items = _filtered(all);
    return Scaffold(
      appBar: AppBar(title: const Text('规律卡')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: <Widget>[
          AppTextField(
            controller: _query,
            dense: true,
            hintText: '搜索情境 / 做法 / 边界',
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: AppSpacing.md),
          if (items.isEmpty)
            const EmptyState(
              icon: Icons.auto_awesome_outlined,
              title: '还没有规律卡',
              description: '周复盘里写「当…用…」，就能存成可检索的规律。',
            )
          else
            for (final Insight item in items) ...<Widget>[
              _card(context, item),
              const SizedBox(height: AppSpacing.sm),
            ],
        ],
      ),
    );
  }

  Widget _card(BuildContext context, Insight item) {
    final AppPalette palette = context.palette;
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(item.sentence, style: context.texts.bodyLarge),
          if (item.boundary.isNotEmpty) ...<Widget>[
            const SizedBox(height: 4),
            Text('边界：${item.boundary}', style: context.texts.bodySmall),
          ],
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              AppChip(
                label: '${item.source.label}复盘 ${item.periodKey}',
                dense: true,
              ),
              AppChip(label: '验证 ${item.verifiedCount}', dense: true),
              AppChip(label: '推翻 ${item.refutedCount}', dense: true),
              AppGhostButton(
                label: '验证',
                dense: true,
                onPressed: () => _verify(item, refuted: false),
              ),
              AppGhostButton(
                label: '推翻',
                dense: true,
                onPressed: () => _verify(item, refuted: true),
              ),
              AppGhostButton(
                label: '删除',
                dense: true,
                tone: palette.danger,
                onPressed: () => _delete(item),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _verify(Insight item, {required bool refuted}) async {
    await context.read<InsightRepository>().markVerified(
      item.id,
      refuted: refuted,
    );
  }

  Future<void> _delete(Insight item) async {
    final bool? confirmed = await showAppSheet<bool>(
      context,
      builder: (BuildContext sheetContext) => AppSheetContent(
        title: '删除规律卡？',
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
          item.sentence,
          style: sheetContext.texts.bodyMedium,
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    await context.read<InsightRepository>().softDelete(item.id);
  }
}