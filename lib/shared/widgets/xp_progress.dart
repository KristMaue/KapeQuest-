import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../models/levels.dart';

/// "Level 4: Barista Master" with an animated bar to the next level.
class XpProgress extends StatelessWidget {
  const XpProgress({super.key, required this.xp});
  final int xp;

  @override
  Widget build(BuildContext context) {
    final level = Levels.forXp(xp);
    final next = Levels.next(xp);
    final small = Theme.of(context).textTheme.bodySmall;
    return Semantics(
      label: 'Level ${level.level}, ${level.title}. $xp XP'
          '${next == null ? '' : ', ${next.minXp - xp} XP to level ${next.level}'}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Level ${level.level}: ${level.title}',
                  style: AppTypography.title.copyWith(fontSize: 17),
                ),
              ),
              Text('$xp XP', style: AppTypography.index),
            ],
          ),
          const SizedBox(height: Space.xs),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: Levels.progress(xp)),
            duration: Motion.slow,
            curve: Motion.curve,
            builder: (context, v, _) => ClipRRect(
              borderRadius: const BorderRadius.all(Radii.pill),
              child: LinearProgressIndicator(
                value: v,
                minHeight: 8,
                color: AppColors.gold,
                backgroundColor: AppColors.latte,
              ),
            ),
          ),
          const SizedBox(height: Space.xxs),
          Text(
            next == null ? 'Top level reached' : '${next.minXp - xp} XP to ${next.title}',
            style: small,
          ),
        ],
      ),
    );
  }
}
