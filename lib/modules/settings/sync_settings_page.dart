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
import 'settings_rows.dart';

/// 数据同步设置：登录/注册、立即同步、冲突处理与退出登录。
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
      _toast('已登录并完成首次同步');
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

  Future<void> _syncNow() async {
    setState(() => _busy = true);
    await context.read<SyncController>().syncNow();
    if (!mounted) return;
    setState(() => _busy = false);
    final SyncController sync = context.read<SyncController>();
    _toast(sync.error ?? '同步完成');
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
                              onPressed: () =>
                                  sync.resolveKeepRemote(conflict),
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
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final SyncController sync = context.watch<SyncController>();
    final AppPalette palette = context.palette;
    return Scaffold(
      appBar: AppBar(title: const Text('数据同步')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: <Widget>[
          if (!sync.isLoggedIn) ...<Widget>[
            AppCard(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('服务器', style: context.texts.titleSmall),
                  const SizedBox(height: 6),
                  AppTextField(
                    controller: _baseUrl,
                    dense: true,
                    hintText: 'http://你的服务器IP:8787',
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text('账号', style: context.texts.titleSmall),
                  const SizedBox(height: 6),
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
                        label: '登录',
                        onPressed: _busy ? null : () => _submit(register: false),
                      ),
                      const SizedBox(width: 8),
                      AppGhostButton(
                        label: '注册',
                        onPressed: _busy
                            ? null
                            : () => _submit(register: true),
                      ),
                    ],
                  ),
                  if (_error != null) ...<Widget>[
                    const SizedBox(height: 8),
                    Text(
                      _error!,
                      style: context.texts.bodySmall?.copyWith(
                        color: palette.danger,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              '登录后本地数据会先上传，再拉取云端增量；未登录时应用完全离线可用。',
              style: context.texts.labelSmall,
            ),
          ] else ...<Widget>[
            SettingsCardGroup(
              children: <Widget>[
                SettingsRow(
                  icon: Icons.account_circle_outlined,
                  title: '账号',
                  subtitle: sync.email,
                ),
                SettingsRow(
                  icon: Icons.dns_outlined,
                  title: '服务器',
                  subtitle: sync.baseUrl,
                ),
                SettingsRow(
                  icon: Icons.schedule_outlined,
                  title: '上次同步',
                  subtitle: sync.lastSyncedAt == null
                      ? '尚未同步'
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
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: <Widget>[
                AppPrimaryButton(
                  label: _busy ? '同步中…' : '立即同步',
                  onPressed: _busy ? null : _syncNow,
                ),
                const SizedBox(width: 8),
                AppGhostButton(
                  label: '退出登录',
                  tone: palette.danger,
                  onPressed: () async {
                    await context.read<SyncController>().logout();
                    if (!mounted) return;
                    _toast('已退出登录，本地数据保留');
                  },
                ),
              ],
            ),
            if (sync.error != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                sync.error!,
                style: context.texts.bodySmall?.copyWith(
                  color: palette.danger,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            Text(
              '写入后 5 秒自动同步；本地导入导出不受影响。冲突默认按「完成优先 + 更新时间新者胜」，可在「待处理冲突」逐条选择。',
              style: context.texts.labelSmall,
            ),
          ],
        ],
      ),
    );
  }
}