import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';

/// Figma section title (18pt semibold) with an optional "See all" action.
/// reference designs ("NEARBY CAFÉS ........ See all").
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.actionLabel = 'See all', this.onAction, this.padding = Space.page});

  final String title;
  final String actionLabel;
  final VoidCallback? onAction;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(child: Text(title, style: const TextStyle(fontSize: 18, height: 24 / 18, fontWeight: FontWeight.w600, color: AppColors.ink))),
          if (onAction != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: Space.xs),
                foregroundColor: AppColors.roast,
                textStyle: Theme.of(context).textTheme.labelMedium,
              ),
              child: Text(actionLabel),
            ),
        ],
      ),
    );
  }
}
