import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:provider/provider.dart';

import '../../app/router/module_routes.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../core/ai/ai_assistant_service.dart';
import '../../core/ai/ai_models.dart';
import '../../core/ai/ai_settings_controller.dart';
import '../../core/state/ui_controller.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/state_views.dart';
import '../settings/ai_settings_page.dart';

/// P0 AI 助手：只读对话与数据快照，不直接写业务数据。
class AiAssistantPage extends StatefulWidget {
  const AiAssistantPage({super.key});

  @override
  State<AiAssistantPage> createState() => _AiAssistantPageState();
}

class _AiAssistantPageState extends State<AiAssistantPage> {
  final TextEditingController _input = TextEditingController();
  final ScrollController _scroll = ScrollController();
  String? _error;

  /// 上一次渲染的流式长度，用于判断是否继续跟随到底部。
  int _partialSeen = 0;

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final String text = _input.text.trim();
    if (text.isEmpty) return;
    _input.clear();
    setState(() => _error = null);
    try {
      await context.read<AiAssistantService>().send(text);
    } on AiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _openSettings() {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const AiSettingsPage()));
  }

  Future<void> _openConversations() async {
    final AiSettingsController settings = context.read<AiSettingsController>();
    final String? action = await showAppSheet<String>(
      context,
      builder: (BuildContext sheetContext) => AppSheetContent(
        title: '会话',
        heightFactor: 0.62,
        maxWidth: 560,
        scrollable: false,
        actions: <Widget>[
          AppGhostButton(
            label: '新建会话',
            icon: Icons.add_rounded,
            dense: true,
            onPressed: () => Navigator.of(sheetContext).pop('__new__'),
          ),
        ],
        child: settings.conversations.isEmpty
            ? Text('还没有会话，点「新建会话」开始。', style: sheetContext.texts.bodySmall)
            : ListView(
                shrinkWrap: true,
                children: <Widget>[
                  for (final AiConversation conversation
                      in settings.conversations)
                    ListTile(
                      title: Text(
                        conversation.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: sheetContext.texts.bodyMedium,
                      ),
                      subtitle: Text(
                        '${conversation.messages.length} 条消息',
                        style: sheetContext.texts.labelSmall,
                      ),
                      selected:
                          conversation.id == settings.currentConversation?.id,
                      onTap: () =>
                          Navigator.of(sheetContext).pop(conversation.id),
                      trailing: AppIconButton(
                        icon: Icons.delete_outline_rounded,
                        size: 26,
                        iconSize: 14,
                        tooltip: '删除会话',
                        onPressed: () =>
                            Navigator.of(sheetContext)
                                .pop('__delete__:${conversation.id}'),
                      ),
                    ),
                ],
              ),
            ),
      );
    if (action == null || !mounted) return;
    if (action == '__new__') {
      await settings.createConversation();
      return;
    }
    if (action.startsWith('__delete__:')) {
      await settings.deleteConversation(action.substring(11));
      return;
    }
    await settings.selectConversation(action);
  }

  @override
  Widget build(BuildContext context) {
    final AiSettingsController settings = context.watch<AiSettingsController>();
    final AiAssistantService service = context.watch<AiAssistantService>();
    final AppPalette palette = context.palette;
    final int sessionTokens = settings.messages
        .where((AiMessage message) => message.role == 'assistant')
        .fold<int>(
          0,
          (int sum, AiMessage message) => sum + message.totalTokens,
        );

    if (service.busy && service.partial.length != _partialSeen) {
      _partialSeen = service.partial.length;
      _followBottom();
    }

    if (!settings.isConfigured) {
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          children: <Widget>[
            const Expanded(
              child: EmptyState(
                icon: Icons.auto_awesome_outlined,
                title: '先配置 AI 助手',
                description: '填写 OpenAI 兼容的服务地址、模型与 API Key，即可开始对话。',
              ),
            ),
            AppPrimaryButton(label: '去设置', onPressed: _openSettings),
          ],
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.md,
        AppSpacing.lg,
        AppSpacing.md + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(Icons.auto_awesome_rounded, size: 18, color: palette.accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  settings.currentTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.titleSmall,
                ),
              ),
              if (sessionTokens > 0) ...<Widget>[
                Text(
                  'Σ$sessionTokens tokens',
                  style: context.texts.labelSmall?.copyWith(
                    color: palette.textTertiary,
                  ),
                ),
                const SizedBox(width: 8),
              ],
              AppGhostButton(
                label: '会话',
                dense: true,
                onPressed: _openConversations,
              ),
              const SizedBox(width: 4),
              AppGhostButton(
                label: '设置',
                dense: true,
                onPressed: _openSettings,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Expanded(
            child: _conversation(context, settings, service, palette),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              Expanded(
                child: AppTextField(
                  controller: _input,
                  dense: true,
                  hintText: '输入你的问题，回车发送',
                  onSubmitted: (_) => _send(),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              AppPrimaryButton(
                label: '发送',
                onPressed: service.busy ? null : _send,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _conversation(
    BuildContext context,
    AiSettingsController settings,
    AiAssistantService service,
    AppPalette palette,
  ) {
    final bool showEmpty =
        settings.messages.isEmpty &&
        !service.busy &&
        service.drafts.isEmpty &&
        _error == null;
    if (showEmpty) {
      return const EmptyState(
        icon: Icons.forum_outlined,
        title: '问点什么',
        description: '可以让我梳理愿景、拆解任务、制定学习计划或给出复盘建议。',
      );
    }
    final bool hasTail =
        service.busy || service.drafts.isNotEmpty || _error != null;
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      itemCount: settings.messages.length + (hasTail ? 1 : 0),
      itemBuilder: (BuildContext context, int index) {
        if (index < settings.messages.length) {
          return _bubble(context, settings.messages[index], palette);
        }
        return _tail(context, service, palette);
      },
    );
  }

  /// 列表尾部：流式正文、状态行、待确认草稿与错误都随列表滚动，
  /// 长对话时也能滑到「执行这些变更」。
  Widget _tail(
    BuildContext context,
    AiAssistantService service,
    AppPalette palette,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (service.busy && service.partial.trim().isNotEmpty)
          _streamingBubble(context, service.partial),
        if (service.busy)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: <Widget>[
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                const SizedBox(width: 6),
                Text(
                  service.partial.trim().isEmpty ? '正在思考…' : '正在输出…',
                  style: context.texts.labelSmall,
                ),
              ],
            ),
          ),
        if (service.drafts.isNotEmpty) _draftPanel(context, service, palette),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              _error!,
              style: context.texts.labelSmall?.copyWith(color: palette.danger),
            ),
          ),
      ],
    );
  }

  /// 流式阶段用纯文本渲染，避免每帧解析 Markdown 造成卡顿；结束后由消息气泡接管。
  Widget _streamingBubble(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Align(
        alignment: Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Text('$text▍', style: context.texts.bodyMedium),
          ),
        ),
      ),
    );
  }

  /// 只有用户原本就贴着底部时才自动跟随，不打断向上翻阅。
  void _followBottom() {
    if (!_scroll.hasClients) return;
    final ScrollPosition position = _scroll.position;
    if (position.maxScrollExtent - position.pixels > 260) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  Widget _draftPanel(
    BuildContext context,
    AiAssistantService service,
    AppPalette palette,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.edit_note_rounded, size: 16, color: palette.accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '待确认 · ${service.drafts.length} 项变更',
                    style: context.texts.titleSmall,
                  ),
                ),
                AppGhostButton(
                  label: '清空',
                  dense: true,
                  onPressed: service.clearDrafts,
                ),
              ],
            ),
            const SizedBox(height: 4),
            for (final AiDraft draft in service.drafts)
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      '• ${draft.summary}',
                      style: context.texts.bodySmall,
                    ),
                  ),
                  AppIconButton(
                    icon: Icons.close_rounded,
                    size: 22,
                    iconSize: 12,
                    tooltip: '移除此项',
                    onPressed: () => service.removeDraft(draft.id),
                  ),
                ],
              ),
            const SizedBox(height: 6),
            Row(
              children: <Widget>[
                AppPrimaryButton(
                  label: '执行这些变更',
                  onPressed: () => _applyDrafts(service),
                ),
                if (service.canUndo) ...<Widget>[
                  const SizedBox(width: AppSpacing.sm),
                  AppGhostButton(
                    label: '撤销上次',
                    onPressed: () => _undo(service),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _applyDrafts(AiAssistantService service) async {
    final List<AiDraft> drafts = service.drafts;
    final AiApplyResult result = await service.applyDrafts();
    if (!mounted) return;
    final String message = result.ok
        ? '已执行 ${result.created} 项变更，可点「撤销上次」回滚'
        : '已执行 ${result.created} 项，${result.errors.length} 项失败：${result.errors.first}';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
      ),
    );
    if (!result.ok || drafts.isEmpty) return;
    final String? route = _routeForDrafts(drafts);
    if (route == null) return;
    final UiController ui = context.read<UiController>();
    ui.setRoute(route);
    ui.closeAi();
  }

  /// 执行后跳到最相关的模块，避免用户确认完不知道结果落在哪里。
  String? _routeForDrafts(List<AiDraft> drafts) {
    for (final AiDraft draft in drafts) {
      switch (draft.tool) {
        case 'create_vision':
        case 'create_capability':
        case 'add_milestone':
        case 'update_vision':
        case 'update_capability':
        case 'delete_entity':
          return AppRoutes.visionMap;
        case 'create_project':
        case 'add_project_stage':
        case 'update_project':
          return AppRoutes.projects;
        case 'schedule_task':
        case 'cancel_schedule':
        case 'create_time_block':
        case 'create_weekly_routine':
          return AppRoutes.timeBox;
        case 'create_task':
        case 'update_task_fields':
          return AppRoutes.home;
        case 'create_habit_recipe':
        case 'update_habit_recipe':
        case 'habit_checkin':
          return AppRoutes.foggHabit;
        case 'plan_learning':
        case 'create_learning':
        case 'create_learning_plan':
        case 'start_learning_session':
        case 'complete_review':
          return AppRoutes.outputLearning;
        case 'propose_review_adjustments':
        case 'add_insight':
          return AppRoutes.review;
        case 'create_countdown':
        case 'create_artifact':
          return AppRoutes.home;
        default:
          return null;
      }
    }
    return null;
  }

  Future<void> _undo(AiAssistantService service) async {
    await service.undoLast();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('已撤销最近一次执行'),
        behavior: SnackBarBehavior.floating,
        duration: Duration(seconds: 2),
      ),
    );
  }

  Widget _bubble(BuildContext context, AiMessage message, AppPalette palette) {
    final bool user = message.role == 'user';
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Align(
        alignment: user ? Alignment.centerRight : Alignment.centerLeft,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: AppCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                user
                    ? SelectableText(
                        message.content,
                        style: context.texts.bodyMedium,
                      )
                    : MarkdownBody(
                        data: message.content,
                        selectable: true,
                        styleSheet: _markdownStyle(context, palette),
                      ),
                if (!user && message.totalTokens > 0) ...<Widget>[
                  const SizedBox(height: 6),
                  Text(
                    '↑${message.promptTokens} ↓${message.completionTokens} · Σ${message.totalTokens} tokens',
                    style: context.texts.labelSmall?.copyWith(
                      color: palette.textTertiary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  MarkdownStyleSheet _markdownStyle(BuildContext context, AppPalette palette) {
    final MarkdownStyleSheet base = MarkdownStyleSheet.fromTheme(
      Theme.of(context),
    );
    return base.copyWith(
      p: context.texts.bodyMedium,
      h1: context.texts.titleLarge,
      h2: context.texts.titleMedium,
      h3: context.texts.titleSmall,
      listBullet: context.texts.bodyMedium,
      a: context.texts.bodyMedium?.copyWith(
        color: palette.accent,
        decoration: TextDecoration.underline,
      ),
      code: context.texts.bodySmall?.copyWith(
        fontFamily: 'monospace',
        color: palette.accent,
      ),
      codeblockDecoration: BoxDecoration(
        color: palette.surfaceMuted,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      codeblockPadding: const EdgeInsets.all(10),
      blockquoteDecoration: BoxDecoration(
        color: palette.surfaceMuted,
        border: Border(left: BorderSide(color: palette.accent, width: 3)),
      ),
      blockquotePadding: const EdgeInsets.all(10),
      tableBorder: TableBorder.all(color: palette.hairline),
      tableHead: context.texts.bodySmall?.copyWith(fontWeight: FontWeight.w600),
      tableBody: context.texts.bodySmall,
      horizontalRuleDecoration: BoxDecoration(
        border: Border(top: BorderSide(color: palette.hairline)),
      ),
    );
  }
}
