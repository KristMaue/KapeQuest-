import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'kq_svg.dart';
import '../../core/routing/routes.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import 'wordmark.dart';

/// White brand bar: logo + wordmark (Figma "App Brand Header").
class BrandBar extends StatelessWidget {
  const BrandBar({super.key, this.trailing});
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(color: AppColors.surface, border: Border(bottom: BorderSide(color: AppColors.latte))),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.md, 10, Space.md, 11),
          child: Row(children: [const BrandMark(logoSize: 36), const Spacer(), ?trailing]),
        ),
      ),
    );
  }
}

/// Figma "Contextual Header": round back button, centred title + subtitle,
/// and an optional 44px action on the right.
class SubHeader extends StatelessWidget {
  const SubHeader({super.key, required this.title, this.subtitle, this.action, this.safeTop = true, this.onBack});
  final String title;
  final String? subtitle;
  final Widget? action;

  /// False when a [BrandBar] above already handles the status bar inset.
  final bool safeTop;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(color: AppColors.surface, border: Border(bottom: BorderSide(color: AppColors.latte))),
      child: SafeArea(
        top: safeTop,
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.md, 12, Space.md, 13),
          child: Row(
            children: [
              RoundIconButton(
                tooltip: 'Back',
                onTap: onBack ?? () => context.canPop() ? context.pop() : context.go(Routes.explore),
                child: KqSvg('assets/figma/back_small.svg', width: 20, height: 20),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.xs),
                  child: Column(
                    children: [
                      Text(title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w600, color: AppColors.ink)),
                      if (subtitle != null)
                        Text(subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 12, height: 16 / 12, letterSpacing: 0.1, fontWeight: FontWeight.w500, color: AppColors.inkMuted)),
                    ],
                  ),
                ),
              ),
              action ?? const SizedBox(width: 44, height: 44),
            ],
          ),
        ),
      ),
    );
  }
}

/// 44px round button: parchment with a light border by default, or the
/// dark espresso style for primary actions.
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({super.key, required this.tooltip, required this.onTap, required this.child, this.dark = false, this.size = 44});
  final String tooltip;
  final VoidCallback? onTap;
  final Widget child;
  final bool dark;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        child: Material(
          color: dark ? AppColors.roast : AppColors.parchment,
          shape: CircleBorder(side: dark ? BorderSide.none : BorderSide(color: AppColors.latte)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: onTap, child: SizedBox(width: size, height: size, child: Center(child: child))),
        ),
      ),
    );
  }
}
