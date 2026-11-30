import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/ui_style.dart';
import '../../core/database/repositories.dart';
import '../../core/models/models.dart';
import '../../core/services/deletion_service.dart';
import '../../core/state/ui_controller.dart';
import '../../core/state/ui_style_controller.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/app_chip.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/state_views.dart';
import 'vision_board.dart';
import 'vision_canvas.dart';
import 'capability_milestones_dialog.dart';
import 'vision_editor_dialogs.dart';
import 'vision_nodes.dart';
import 'vision_tree_view.dart';

class VisionMapPage extends StatefulWidget {
  const VisionMapPage({super.key});

  @override
  State<VisionMapPage> createState() => _VisionMapPageState();
}

class _VisionMapPageState extends State<VisionMapPage>
    with SingleTickerProviderStateMixin {
  final TransformationController _transform = TransformationController();
  String? _activeVisionId;
  String? _dragOverVisionId;
  late final AnimationController _wiggle;
  bool _editingPills = false;
  bool _toolsExpanded = false;

  /// 手动切换的布局方向；null 表示跟随设备默认（手机纵向、电脑/平板横向）。
  bool? _verticalOverride;

  /// 手机判定：移动平台且最短边 < 600（平板与桌面一律视为横向默认）。
  bool _isPhoneLayout(BuildContext context) {
    final TargetPlatform platform = Theme.of(context).platform;
    final bool mobile =
        platform == TargetPlatform.android || platform == TargetPlatform.iOS;
    return mobile && MediaQuery.sizeOf(context).shortestSide < 600;
  }

  bool _resolveVertical(BuildContext context) =>
      _verticalOverride ?? _isPhoneLayout(context);

  @override
  void initState() {
    super.initState();
    _wiggle = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 160),
    );
  }

  @override
  void dispose() {
    _wiggle.dispose();
    _transform.dispose();
    super.dispose();
  }

  void _enterPillEdit(Vision vision) {
    if (_editingPills) return;
    setState(() {
      _editingPills = true;
      _toolsExpanded = false;
      _activeVisionId = vision.id;
    });
    _wiggle.repeat(reverse: true);
  }

  void _exitPillEdit() {
    _wiggle.stop();
    _wiggle.value = 0;
    if (!mounted) return;
    setState(() => _editingPills = false);
  }

  Vision? _currentVision(List<Vision> visions) {
    for (final Vision vision in visions) {
      if (vision.id == _activeVisionId) return vision;
    }
    return visions.isEmpty ? null : visions.first;
  }

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = context.palette;
    final List<Vision> visions = context.watch<VisionRepository>().ordered;
    final UiController ui = context.watch<UiController>();
    final VisionViewMode viewMode = context
        .watch<UiStyleController>()
        .visionView;
    final Vision? vision = _currentVision(visions);
    final String? focusCapabilityId = ui.focusCapabilityId;
    final String? focusTaskId = ui.focusTaskId;
    if (focusTaskId != null && vision != null) {
      final ActionItem? target = context.read<ActionItemRepository>().byId(
        focusTaskId,
      );
      final String? targetVisionId = target?.capabilityId == null
          ? null
          : context
                .read<CapabilityRepository>()
                .byId(target!.capabilityId!)
                ?.visionId;
      if (targetVisionId != null && targetVisionId != vision.id) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() => _activeVisionId = targetVisionId);
        });
      }
    }
    if (focusCapabilityId != null && vision != null) {
      final Capability? target = context.read<CapabilityRepository>().byId(
        focusCapabilityId,
      );
      if (target != null && target.visionId != vision.id) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() => _activeVisionId = target.visionId);
        });
      }
    }

    if (vision == null) {
      return EmptyState(
        icon: Icons.account_tree_outlined,
        title: '还没有愿景',
        description: '先写下 3 年后想成为的样子，再往下拆成能力与可执行任务。',
        action: AppPrimaryButton(
          label: '创建第一个愿景',
          icon: Icons.add_rounded,
          onPressed: _createVision,
        ),
      );
    }

    final List<Capability> allCapabilities = context
        .watch<CapabilityRepository>()
        .all
        .where((Capability capability) => capability.visionId == vision.id)
        .toList(growable: false)
      ..sort(CapabilityRepository.compareOrder);

    // P0：画布与卡片只展示领域/科目两层；主题与知识点的行动上卷到最近科目。
    final List<Capability> capabilities = allCapabilities
        .where((Capability capability) => capability.depth <= 1)
        .toList(growable: false);
    final Map<String, Capability> allById = <String, Capability>{
      for (final Capability capability in allCapabilities)
        capability.id: capability,
    };

    Capability? visibleOwnerOf(String? capabilityId) {
      String? current = capabilityId;
      final Set<String> guard = <String>{};
      while (current != null && guard.add(current)) {
        final Capability? node = allById[current];
        if (node == null) return null;
        if (node.depth <= 1) return node;
        current = node.parentId;
      }
      return null;
    }

    final List<ActionItem> actionItems = context
        .watch<ActionItemRepository>()
        .all;

    final Map<String, List<ActionItem>> tasksByCapability =
        <String, List<ActionItem>>{
          for (final Capability capability in capabilities)
            capability.id: <ActionItem>[],
        };
    for (final ActionItem item in actionItems) {
      final Capability? owner = visibleOwnerOf(item.capabilityId);
      if (owner == null) continue;
      tasksByCapability[owner.id]!.add(item);
    }
    for (final List<ActionItem> tasks in tasksByCapability.values) {
      tasks.sort(
        (ActionItem a, ActionItem b) => a.createdAt.compareTo(b.createdAt),
      );
    }

    // 树视图按真实归属展示，行动仍挂在原来的主题/科目下。
    final Map<String, List<ActionItem>> tasksByCapabilityAll =
        <String, List<ActionItem>>{
          for (final Capability capability in allCapabilities)
            capability.id: <ActionItem>[],
        };
    for (final ActionItem item in actionItems) {
      final String? capabilityId = item.capabilityId;
      if (capabilityId == null) continue;
      tasksByCapabilityAll[capabilityId]?.add(item);
    }
    for (final List<ActionItem> tasks in tasksByCapabilityAll.values) {
      tasks.sort(
        (ActionItem a, ActionItem b) => a.createdAt.compareTo(b.createdAt),
      );
    }

    return Column(
      children: <Widget>[
        _toolbar(context, visions, vision, viewMode),
        Divider(color: palette.hairline, height: 1),
        Expanded(
          child: viewMode == VisionViewMode.board
              ? VisionBoardView(
                  key: ValueKey<String>('vision-board-${vision.id}'),
                  vision: vision,
                  capabilities: capabilities,
                  tasksByCapability: tasksByCapability,
                  onOpenTask: (ActionItem item) =>
                      context.read<UiController>().openDetail(item.id),
                  onToggleTask: _toggleTask,
                  onVisionAction: (Vision target, MapNodeAction action) =>
                      _handleVisionAction(
                        vision,
                        capabilities,
                        tasksByCapability,
                        action,
                      ),
                  onCapabilityAction:
                      (Capability capability, MapNodeAction action) =>
                          _handleCapabilityAction(
                            capability,
                            tasksByCapability[capability.id] ??
                                const <ActionItem>[],
                            action,
                          ),
                )
              : viewMode == VisionViewMode.tree
              ? VisionTreeView(
                  key: ValueKey<String>('vision-tree-${vision.id}'),
                  vision: vision,
                  capabilities: allCapabilities,
                  tasksByCapability: tasksByCapabilityAll,
                  onOpenTask: (ActionItem item) =>
                      context.read<UiController>().openDetail(item.id),
                  onToggleTask: _toggleTask,
                  onCapabilityAction:
                      (Capability capability, MapNodeAction action) =>
                          _handleCapabilityAction(
                            capability,
                            tasksByCapabilityAll[capability.id] ??
                                const <ActionItem>[],
                            action,
                          ),
                )
              : ClipRect(
                  child: VisionCanvas(
                    key: ValueKey<String>(vision.id),
                    vision: vision,
                    capabilities: capabilities,
                    tasksByCapability: tasksByCapability,
                    transformController: _transform,
                    vertical: _resolveVertical(context),
                    onOpenTask: (ActionItem item) =>
                        context.read<UiController>().openDetail(item.id),
                    onToggleTask: _toggleTask,
                    onVisionAction: (Vision target, MapNodeAction action) =>
                        _handleVisionAction(
                          vision,
                          capabilities,
                          tasksByCapability,
                          action,
                        ),
                    onCapabilityAction:
                        (Capability capability, MapNodeAction action) =>
                            _handleCapabilityAction(
                              capability,
                              tasksByCapability[capability.id] ??
                                  const <ActionItem>[],
                              action,
                            ),
                    onTaskAction: _handleTaskAction,
                    onRequestVisionSwitch: (String visionId) {
                      setState(() => _activeVisionId = visionId);
                      _transform.value = Matrix4.identity();
                    },
                    focusNodeId: focusCapabilityId,
                    focusTaskId: focusTaskId,
                    onFocusHandled: () {
                      final UiController controller = context
                          .read<UiController>();
                      controller.consumeCapabilityFocus();
                      controller.consumeTaskFocus();
                    },
                  ),
                ),
        ),
      ],
    );
  }

  Widget _draggablePill(
    BuildContext context,
    AppPalette palette,
    List<Vision> visions,
    int index,
    Vision current,
  ) {
    final Vision vision = visions[index];
    final Color accent = context.hexColor(
      vision.colorHex,
      fallback: palette.accent,
    );
    Widget pill = _VisionPill(
      vision: vision,
      selected: vision.id == current.id,
      onTap: () {
        if (_editingPills) {
          _exitPillEdit();
          return;
        }
        setState(() => _activeVisionId = vision.id);
        _transform.value = Matrix4.identity();
      },
      onMenuRequested: (Offset position) =>
          _showVisionMenu(context, vision, position),
      onLongPress: () => _enterPillEdit(vision),
    );

    if (_editingPills) {
      pill = AnimatedBuilder(
        animation: _wiggle,
        child: pill,
        builder: (BuildContext context, Widget? child) =>
            Transform.rotate(angle: (_wiggle.value - 0.5) * 0.03, child: child),
      );
      pill = Stack(
        clipBehavior: Clip.none,
        children: <Widget>[
          pill,
          Positioned(
            top: -5,
            right: -5,
            child: Tooltip(
              message: '删除这个愿景',
              child: GestureDetector(
                onTap: () => _deleteVision(vision),
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: palette.surface,
                    shape: BoxShape.circle,
                    border: Border.all(color: palette.border),
                  ),
                  child: Icon(
                    Icons.close_rounded,
                    size: 11,
                    color: palette.danger,
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    return DragTarget<String>(
      onWillAcceptWithDetails: (DragTargetDetails<String> details) {
        if (!_editingPills || details.data == vision.id) return false;
        setState(() => _dragOverVisionId = vision.id);
        return true;
      },
      onLeave: (_) {
        if (_dragOverVisionId == vision.id) {
          setState(() => _dragOverVisionId = null);
        }
      },
      onAcceptWithDetails: (DragTargetDetails<String> details) {
        setState(() => _dragOverVisionId = null);
        context.read<VisionRepository>().moveTo(details.data, index);
      },
      builder:
          (
            BuildContext context,
            List<String?> candidate,
            List<dynamic> rejected,
          ) {
            final bool active = _editingPills && candidate.isNotEmpty;
            return Padding(
              padding: const EdgeInsets.only(right: AppSpacing.xs + 2),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 120),
                    width: active ? 2 : 0,
                    height: 18,
                    margin: const EdgeInsets.only(right: 3),
                    decoration: BoxDecoration(
                      color: palette.accent,
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                  if (_editingPills)
                    Draggable<String>(
                      data: vision.id,
                      feedback: _pillFeedback(context, palette, vision, accent),
                      childWhenDragging: Opacity(opacity: 0.35, child: pill),
                      child: pill,
                    )
                  else
                    pill,
                ],
              ),
            );
          },
    );
  }

  Widget _pillFeedback(
    BuildContext context,
    AppPalette palette,
    Vision vision,
    Color accent,
  ) {
    return Material(
      color: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          border: Border.all(color: accent.withValues(alpha: 0.6)),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: palette.textPrimary.withValues(alpha: 0.08),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        constraints: const BoxConstraints(maxWidth: 196),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            StatusDot(color: accent, size: 5),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                vision.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.texts.labelLarge?.copyWith(
                  color: palette.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _toolbar(
    BuildContext context,
    List<Vision> visions,
    Vision current,
    VisionViewMode viewMode,
  ) {
    final AppPalette palette = context.palette;
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final bool boardMode = viewMode != VisionViewMode.map;
          final bool needsCompact =
              constraints.maxWidth < visions.length * 150 + 350;
          final bool editing = _editingPills;
          final bool vertical = _resolveVertical(context);

          final Widget viewSwitch = SegmentBar<VisionViewMode>(
            dense: true,
            value: viewMode,
            options: const <SegmentOption<VisionViewMode>>[
              SegmentOption<VisionViewMode>(
                value: VisionViewMode.map,
                label: '图谱',
              ),
              SegmentOption<VisionViewMode>(
                value: VisionViewMode.board,
                label: '卡片',
              ),
              SegmentOption<VisionViewMode>(
                value: VisionViewMode.tree,
                label: '树',
              ),
            ],
            onChanged: (VisionViewMode mode) =>
                context.read<UiStyleController>().setVisionView(mode),
          );

          final Widget visionList = SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: <Widget>[
                for (int i = 0; i < visions.length; i++)
                  _draggablePill(context, palette, visions, i, current),
                if (editing)
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: AppGhostButton(
                      label: '完成',
                      dense: true,
                      onPressed: _exitPillEdit,
                    ),
                  )
                else
                  AppIconButton(
                    icon: Icons.add_rounded,
                    tooltip: '新建愿景',
                    onPressed: _createVision,
                  ),
              ],
            ),
          );

          final List<Widget> tools = boardMode
              ? const <Widget>[]
              : <Widget>[
                  AppIconButton(
                    icon: Icons.remove_rounded,
                    tooltip: '缩小',
                    onPressed: () => _zoom(0.86),
                  ),
                  AppIconButton(
                    icon: Icons.add_rounded,
                    tooltip: '放大',
                    onPressed: () => _zoom(1.16),
                  ),
                  AppIconButton(
                    icon: Icons.center_focus_strong_outlined,
                    tooltip: '回到根节点',
                    onPressed: () {
                      _transform.value = Matrix4.identity();
                      _toast('已回到愿景节点');
                    },
                  ),
                  AppIconButton(
                    icon: Icons.auto_awesome_motion_outlined,
                    tooltip: '重新自动排版',
                    onPressed: () => _relayout(current, context),
                  ),
                  AppIconButton(
                    icon: vertical
                        ? Icons.swap_horiz_rounded
                        : Icons.swap_vert_rounded,
                    tooltip: vertical ? '切换为横向布局' : '切换为纵向布局',
                    onPressed: () => _toggleOrientation(context),
                  ),
                ];

          if (!needsCompact || editing) {
            return Row(
              children: <Widget>[
                viewSwitch,
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: visionList),
                if (!editing && tools.isNotEmpty) ...<Widget>[
                  const SizedBox(width: AppSpacing.sm),
                  SizedBox(
                    height: 18,
                    child: VerticalDivider(
                      thickness: 1,
                      width: AppSpacing.md,
                      color: palette.hairline,
                    ),
                  ),
                  ...tools,
                ],
              ],
            );
          }

          if (_toolsExpanded && tools.isNotEmpty) {
            return Row(
              children: <Widget>[
                viewSwitch,
                const SizedBox(width: AppSpacing.xs),
                Expanded(child: Row(children: tools)),
                AppIconButton(
                  icon: Icons.keyboard_arrow_up_rounded,
                  tooltip: '收起视图工具',
                  onPressed: () => setState(() => _toolsExpanded = false),
                ),
              ],
            );
          }

          return Row(
            children: <Widget>[
              viewSwitch,
              const SizedBox(width: AppSpacing.xs),
              Expanded(child: visionList),
              if (!editing && tools.isNotEmpty)
                AppIconButton(
                  icon: Icons.tune_rounded,
                  tooltip: '视图工具',
                  onPressed: () => setState(() => _toolsExpanded = true),
                ),
            ],
          );
        },
      ),
    );
  }

  void _toggleOrientation(BuildContext context) {
    final bool next = !_resolveVertical(context);
    setState(() => _verticalOverride = next);
    // 两种布局的画布尺寸不同，重置视图避免停留在旧坐标导致空白。
    _transform.value = Matrix4.identity();
    _toast(next ? '已切换为纵向布局' : '已切换为横向布局');
  }

  Future<void> _toggleTask(ActionItem item) async {
    if (item.isCompleted) {
      final bool confirmed = await confirmCancelCompletion(context);
      if (!confirmed || !mounted) return;
    }
    await context.read<ActionItemRepository>().toggleCompleted(item.id);
  }

  void _zoom(double factor) {
    final Size size = MediaQuery.sizeOf(context);
    final Offset center = Offset(size.width * 0.5, size.height * 0.42);
    final Matrix4 matrix = _transform.value.clone()
      ..translate(center.dx, center.dy)
      ..scale(factor)
      ..translate(-center.dx, -center.dy);
    _transform.value = matrix;
  }

  Future<void> _relayout(Vision vision, BuildContext context) async {
    final CapabilityRepository capabilityRepo = context
        .read<CapabilityRepository>();
    final ActionItemRepository actionRepo = context
        .read<ActionItemRepository>();
    final VisionRepository visionRepo = context.read<VisionRepository>();

    final List<Capability> capabilities = capabilityRepo.all
        .where((Capability capability) => capability.visionId == vision.id)
        .toList(growable: false);
    for (final Capability capability in capabilities) {
      await capabilityRepo.save(capability.copyWith(posX: 0, posY: 0));
      for (final ActionItem item in actionRepo.forCapability(capability.id)) {
        await actionRepo.save(item.copyWith(posX: 0, posY: 0));
      }
    }
    await visionRepo.save(vision.copyWith(posX: 0, posY: 0));
    if (!mounted) return;
    _transform.value = Matrix4.identity();
    _toast('已恢复自动排版');
  }

  Future<void> _createVision() async {
    final List<String>? result = await showEditorDialog(
      context,
      title: '新建愿景',
      fields: const <EditorField>[
        EditorField(label: '愿景标题', hint: '例如：成为能独立交付产品的创造者'),
        EditorField(label: '一句话描述', hint: '为什么要走向这个方向', maxLines: 3),
        EditorField(label: '时间跨度', hint: '3年', initial: '3年'),
      ],
      confirmLabel: '创建',
    );
    if (result == null || !mounted) return;

    final Vision vision = await context.read<VisionRepository>().create(
      title: result[0],
      description: result.length > 1 ? result[1] : '',
      timeHorizon: result.length > 2 && result[2].isNotEmpty ? result[2] : '3年',
    );
    if (!mounted) return;
    setState(() => _activeVisionId = vision.id);
    _transform.value = Matrix4.identity();
  }

  Future<void> _handleVisionAction(
    Vision vision,
    List<Capability> capabilities,
    Map<String, List<ActionItem>> tasksByCapability,
    MapNodeAction action,
  ) async {
    switch (action) {
      case MapNodeAction.edit:
        await _editVision(vision);
      case MapNodeAction.toggleCollapse:
        await context.read<VisionRepository>().save(
          vision.copyWith(isCollapsed: !vision.isCollapsed),
        );
      case MapNodeAction.addCapability:
        await _createCapability(vision);
      case MapNodeAction.delete:
        await _deleteVision(vision);
      case MapNodeAction.addTask:
        break;
      case MapNodeAction.milestones:
        break;
    }
  }

  Future<void> _editVision(Vision vision) async {
    final List<String>? result = await showEditorDialog(
      context,
      title: '编辑愿景',
      fields: <EditorField>[
        EditorField(label: '愿景标题', initial: vision.title),
        EditorField(label: '一句话描述', initial: vision.description, maxLines: 3),
        EditorField(label: '时间跨度', initial: vision.timeHorizon),
      ],
    );
    if (result == null || !mounted) return;
    await context.read<VisionRepository>().save(
      vision.copyWith(
        title: result[0],
        description: result.length > 1 ? result[1] : '',
        timeHorizon: result.length > 2 && result[2].isNotEmpty
            ? result[2]
            : vision.timeHorizon,
      ),
    );
  }

  Future<void> _createCapability(Vision vision, {Capability? parent}) async {
    final bool isChild = parent != null;
    final List<String>? result = await showEditorDialog(
      context,
      title: isChild ? '添加子科目' : '添加领域',
      fields: <EditorField>[
        EditorField(
          label: '名称',
          hint: isChild ? '例如：前端 / PCB / 数学' : '例如：软件工程 / 硬件工程',
        ),
        const EditorField(label: '目标水平', hint: '例如：能独立完成端到端交付'),
      ],
      confirmLabel: '创建',
    );
    if (result == null || !mounted) return;
    await context.read<CapabilityRepository>().create(
      visionId: vision.id,
      parentId: parent?.id,
      kind: isChild ? CapabilityKind.subject : CapabilityKind.domain,
      title: result[0],
      targetLevel: result.length > 1 ? result[1] : '',
    );
  }

  Future<void> _deleteVision(Vision vision) async {
    final bool ok = await _confirm(
      title: '删除整个愿景？',
      message: '将永久删除其下的能力、任务及全部关联数据，本地不保留。',
    );
    if (!ok || !mounted) return;

    await context.read<DeletionService>().deleteVision(vision.id);
    if (!mounted) return;
    setState(() {
      if (_activeVisionId == vision.id) _activeVisionId = null;
    });
    if (context.read<VisionRepository>().all.isEmpty) {
      _exitPillEdit();
    }
    _toast('愿景已删除');
  }

  /// 愿景切换胶囊的右键 / 长按菜单：调整顺序或删除。
  Future<void> _showVisionMenu(
    BuildContext anchorContext,
    Vision vision,
    Offset globalPosition,
  ) async {
    final AppPalette palette = anchorContext.palette;
    final RenderBox overlay =
        Overlay.of(anchorContext).context.findRenderObject()! as RenderBox;
    final String? action = await showMenu<String>(
      context: anchorContext,
      position: RelativeRect.fromLTRB(
        globalPosition.dx,
        globalPosition.dy,
        overlay.size.width - globalPosition.dx,
        overlay.size.height - globalPosition.dy,
      ),
      color: palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: BorderSide(color: palette.border),
      ),
      items: <PopupMenuEntry<String>>[
        PopupMenuItem<String>(
          value: 'delete',
          height: 38,
          child: Text(
            '删除这个愿景',
            style: context.texts.bodyMedium?.copyWith(color: palette.danger),
          ),
        ),
      ],
    );
    if (action == null || !mounted) return;
    if (action == 'delete') {
      await _deleteVision(vision);
    }
  }

  Future<void> _handleCapabilityAction(
    Capability capability,
    List<ActionItem> tasks,
    MapNodeAction action,
  ) async {
    switch (action) {
      case MapNodeAction.edit:
        await _editCapability(capability);
      case MapNodeAction.toggleCollapse:
        await context.read<CapabilityRepository>().save(
          capability.copyWith(isCollapsed: !capability.isCollapsed),
        );
      case MapNodeAction.addTask:
        await _createTask(capability);
      case MapNodeAction.milestones:
        await showCapabilityMilestonesDialog(context, capability: capability);
      case MapNodeAction.delete:
        await _deleteCapability(capability, tasks);
      case MapNodeAction.addCapability:
        final Vision? vision = context
            .read<VisionRepository>()
            .byId(capability.visionId);
        if (vision != null) {
          await _createCapability(vision, parent: capability);
        }
    }
  }

  Future<void> _handleTaskAction(ActionItem item, MapNodeAction action) async {
    switch (action) {
      case MapNodeAction.edit:
        context.read<UiController>().openDetail(item.id);
      case MapNodeAction.addTask:
        await _addSiblingAction(item);
      case MapNodeAction.delete:
        await _deleteTask(item);
      default:
        break;
    }
  }

  /// 行动不再嵌套：在同一个科目下新增一条同级行动。
  Future<void> _addSiblingAction(ActionItem action) async {
    final TaskDraft? draft = await showTaskDialog(context);
    if (draft == null || !mounted) return;
    await context.read<ActionItemRepository>().create(
      title: draft.title,
      capabilityId: action.capabilityId,
      estimatedMinutes: draft.minutes,
    );
  }

  List<ActionItem> _descendantsOf(ActionItemRepository repo, String parentId) {
    final List<ActionItem> result = <ActionItem>[];
    for (final ActionItem child in repo.childrenOf(parentId)) {
      result.add(child);
      result.addAll(_descendantsOf(repo, child.id));
    }
    return result;
  }

  Future<void> _deleteTask(ActionItem item) async {
    final ActionItemRepository repo = context.read<ActionItemRepository>();
    final List<ActionItem> descendants = _descendantsOf(repo, item.id);
    final bool ok = await _confirm(
      title: '删除这个任务？',
      message: descendants.isEmpty
          ? '任务将从本地永久删除，时间盒排期、学习计划、成果与复盘行动项一并清除。'
          : '其下 ${descendants.length} 个子任务及其排期、学习计划、成果与复盘行动项也会一并永久删除。',
    );
    if (!ok || !mounted) return;
    await context.read<DeletionService>().deleteTask(item.id);
    if (!mounted) return;
    _toast('任务已删除');
  }

  Future<void> _editCapability(Capability capability) async {
    final List<String>? result = await showEditorDialog(
      context,
      title: '编辑能力',
      fields: <EditorField>[
        EditorField(label: '能力名称', initial: capability.title),
        EditorField(label: '目标水平', initial: capability.targetLevel),
      ],
    );
    if (result == null || !mounted) return;
    await context.read<CapabilityRepository>().save(
      capability.copyWith(
        title: result[0],
        targetLevel: result.length > 1 ? result[1] : '',
      ),
    );
  }

  Future<void> _createTask(Capability capability) async {
    final TaskDraft? draft = await showTaskDialog(context);
    if (draft == null || !mounted) return;
    await context.read<ActionItemRepository>().create(
      title: draft.title,
      capabilityId: capability.id,
      estimatedMinutes: draft.minutes,
    );
  }

  Future<void> _deleteCapability(
    Capability capability,
    List<ActionItem> tasks,
  ) async {
    final int childCount = context
        .read<CapabilityRepository>()
        .childrenOf(capability.id)
        .length;
    final String? mode = await showAppSheet<String>(
      context,
      builder: (BuildContext sheetContext) {
        final AppPalette palette = sheetContext.palette;
        return AppSheetContent(
          title: '删除这个科目？',
          heightFactor: null,
          actions: <Widget>[
            AppGhostButton(
              label: '取消',
              onPressed: () => Navigator.of(sheetContext).pop(),
            ),
            AppGhostButton(
              label: '仅删本科目',
              onPressed: () => Navigator.of(sheetContext).pop('promote'),
            ),
            AppGhostButton(
              label: '连同子科目删除',
              tone: palette.danger,
              onPressed: () => Navigator.of(sheetContext).pop('cascade'),
            ),
          ],
          child: Text(
            '其下的 ${tasks.length} 个行动及其关联会一并永久删除。'
            '${childCount == 0 ? '' : '选择「仅删本科目」时，$childCount 个子科目会提升到上一级；选择「连同子科目」时整棵子树一起删除。'}',
            style: sheetContext.texts.bodyMedium?.copyWith(
              color: palette.textSecondary,
            ),
          ),
        );
      },
    );
    if (mode == null || !mounted) return;
    final DeletionService deletions = context.read<DeletionService>();
    if (mode == 'cascade') {
      await deletions.deleteCapabilityCascade(capability.id);
    } else {
      await deletions.deleteCapability(capability.id);
    }
    if (!mounted) return;
    _toast('能力已删除');
  }

  Future<bool> _confirm({
    required String title,
    required String message,
  }) async {
    final bool? result = await showAppSheet<bool>(
      context,
      builder: (BuildContext sheetContext) {
        final AppPalette palette = sheetContext.palette;
        return AppSheetContent(
          title: title,
          heightFactor: null,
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
            message,
            style: sheetContext.texts.bodyMedium?.copyWith(
              color: palette.textSecondary,
            ),
          ),
        );
      },
    );
    return result ?? false;
  }

  void _toast(String message) {
    final AppPalette palette = context.palette;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: context.texts.bodyMedium?.copyWith(color: palette.background),
        ),
        backgroundColor: palette.textPrimary,
        behavior: SnackBarBehavior.floating,
        width: 240,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        duration: const Duration(seconds: 2),
      ),
    );
  }
}

class _VisionPill extends StatelessWidget {
  const _VisionPill({
    required this.vision,
    required this.selected,
    required this.onTap,
    this.onMenuRequested,
    this.onLongPress,
  });

  final Vision vision;
  final bool selected;
  final VoidCallback onTap;
  final ValueChanged<Offset>? onMenuRequested;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = context.palette;
    final Color accent = context.hexColor(
      vision.colorHex,
      fallback: palette.accent,
    );
    return GestureDetector(
      onSecondaryTapUp: (TapUpDetails details) =>
          onMenuRequested?.call(details.globalPosition),
      onLongPressStart: (_) => onLongPress?.call(),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: selected ? palette.surface : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.pill),
              border: Border.all(
                color: selected ? palette.border : Colors.transparent,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                StatusDot(color: accent, size: 5),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 168),
                  child: Text(
                    vision.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.texts.labelLarge?.copyWith(
                      color: selected
                          ? palette.textPrimary
                          : palette.textSecondary,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
