import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/sync/sync_models.dart';
import '../../core/utils/date_utils.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_card.dart';
import '../../core/widgets/app_sheet.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/state_views.dart';
import 'settings_data_pages.dart';
import 'settings_rows.dart';

/// 账号管理：注册/登录后自动同步；服务器地址收在「服务器设置」里。
/// 本地数据（统计、示例数据、备份与清空）合并在本页底部。
class SyncSettingsPage extends StatefulWidget {
  const SyncSettingsPage({super.key});

  @override
  State<SyncSettingsPage> createState() => _SyncSettingsPageState();
}

class _SyncSettingsPageState extends State<SyncSettingsPage> {
  final TextEditingController _baseUrl = TextEditingController();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  bool _busy = false;
  bool _showAdvanced = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _baseUrl.text = context.read<SyncController>().baseUrl;
  }

  @override
  void dispose() {
    _baseUrl.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit({required bool register}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final SyncController sync = context.read<SyncController>();
      await sync.setBaseUrl(_baseUrl.text);
      if (register) {
        await sync.register(_email.text, _password.text);
      } else {
        await sync.login(_email.text, _password.text);
      }
      if (!mounted) return;
      setState(() => _busy = false);
      _toast('已登录，正在自动同步');
    } on SyncApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error.message;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '$error';
      });
    }
  }

  Future<void> _openConflicts() async {
    final SyncController sync = context.read<SyncController>();
    await showAppSheet<void>(
      context,
      builder: (BuildContext sheetContext) => AppSheetContent(
        title: '同步冲突 · ${sync.conflictCount}',
        heightFactor: 0.85,
        maxWidth: 640,
        actions: <Widget>[
          AppGhostButton(
            label: '关闭',
            onPressed: () => Navigator.of(sheetContext).pop(),
          ),
        ],
        child: Consumer<SyncController>(
          builder: (BuildContext context, SyncController sync, _) {
            final List<SyncConflict> conflicts = sync.pendingConflicts();
            if (conflicts.isEmpty) {
              return Text('没有待处理冲突', style: context.texts.bodyMedium);
            }
            return Column(
              children: <Widget>[
                for (final SyncConflict conflict in conflicts) ...<Widget>[
                  AppCard(
                    padding: const EdgeInsets.all(AppSpacing.sm + 2),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          '${conflict.entity} · ${conflict.reason}',
                          style: context.texts.labelSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _preview(conflict.serverPayload),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: context.texts.bodySmall,
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: <Widget>[
                            AppGhostButton(
                              label: '保留本地',
                              dense: true,
                              onPressed: () => sync.resolveKeepLocal(conflict),
                            ),
                            const SizedBox(width: 6),
                            AppGhostButton(
                              label: '保留远端',
                              dense: true,
                              onPressed: () => sync.resolveKeepRemote(conflict),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  String _preview(String payload) {
    final String text = payload.replaceAll('\n', ' ');
    return text.length > 120 ? '${text.substring(0, 120)}…' : text;
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    final SyncController sync = context.watch<SyncController>();
    final AppPalette palette = context.palette;
    return Scaffold(
      appBar: AppBar(title: const Text('账号管理')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: <Widget>[
          if (!sync.isLoggedIn)
            _loginCard(context, sync, palette)
          else
            _accountCard(context, sync, palette),
          const SizedBox(height: AppSpacing.md),
          Text(
            '登录后写入会自动同步（写后 5 秒、启动 3 秒），冲突默认按「完成优先 + 更新时间新者胜」。本地导入导出不受影响。',
            style: context.texts.labelSmall,
          ),
          const SizedBox(height: AppSpacing.xl),
          Text('本地数据', style: context.texts.titleMedium),
          const SizedBox(height: 2),
          Text('备份以文件为对象；所有数据保存在本机。', style: context.texts.bodySmall),
          const SizedBox(height: AppSpacing.md),
          const LocalDataSection(),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: <Widget>[
              StatusDot(color: palette.success),
              const SizedBox(width: 6),
              Text('本地存储正常 · Hive', style: context.texts.bodySmall),
            ],
          ),
        ],
      ),
    );
  }

  Widget _loginCard(
    BuildContext context,
    SyncController sync,
    AppPalette palette,
  ) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('登录后自动同步', style: context.texts.titleMedium),
          const SizedBox(height: 2),
          Text('同一账号在手机与电脑之间共享任务、学习、习惯与复盘数据。', style: context.texts.bodySmall),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            controller: _email,
            dense: true,
            hintText: '邮箱',
            keyboardType: TextInputType.emailAddress,
          ),
          const SizedBox(height: 6),
          AppTextField(
            controller: _password,
            dense: true,
            obscureText: true,
            hintText: '密码（至少 6 位）',
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: <Widget>[
              AppPrimaryButton(
                label: _busy ? '处理中…' : '登录',
                onPressed: _busy ? null : () => _submit(register: false),
              ),
              const SizedBox(width: 8),
              AppGhostButton(
                label: '注册新账号',
                onPressed: _busy ? null : () => _submit(register: true),
              ),
            ],
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: context.texts.bodySmall?.copyWith(color: palette.danger),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  '服务器：${sync.baseUrl}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.texts.labelSmall,
                ),
              ),
              AppGhostButton(
                label: _showAdvanced ? '收起' : '服务器设置',
                dense: true,
                onPressed: () => setState(() => _showAdvanced = !_showAdvanced),
              ),
            ],
          ),
          if (_showAdvanced) ...<Widget>[
            const SizedBox(height: 6),
            AppTextField(
              controller: _baseUrl,
              dense: true,
              hintText: 'http://你的服务器IP:8787',
            ),
            const SizedBox(height: 4),
            Text('自建服务端地址；修改后点登录生效。', style: context.texts.labelSmall),
          ],
        ],
      ),
    );
  }

  Widget _accountCard(
    BuildContext context,
    SyncController sync,
    AppPalette palette,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SettingsCardGroup(
          children: <Widget>[
            SettingsRow(
              icon: Icons.account_circle_outlined,
              title: '账号',
              subtitle: sync.email,
            ),
            SettingsRow(
              icon: Icons.schedule_outlined,
              title: '上次同步',
              subtitle: sync.lastSyncedAt == null
                  ? '正在首次同步…'
                  : '${AppDate.friendlyDay(sync.lastSyncedAt!)} ${AppDate.timeLabel(sync.lastSyncedAt!)}',
            ),
            SettingsRow(
              icon: Icons.cloud_upload_outlined,
              title: '待推送变更',
              subtitle: '${sync.pendingCount} 条',
            ),
            SettingsRow(
              icon: Icons.warning_amber_rounded,
              title: '待处理冲突',
              subtitle: '${sync.conflictCount} 条',
              onTap: sync.conflictCount == 0 ? null : _openConflicts,
            ),
            SettingsRow(
              icon: Icons.dns_outlined,
              title: '服务器',
              subtitle: sync.baseUrl,
              onTap: () => setState(() => _showAdvanced = !_showAdvanced),
            ),
          ],
        ),
        if (_showAdvanced) ...<Widget>[
          const SizedBox(height: 8),
          AppTextField(
            controller: _baseUrl,
            dense: true,
            hintText: 'http://你的服务器IP:8787',
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: AppGhostButton(
              label: '保存地址',
              dense: true,
              onPressed: () async {
                await sync.setBaseUrl(_baseUrl.text);
                if (!mounted) return;
                setState(() => _showAdvanced = false);
                _toast('服务器地址已保存');
              },
            ),
          ),
        ],
        if (sync.error != null) ...<Widget>[
          const SizedBox(height: 8),
          Text(
            sync.error!,
            style: context.texts.bodySmall?.copyWith(color: palette.danger),
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        Row(
          children: <Widget>[
            AppGhostButton(
              label: sync.busy ? '同步中…' : '立即同步',
              onPressed: sync.busy
                  ? null
                  : () async {
                      await sync.syncNow();
                      if (!mounted) return;
                      _toast(sync.error ?? '同步完成');
                    },
            ),
            const SizedBox(width: 8),
            AppGhostButton(
              label: '退出登录',
              tone: palette.danger,
              onPressed: () async {
                await sync.logout();
                if (!mounted) return;
                setState(() => _showAdvanced = false);
                _toast('已退出登录，本地数据保留');
              },
            ),
          ],
        ),
      ],
    );
  }
}
