import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../features/gallery/gallery_service.dart';
import '../../core/theme/app_spacing.dart';
import '../models/cafe.dart';
import '../models/passport.dart';

/// Café photo, or a warm placeholder when the café has no photo yet.
///
/// [url] is an admin-uploaded cover. Without one, [storagePath] (a public
/// quest photo, see Cafe.coverPhotoPath) is shown instead.
class CafeCover extends ConsumerWidget {
  const CafeCover({super.key, required this.url, this.storagePath, this.height, this.width, this.radius = BorderRadius.zero, this.iconSize = 36});
  final String? url;
  final String? storagePath;
  final double? height;
  final double? width;
  final BorderRadius radius;
  final double iconSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = storagePath;
    final url = this.url ?? (path == null ? null : ref.watch(photoUrlProvider(path)).value);
    final placeholder = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: AppColors.coverPlaceholder,
        ),
      ),
      child: Center(child: Icon(Icons.local_cafe_rounded, color: AppColors.roast.withValues(alpha: 0.55), size: iconSize)),
    );
    return ClipRRect(
      borderRadius: radius,
      child: SizedBox(
        height: height,
        width: width,
        child: url == null
            ? placeholder
            : CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                memCacheWidth: 900,
                fadeInDuration: Motion.base,
                placeholder: (_, _) => placeholder,
                errorWidget: (_, _, _) => placeholder,
              ),
      ),
    );
  }
}

/// Small pill label.
class Pill extends StatelessWidget {
  // ignore: prefer_initializing_formals
  const Pill({super.key, required this.label, this.icon, Color? color, this.filled = false, this.dense = false}) : _color = color;
  final String label;
  final IconData? icon;
  final Color? _color;
  Color get color => _color ?? AppColors.roast;
  final bool filled;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final fg = filled ? Colors.white : color;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: dense ? 7 : 9, vertical: dense ? 2 : 4),
      decoration: BoxDecoration(
        color: filled ? color : color.withValues(alpha: 0.10),
        borderRadius: const BorderRadius.all(Radii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: dense ? 12 : 14, color: fg), const SizedBox(width: 4)],
          Text(label, style: TextStyle(fontSize: dense ? 10.5 : 11.5, fontWeight: FontWeight.w600, color: fg)),
        ],
      ),
    );
  }
}

/// "Verified" seal next to café names (amenities checked by an admin).
class VerifiedMark extends StatelessWidget {
  const VerifiedMark({super.key, this.size = 16});
  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: 'Verified café: amenities checked by KapeQuest',
        child: Icon(Icons.verified_rounded, size: size, color: AppColors.sage, semanticLabel: 'Verified'),
      );
}

/// Marks fictional development data so it's never mistaken for real cafés.
class SampleTag extends StatelessWidget {
  const SampleTag({super.key});

  @override
  Widget build(BuildContext context) => Tooltip(
        message: 'Fictional sample data for development. Not a real café.',
        child: Pill(label: 'SAMPLE', color: AppColors.warning, dense: true),
      );
}

class AmenityRow extends StatelessWidget {
  const AmenityRow({super.key, required this.cafe, this.dense = true});
  final Cafe cafe;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final items = [
      for (final a in Amenity.values)
        if (cafe.hasAmenity(a)) Pill(label: a.label, icon: a.icon, color: AppColors.roast, dense: dense),
      if (cafe.is24h) Pill(label: '24/7', icon: Icons.nightlight_outlined, color: AppColors.roast, dense: dense),
    ];
    if (items.isEmpty) {
      return Text('No amenities listed', style: Theme.of(context).textTheme.bodySmall);
    }
    return Wrap(spacing: 6, runSpacing: 6, children: items);
  }
}

class OpenStatusLabel extends StatelessWidget {
  const OpenStatusLabel({super.key, required this.cafe, this.style});
  final Cafe cafe;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final s = cafe.statusAt(DateTime.now());
    final color = !s.known ? AppColors.inkMuted : (s.isOpen ? AppColors.success : AppColors.error);
    return Text(
      s.label,
      overflow: TextOverflow.ellipsis,
      style: (style ?? Theme.of(context).textTheme.bodySmall)?.copyWith(color: color, fontWeight: FontWeight.w600),
    );
  }
}

/// Circular café stamp. Gold for a completed quest, roast ink for a
/// visit, dashed outline when not yet collected.
class StampSeal extends StatelessWidget {
  const StampSeal({super.key, required this.state, this.size = 44, this.label});
  final StampState? state;
  final double size;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final gold = state == StampState.gold;
    final visit = state == StampState.visit;
    final color = gold ? AppColors.gold : (visit ? AppColors.roast : AppColors.inkFaint);
    final semantic = gold ? 'Gold stamp' : (visit ? 'Visit stamp' : 'No stamp yet');
    return Semantics(
      label: label ?? semantic,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: gold
              ? RadialGradient(colors: [Color(0xFFF1D58A), AppColors.gold, AppColors.goldDeep], stops: [0, 0.6, 1])
              : null,
          color: gold ? null : (visit ? AppColors.roast.withValues(alpha: 0.08) : Colors.transparent),
          border: Border.all(color: color, width: state == null ? 1.2 : 2),
          boxShadow: gold ? const [BoxShadow(color: Color(0x55C9A04E), blurRadius: 10)] : null,
        ),
        child: Icon(
          gold ? Icons.workspace_premium_rounded : (visit ? Icons.local_cafe_rounded : Icons.local_cafe_outlined),
          size: size * 0.5,
          color: gold ? Colors.white : color,
        ),
      ),
    );
  }
}

/// Compact text describing a stamp state for cards and sheets.
class StampStatus extends StatelessWidget {
  const StampStatus({super.key, required this.stamp});
  final Stamp? stamp;

  @override
  Widget build(BuildContext context) {
    final s = stamp?.state;
    final (label, color) = switch (s) {
      StampState.gold => ('Gold stamp', AppColors.goldDeep),
      StampState.visit => ('Visit stamp', AppColors.roast),
      null => ('Not visited', AppColors.inkFaint),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        StampSeal(state: s, size: 20),
        const SizedBox(width: 5),
        Text(label, style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color, fontWeight: FontWeight.w600)),
      ],
    );
  }
}
