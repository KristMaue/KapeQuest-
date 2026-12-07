import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';

/// Page title in the Figma header style (24pt DM Sans bold + 12pt subtitle).
/// as in the reference screens ("Discover Coffee / Explore. Learn. Connect.").
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.subtitle, this.actions = const []});
  final String title;
  final String? subtitle;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.sm, Space.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontFamily: AppTypography.sans, fontSize: 24, height: 30 / 24, fontWeight: FontWeight.w700, color: AppColors.ink)),
                if (subtitle != null) ...[
                  const SizedBox(height: Space.xxs),
                  Text(subtitle!, style: const TextStyle(fontSize: 12, height: 16 / 12, letterSpacing: 0.1, fontWeight: FontWeight.w500, color: AppColors.inkMuted)),
                ],
              ],
            ),
          ),
          ...actions,
        ],
      ),
    );
  }
}
