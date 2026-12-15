import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:strawhut/app/neumorphic_tokens.dart';
import 'package:strawhut/l10n/l10n.dart';
import 'package:strawhut/presentation/widgets/neumorphic_button.dart';
import 'package:strawhut/presentation/widgets/neumorphic_container.dart';
import 'package:strawhut/presentation/widgets/neumorphic_icon.dart';

/// 使用教程对话框
///
/// 展示 StrawHut 应用的核心功能和使用步骤。
/// 包含：创建卡片、加密模式说明、解密卡片、安全提示。
class HelpDialog extends StatelessWidget {
  const HelpDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = NeumorphicTokens.ofContext(context);

    final l10n = AppLocalizations.of(context)!;

    // On Android, use full-screen dialog for better mobile UX
    if (defaultTargetPlatform == TargetPlatform.android) {
      return Dialog.fullscreen(
        backgroundColor: tokens.surface,
        child: Scaffold(
          backgroundColor: tokens.surface,
          appBar: AppBar(
            backgroundColor: tokens.surface,
            foregroundColor: tokens.textPrimary,
            elevation: 0,
            title: Text(
              l10n.guideTitle,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: tokens.textPrimary,
              ),
            ),
            leading: NeumorphicIconButton(
              icon: StrawIcons.close,
              onPressed: () => Navigator.pop(context),
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
            ),
          ),
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.all(tokens.spaceMd),
                    child: _buildGuide(context, l10n),
                  ),
                ),
                // Bottom action button
                Container(
                  padding: EdgeInsets.all(tokens.spaceMd),
                  color: tokens.surface,
                  child: SizedBox(
                    width: double.infinity,
                    child: NeumorphicButton(
                      label: l10n.guideDone,
                      style: NeumorphicButtonStyle.primary,
                      expanded: true,
                      minimumSize: const Size(0, 48),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Desktop Dialog style
    return Dialog(
      backgroundColor: tokens.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(tokens.radiusXLarge),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 标题
              Row(
                children: [
                  NeumorphicIcon(
                    StrawIcons.info,
                    size: 22,
                    color: tokens.inkPrimary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    l10n.guideTitle,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: tokens.textPrimary,
                    ),
                  ),
                ],
              ),
              SizedBox(height: tokens.spaceSm),
              // 教程内容
              Flexible(
                child: SingleChildScrollView(
                  child: _buildGuide(context, l10n),
                ),
              ),
              SizedBox(height: tokens.spaceMd),
              // 关闭按钮
              Align(
                alignment: Alignment.centerRight,
                child: NeumorphicButton(
                  label: l10n.guideDone,
                  style: NeumorphicButtonStyle.primary,
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGuide(BuildContext context, AppLocalizations l10n) {
    final tokens = NeumorphicTokens.ofContext(context);
    final sections = [
      (l10n.guideCreateTitle, l10n.guideCreateBody, StrawIcons.editNote),
      (l10n.guideKeyTitle, l10n.guideKeyBody, StrawIcons.lock),
      (l10n.guideFormatTitle, l10n.guideFormatBody, StrawIcons.image),
      (l10n.guideOpenTitle, l10n.guideOpenBody, StrawIcons.folderOpen),
      (l10n.guideVaultTitle, l10n.guideVaultBody, StrawIcons.password),
      (l10n.guidePrivacyTitle, l10n.guidePrivacyBody, StrawIcons.lock),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildRepoHeader(context),
        for (final (title, body, icon) in sections) ...[
          SizedBox(height: tokens.spaceMd),
          _buildSection(context, title, body, icon),
        ],
        SizedBox(height: tokens.spaceMd),
        SizedBox(height: tokens.spaceXs),
      ],
    );
  }

  Widget _buildSection(
    BuildContext context,
    String title,
    String content,
    String icon,
  ) {
    final tokens = NeumorphicTokens.ofContext(context);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: NeumorphicIcon(
            icon,
            size: 20,
            color: tokens.inkPrimary,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: tokens.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                content,
                style: TextStyle(
                  fontSize: 13,
                  color: tokens.textSecondary,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 构建 GitHub 仓库地址头部
  Widget _buildRepoHeader(BuildContext context) {
    final tokens = NeumorphicTokens.ofContext(context);

    return NeumorphicContainer(
      shape: NeumorphicShape.flat,
      color: tokens.surfaceAlt,
      borderRadius: tokens.radiusSmall,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          NeumorphicIcon(
            StrawIcons.info,
            size: 18,
            color: tokens.inkSecondary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppLocalizations.of(context)!.guideRepository,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: tokens.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                SelectableText(
                  'https://github.com/wuqimotou/StrawHut',
                  style: TextStyle(
                    fontSize: 12,
                    color: tokens.inkSecondary,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
