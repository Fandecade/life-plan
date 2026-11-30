import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../core/models/models.dart';
import '../../core/widgets/app_button.dart';

import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/app_text_field.dart';

/// 选择器返回该值时表示「不挂载，保留为临时行动」。
const String noneCapabilityValue = '__none__';

/// 可搜索的能力树选择器：用缩进展示层级与完整路径，避免平铺菜单在深树里失焦。
Future<String?> showCapabilityPicker(
  BuildContext context, {
  required List<Capability> capabilities,
  String? selectedId,
}) {
  return showAppSheet<String>(
    context,
    builder: (BuildContext sheetContext) => _CapabilityPickerSheet(
      capabilities: capabilities,
      selectedId: selectedId,
    ),
  );
}

class _CapabilityPickerSheet extends StatefulWidget {
  const _CapabilityPickerSheet({
    required this.capabilities,
    this.selectedId,
  });

  final List<Capability> capabilities;
  final String? selectedId;

  @override
  State<_CapabilityPickerSheet> createState() => _CapabilityPickerSheetState();
}

class _CapabilityPickerSheetState extends State<_CapabilityPickerSheet> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  static int _compare(Capability a, Capability b) {
    if (a.sortOrder != b.sortOrder) {
      return a.sortOrder.compareTo(b.sortOrder);
    }
    return a.createdAt.compareTo(b.createdAt);
  }

  bool _matches(Capability item, String query) {
    return item.title.toLowerCase().contains(query) ||
        item.description.toLowerCase().contains(query) ||
        item.targetLevel.toLowerCase().contains(query) ||
        item.tags.any((String tag) => tag.toLowerCase().contains(query));
  }

  List<Capability> _pathOf(
    String id,
    Map<String, Capability> byId,
  ) {
    final List<Capability> result = <Capability>[];
    final Set<String> visited = <String>{id};
    String? parentId = byId[id]?.parentId;
    while (parentId != null && visited.add(parentId)) {
      final Capability? parent = byId[parentId];
      if (parent == null) break;
      result.insert(0, parent);
      parentId = parent.parentId;
    }
    return result;
  }

  Set<String> _visibleIds(Map<String, Capability> byId) {
    final String query = _query.trim().toLowerCase();
    if (query.isEmpty) return byId.keys.toSet();
    final Set<String> result = <String>{
      for (final Capability item in widget.capabilities)
        if (_matches(item, query)) item.id,
    };
    for (final String id in result.toList(growable: false)) {
      String? parentId = byId[id]?.parentId;
      while (parentId != null && result.add(parentId)) {
        parentId = byId[parentId]?.parentId;
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = context.palette;
    final Map<String, Capability> byId = <String, Capability>{
      for (final Capability item in widget.capabilities) item.id: item,
    };
    final Map<String, List<Capability>> children =
        <String, List<Capability>>{};
    for (final Capability item in widget.capabilities) {
      final String? parentId = item.parentId;
      if (parentId == null || !byId.containsKey(parentId)) continue;
      children.putIfAbsent(parentId, () => <Capability>[]).add(item);
    }
    for (final List<Capability> list in children.values) {
      list.sort(_compare);
    }
    final List<Capability> roots = widget.capabilities
        .where(
          (Capability item) =>
              item.parentId == null || !byId.containsKey(item.parentId),
        )
        .toList(growable: false)
      ..sort(_compare);
    final Set<String> visible = _visibleIds(byId);
    final bool searching = _query.trim().isNotEmpty;

    return AppSheetContent(
      title: '选择归属科目',
      subtitle: '行动可以挂在科目或主题上；知识结构请到人生规划里维护。',
      heightFactor: 0.82,
      maxWidth: 560,
      scrollable: false,
      actions: <Widget>[
        AppGhostButton(
          label: '取消',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AppTextField(
            controller: _search,
            hintText: '搜索科目、主题或标签',
            prefixIcon: Icons.search_rounded,
            dense: true,
            onChanged: (String value) => setState(() => _query = value),
          ),
          const SizedBox(height: AppSpacing.sm),
          _row(
            context,
            palette,
            title: '不挂载（临时行动）',
            subtitle: '留在任务池，之后再决定归属',
            depth: 0,
            selected: widget.selectedId == null,
            onTap: () => Navigator.of(context).pop(noneCapabilityValue),
          ),
          if (roots.isEmpty && !searching)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
              child: Text(
                '还没有能力节点，可在人生规划中创建。',
                style: context.texts.bodySmall,
              ),
            ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: <Widget>[
                for (final Capability root in roots)
                  ..._buildTree(context, palette, root, 0, byId, children, visible),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildTree(
    BuildContext context,
    AppPalette palette,
    Capability node,
    int depth,
    Map<String, Capability> byId,
    Map<String, List<Capability>> children,
    Set<String> visible,
  ) {
    if (!visible.contains(node.id)) return const <Widget>[];
    final List<Capability> kids = (children[node.id] ?? const <Capability>[])
        .where((Capability child) => visible.contains(child.id))
        .toList(growable: false);
    return <Widget>[
      _row(
        context,
        palette,
        title: node.title.isEmpty ? '未命名节点' : node.title,
        subtitle: <String>[
          ..._pathOf(node.id, byId).map((Capability item) => item.title),
          node.kind.label,
        ].join(' / '),
        depth: depth,
        selected: widget.selectedId == node.id,
        onTap: () => Navigator.of(context).pop(node.id),
      ),
      for (final Capability child in kids)
        ..._buildTree(
          context,
          palette,
          child,
          depth + 1,
          byId,
          children,
          visible,
        ),
    ];
  }

  Widget _row(
    BuildContext context,
    AppPalette palette, {
    required String title,
    required String subtitle,
    required int depth,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: Padding(
        padding: EdgeInsets.fromLTRB(6 + depth * 16, 9, 8, 9),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.bodyMedium?.copyWith(
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected ? palette.accent : palette.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.labelSmall?.copyWith(
                      color: palette.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              Icon(Icons.check_rounded, size: 17, color: palette.accent),
          ],
        ),
      ),
    );
  }
}