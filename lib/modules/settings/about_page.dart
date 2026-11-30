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
    '能力不靠任务数量衡量：掌握度由行动完成、成果、阶段成果与复习顺畅推导，手动值只作修正。',
    '复盘必须产生调整：先看客观数据，再改动作，下一期回看是否有效。',
  ];

  static const List<String> _steps = <String>[
    '先写 1 个 3–5 年愿景，建 2–4 个领域（软件 / 硬件 / 工程地基），每个领域下 2–4 个科目。',
    '科目下按需补主题；把能在一个时间盒内完成、并留下证据的事建成行动，挂到具体主题。',
    '在「人生规划 → 树」里用掌握度和阶段成果看成长，不用任务数量代替能力水平。',
    '每天把行动排进时间盒，按块执行；要学的交给输出式学习。',
    '每天 3 分钟日复盘，每周一次周复盘，把结论变成具体行动。',
    '用福格习惯固定每天那一个小动作，先小到不可能失败。',
  ];

  static const List<String> _dataNotes = <String>[
    '默认全部保存在本机（Hive），不联网也能完整使用。',
    '在「账号管理」登录后可在手机与电脑间同步；同步协议带数据版本闸门，旧客户端不会覆盖新结构。AI 密钥存在系统安全存储。',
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
                  '把「方向 → 能力树 → 行动 → 项目 → 时间 → 学习 → 习惯 → 复盘」串成闭环；能力用掌握度与证据表达，而不是任务完成数。',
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
