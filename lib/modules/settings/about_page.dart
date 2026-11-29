import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../core/widgets/app_card.dart';
import 'module_guide_page.dart';
import 'module_guides.dart';
import 'settings_rows.dart';
import 'settings_sub_page.dart';

/// 关于：软件定位、三条原则、各模块速览与上手顺序。
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  static const String _version = '0.1.0';


  static const List<String> _principles = <String>[
    '系统给反馈，不给评分：不设红黑榜，用「节奏偏缓」代替「完成率低」。',
    '能力要有证据：任务完成只代表投入，阶段成果与产物才代表掌握。',
    '复盘必须产生调整：先看客观数据，再改动作，下一期回看是否有效。',
  ];

  static const List<String> _steps = <String>[
    '先写 1 个 3 年愿景，拆 2–4 项能力，各写 1–3 条可验收的阶段成果。',
    '在能力下拆任务，选 1 个项目承载综合实践。',
    '每天把任务排进时间盒，按块执行；要学的交给输出式学习。',
    '每天 3 分钟日复盘，每周一次周复盘，把结论变成具体任务。',
    '用福格习惯固定每天那一个小动作，先小到不可能失败。',
  ];

  static const List<String> _dataNotes = <String>[
    '默认全部保存在本机（Hive），不联网也能完整使用。',
    '在「账号管理」登录后可在手机与电脑间同步；服务器自建，AI 密钥存在系统安全存储。',
    '同一页可导出 JSON 备份、从文件恢复或清空数据；换设备前建议先导出。',
  ];

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = context.palette;
    return SettingsSubPage(
      title: '关于',
      subtitle: '本地优先的个人成长系统 · 版本 $_version',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('人生规划', style: context.texts.titleLarge),
                const SizedBox(height: 6),
                Text(
                  '把「方向 → 能力 → 项目/任务 → 时间 → 学习 → 习惯 → 复盘」串成可执行、可验证、可调整的闭环。',
                  style: context.texts.bodyMedium?.copyWith(
                    color: palette.textSecondary,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _sectionTitle(context, '三条原则'),
          AppCard(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.md,
            ),
            child: Column(
              children: <Widget>[
                for (int index = 0; index < _principles.length; index++)
                  _NumberedLine(
                    index: index + 1,
                    text: _principles[index],
                    showDivider: index != _principles.length - 1,
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _sectionTitle(context, '模块速览'),
          SettingsCardGroup(
            children: <Widget>[
              for (int index = 0; index < moduleGuides.length; index++)
                SettingsRow(
                  icon: moduleGuides[index].icon,
                  title: moduleGuides[index].title,
                  subtitle: moduleGuides[index].tagline,
                  showDivider: index != moduleGuides.length - 1,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          ModuleGuidePage(guide: moduleGuides[index]),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            '点任意模块查看「能做什么 / 怎么用 / 与其他模块的联动」；模块可在「设置 → 模块管理」里开关，关闭只隐藏入口与扩展槽位，历史数据完整保留。',
            style: context.texts.labelSmall,
          ),
          const SizedBox(height: AppSpacing.lg),
          _sectionTitle(context, '上手顺序'),
          AppCard(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.md,
            ),
            child: Column(
              children: <Widget>[
                for (int index = 0; index < _steps.length; index++)
                  _NumberedLine(
                    index: index + 1,
                    text: _steps[index],
                    showDivider: index != _steps.length - 1,
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          _sectionTitle(context, '数据与隐私'),
          AppCard(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                for (final String note in _dataNotes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Container(
                            width: 4,
                            height: 4,
                            decoration: BoxDecoration(
                              color: palette.accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(note, style: context.texts.bodySmall),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(BuildContext context, String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Text(title, style: context.texts.titleMedium),
    );
  }
}

class _NumberedLine extends StatelessWidget {
  const _NumberedLine({
    required this.index,
    required this.text,
    required this.showDivider,
  });

  final int index;
  final String text;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final AppPalette palette = context.palette;
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: 20,
                height: 20,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: palette.surfaceMuted,
                  borderRadius: BorderRadius.circular(AppRadius.xs),
                ),
                child: Text(
                  '$index',
                  style: context.texts.labelSmall?.copyWith(
                    color: palette.accent,
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  text,
                  style: context.texts.bodySmall?.copyWith(height: 1.5),
                ),
              ),
            ],
          ),
        ),
        if (showDivider) Divider(color: palette.hairline, height: 1),
      ],
    );
  }
}
