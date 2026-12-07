import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';

/// A shimmering placeholder block shown while data loads.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.width, this.height = 14, this.radius = Radii.sm, this.circle = false});
  final double? width;
  final double height;
  final Radius radius;
  final bool circle;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value * 3 - 1;
          return Container(
            width: widget.width,
            height: widget.height,
            decoration: BoxDecoration(
              shape: widget.circle ? BoxShape.circle : BoxShape.rectangle,
              borderRadius: widget.circle ? null : BorderRadius.all(widget.radius),
              gradient: LinearGradient(
                begin: Alignment(t - 1, 0),
                end: Alignment(t + 1, 0),
                colors: const [AppColors.foam, AppColors.latte, AppColors.foam],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Placeholder shaped like a café card.
class CafeCardSkeleton extends StatelessWidget {
  const CafeCardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading café',
      child: Container(
        decoration: const BoxDecoration(color: AppColors.surface, borderRadius: Radii.card, boxShadow: Shadows.soft),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Skeleton(height: 140, width: double.infinity, radius: Radii.md),
            Padding(
              padding: EdgeInsets.all(Space.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Skeleton(width: 180, height: 18),
                  SizedBox(height: Space.xs),
                  Skeleton(width: 120),
                  SizedBox(height: Space.sm),
                  Row(children: [Skeleton(width: 60, height: 24), SizedBox(width: Space.xs), Skeleton(width: 60, height: 24)]),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A list of [count] skeleton rows built by [builder].
class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, this.count = 3, this.builder, this.padding = Space.page});
  final int count;
  final WidgetBuilder? builder;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Column(
        children: [
          for (var i = 0; i < count; i++) ...[
            builder?.call(context) ?? const CafeCardSkeleton(),
            const SizedBox(height: Space.md),
          ],
        ],
      ),
    );
  }
}
