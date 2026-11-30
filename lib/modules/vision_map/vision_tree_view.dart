import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../core/models/models.dart';
import '../../core/services/capability_mastery.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/state_views.dart';
import 'capability_mastery_dialog.dart';
import 'vision_nodes.dart';

/// 人生规划「树视图」：按树形结构逐层展开能力，支持搜索、聚焦与掌握度概览。
///
/// 与图谱/卡片共享数据与回调，只负责把层级读清楚，不改变业务状态。
class VisionTreeView extends StatefulWidget {
  const VisionTreeView({
    super.key,
    required this.vision,
    required this.capabilities,
    required this.tasksByCapability,
    required this.onOpenTask,
    required this.onToggleTask,
    required this.onCapabilityAction,
  });

  final Vision vision;
  final List<Capability> capabilities;
  final Map<String, List<ActionItem>> tasksByCapability;
  final ValueChanged<ActionItem> onOpenTask;
  final ValueChanged<ActionItem> onToggleTask;
  final void Function(Capability capability, MapNodeAction action)
      onCapabilityAction;

  @override
  State<VisionTreeView> createState() => _VisionTreeViewState();
}

class _VisionTreeViewState extends State<VisionTreeView> {
  final TextEditingController _search = TextEditingController();
  final Set<String> _expanded = <String>{};
  final Set<String> _collapsed = <String>{};
  String _query = '';
  String? _focusId;
  bool _allExpanded = false;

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

  List<Capability> _ancestorsOf(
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

  Set<String> _visibleIds(
    Map<String, Capability> byId,
    Map<String, List<Capability>> children,
  ) {
    final String query = _query.trim().toLowerCase();
    if (query.isNotEmpty) {
      final Set<String> matched = <String>{
        for (final Capability item in widget.capabilities)
          if (_matches(item, query)) item.id,
      };
      final Set<String> result = <String>{...matched};
      for (final String id in matched) {
        String? parentId = byId[id]?.parentId;
        while (parentId != null && result.add(parentId)) {
          parentId = byId[parentId]?.parentId;
        }
      }
      return result;
    }

    final String? focusId = _focusId;
    if (focusId != null && byId.containsKey(focusId)) {
      final Set<String> result = <String>{};
      final List<String> queue = <String>[focusId];
      while (queue.isNotEmpty) {
        final String current = queue.removeAt(0);
        if (!result.add(current)) continue;
        for (final Capability child
            in children[current] ?? const <Capability>[]) {
          queue.add(child.id);
        }
      }
      return result;
    }

    return byId.keys.toSet();
  }

  Map<String, int> _subtreeTaskCounts(
    Map<String, List<Capability>> children,
  ) {
    final Map<String, int> direct = <String, int>{
      for (final Capability item in widget.capabilities)
        item.id: widget.tasksByCapability[item.id]?.length ?? 0,
    };
    final Map<String, int> result = <String, int>{};

    int collect(String id, Set<String> visited) {
      if (!visited.add(id)) return 0;
      final int? cached = result[id];
      if (cached != null) return cached;
      int sum = direct[id] ?? 0;
      for (final Capability child in children[id] ?? const <Capability>[]) {
        sum += collect(child.id, visited);
      }
      result[id] = sum;
      return sum;
    }

    for (final Capability item in widget.capabilities) {
      collect(item.id, <String>{});
    }
    return result;
  }

  bool _isExpanded(Capability node, Set<String> visible) {
    if (_query.trim().isNotEmpty) return visible.contains(node.id);
    if (_expanded.contains(node.id)) return true;
    if (_collapsed.contains(node.id)) return false;
    return node.depth <= 1;
  }

  void _toggle(Capability node) {
    setState(() {
      if (_isExpanded(node, <String>{node.id})) {
        _expanded.remove(node.id);
        _collapsed.add(node.id);
      } else {
        _collapsed.remove(node.id);
        _expanded.add(node.id);
      }
    });
  }

  void _toggleAll() {
    setState(() {
      _allExpanded = !_allExpanded;
      _expanded.clear();
      _collapsed.clear();
      if (_allExpanded) {
        _expanded.addAll(widget.capabilities.map((Capability item) => item.id));
      } else {
        _collapsed.addAll(
          widget.capabilities
              .where((Capability item) => item.depth > 0)
              .map((Capability item) => item.id),
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = context.palette;
    final Color accent = context.hexColor(
      widget.vision.colorHex,
      fallback: palette.accent,
    );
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

    final Set<String> visible = _visibleIds(byId, children);
    final Map<String, int> taskCounts = _subtreeTaskCounts(children);
    final CapabilityMasteryService masteryService =
        context.read<CapabilityMasteryService>();
    final Map<String, int> masteryValues = <String, int>{
      for (final Capability item in widget.capabilities)
        item.id: masteryService.effectiveMastery(item),
    };
    final int totalActions = widget.tasksByCapability.values.fold<int>(
      0,
      (int sum, List<ActionItem> list) => sum + list.length,
    );

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final double hPad = constraints.maxWidth >= 720 ? 24 : 16;
        return ListView(
          padding: EdgeInsets.fromLTRB(hPad, AppSpacing.lg, hPad, 40),
          children: <Widget>[
            _header(context, palette, accent, byId),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: <Widget>[
                Text(
                  '${widget.capabilities.length} 个节点 · $totalActions 个行动',
                  style: context.texts.labelSmall?.copyWith(
                    color: palette.textTertiary,
                  ),
                ),
                if (_query.trim().isNotEmpty) ...<Widget>[
                  const SizedBox(width: 8),
                  Text(
                    '匹配 ${visible.length} 个节点',
                    style: context.texts.labelSmall?.copyWith(color: accent),
                  ),
                ],
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            if (roots.isEmpty)
              const EmptyState(
                compact: true,
                icon: Icons.account_tree_outlined,
                title: '还没有能力节点',
                description: '从「添加领域」开始搭建软件、硬件与工程地基。',
              )
            else
              for (final Capability root in roots)
                _buildNode(
                  context,
                  palette,
                  accent,
                  root,
                  0,
                  children,
                  visible,
                  taskCounts,
                  masteryValues,
                ),
          ],
        );
      },
    );
  }

  Widget _header(
    BuildContext context,
    AppPalette palette,
    Color accent,
    Map<String, Capability> byId,
  ) {
    final String? focusId = _focusId;
    final List<Capability> crumbs = focusId == null
        ? const <Capability>[]
        : <Capability>[
            ..._ancestorsOf(focusId, byId),
            if (byId[focusId] != null) byId[focusId]!,
          ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: AppTextField(
                controller: _search,
                hintText: '搜索科目、主题或标签',
                prefixIcon: Icons.search_rounded,
                dense: true,
                onChanged: (String value) => setState(() => _query = value),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            AppGhostButton(
              label: _allExpanded ? '收起全部' : '展开全部',
              dense: true,
              icon: _allExpanded
                  ? Icons.unfold_less_rounded
                  : Icons.unfold_more_rounded,
              onPressed: _toggleAll,
            ),
          ],
        ),
        if (crumbs.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              TextButton(
                onPressed: () => setState(() => _focusId = null),
                child: Text(
                  '全部',
                  style: context.texts.labelMedium?.copyWith(color: accent),
                ),
              ),
              for (final Capability item in crumbs) ...<Widget>[
                Icon(
                  Icons.chevron_right_rounded,
                  size: 15,
                  color: palette.textTertiary,
                ),
                TextButton(
                  onPressed: () => setState(() => _focusId = item.id),
                  child: Text(
                    item.title,
                    style: context.texts.labelMedium?.copyWith(
                      color: item.id == focusId ? palette.textPrimary : accent,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildNode(
    BuildContext context,
    AppPalette palette,
    Color accent,
    Capability node,
    int depth,
    Map<String, List<Capability>> children,
    Set<String> visible,
    Map<String, int> taskCounts,
    Map<String, int> masteryValues,
  ) {
    if (!visible.contains(node.id)) return const SizedBox.shrink();
    final List<Capability> kids = (children[node.id] ?? const <Capability>[])
        .where((Capability child) => visible.contains(child.id))
        .toList(growable: false);
    final bool hasChildren = kids.isNotEmpty;
    final List<ActionItem> nodeActions =
        widget.tasksByCapability[node.id] ?? const <ActionItem>[];
    final bool hasContent = hasChildren || nodeActions.isNotEmpty;
    final bool expanded = _isExpanded(node, visible);
    final int effective = masteryValues[node.id] ?? node.mastery;
    final bool derived =
        effective != node.mastery || node.masterySource == 'derived';
    final String masteryNote = derived ? '（推导）' : '';

    final Widget row = InkWell(
      onTap: hasContent
          ? () => _toggle(node)
          : () => widget.onCapabilityAction(node, MapNodeAction.edit),
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: Container(
        padding: EdgeInsets.fromLTRB(4 + depth * 18, 8, 4, 8),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: palette.hairline, width: 0.6),
          ),
        ),
        child: Row(
          children: <Widget>[
            SizedBox(
              width: 18,
              child: hasContent
                  ? Icon(
                      expanded
                          ? Icons.expand_more_rounded
                          : Icons.chevron_right_rounded,
                      size: 17,
                      color: palette.textTertiary,
                    )
                  : null,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    node.title.isEmpty ? '未命名节点' : node.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.bodyLarge?.copyWith(
                      fontWeight: node.depth <= 1
                          ? FontWeight.w600
                          : FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${node.kind.label} · ${taskCounts[node.id] ?? 0} 行动'
                    ' · 掌握 $effective/${node.targetMastery}$masteryNote',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.labelSmall?.copyWith(
                      color: palette.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
                tooltip: '掌握度',
                iconSize: 15,
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.speed_rounded,
                  color: palette.textTertiary,
                ),
                onPressed: () => showCapabilityMasteryDialog(
                  context,
                  capability: node,
                  mastery: context.read<CapabilityMasteryService>(),
                ),
              ),
            if (hasChildren)
              IconButton(
                tooltip: '聚焦此科目',
                iconSize: 15,
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  Icons.center_focus_strong_outlined,
                  color: _focusId == node.id ? accent : palette.textTertiary,
                ),
                onPressed: () => setState(() => _focusId = node.id),
              ),
            PopupMenuButton<MapNodeAction>(
              tooltip: '更多操作',
              icon: Icon(
                Icons.more_horiz_rounded,
                size: 17,
                color: palette.textTertiary,
              ),
              onSelected: (MapNodeAction action) =>
                  widget.onCapabilityAction(node, action),
              itemBuilder: (BuildContext menuContext) =>
                  <PopupMenuEntry<MapNodeAction>>[
                    _menuItem(menuContext, MapNodeAction.edit, '编辑'),
                    _menuItem(
                      menuContext,
                      MapNodeAction.addCapability,
                      '添加子科目',
                    ),
                    _menuItem(menuContext, MapNodeAction.addTask, '添加行动'),
                    _menuItem(
                      menuContext,
                      MapNodeAction.milestones,
                      '阶段成果',
                    ),
                    _menuItem(
                      menuContext,
                      MapNodeAction.delete,
                      '删除',
                      danger: true,
                    ),
                  ],
            ),
          ],
        ),
      ),
    );

    if (!hasContent || !expanded) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        row,
        for (final ActionItem action in nodeActions)
          _buildActionRow(context, palette, accent, action, depth + 1),
        for (final Capability child in kids)
          _buildNode(
            context,
            palette,
            accent,
            child,
            depth + 1,
            children,
            visible,
            taskCounts,
            masteryValues,
          ),
      ],
    );
  }

  Widget _buildActionRow(
    BuildContext context,
    AppPalette palette,
    Color accent,
    ActionItem action,
    int depth,
  ) {
    return InkWell(
      onTap: () => widget.onOpenTask(action),
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: Padding(
        padding: EdgeInsets.fromLTRB(22 + depth * 18, 6, 4, 6),
        child: Row(
          children: <Widget>[
            AppCheckCircle(
              checked: action.isCompleted,
              size: 15,
              color: accent,
              onTap: () => widget.onToggleTask(action),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                action.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.texts.bodyMedium?.copyWith(
                  color: action.isCompleted
                      ? palette.textTertiary
                      : palette.textPrimary,
                  decoration: action.isCompleted
                      ? TextDecoration.lineThrough
                      : null,
                ),
              ),
            ),
            if (action.executionMode != ExecutionMode.standard)
              AppChip(
                label: action.executionMode.label,
                dense: true,
                color: accent,
              ),
          ],
        ),
      ),
    );
  }

  PopupMenuItem<MapNodeAction> _menuItem(
    BuildContext context,
    MapNodeAction action,
    String label, {
    bool danger = false,
  }) {
    final AppPalette palette = context.palette;
    return PopupMenuItem<MapNodeAction>(
      value: action,
      height: 38,
      child: Text(
        label,
        style: context.texts.bodyMedium?.copyWith(
          color: danger ? palette.danger : null,
        ),
      ),
    );
  }
}