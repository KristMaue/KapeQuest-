import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../features/gallery/gallery_service.dart';
import '../models/passport.dart';
import 'skeleton.dart';

/// Image from Cloud Storage. The download URL is requested only if storage
/// rules allow this user to read the file (private photos stay private).
class StorageImage extends ConsumerWidget {
  const StorageImage({super.key, required this.path, this.fit = BoxFit.cover, this.memCacheWidth = 700});
  final String path;
  final BoxFit fit;
  final int memCacheWidth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = ref.watch(photoUrlProvider(path));
    return url.when(
      loading: () => const Skeleton(height: double.infinity, width: double.infinity, radius: Radius.zero),
      error: (_, _) => const ColoredBox(
        color: AppColors.foam,
        child: Center(child: Icon(Icons.lock_outline_rounded, color: AppColors.inkFaint)),
      ),
      data: (u) => CachedNetworkImage(
        imageUrl: u,
        fit: fit,
        memCacheWidth: memCacheWidth,
        placeholder: (_, _) => const Skeleton(height: double.infinity, width: double.infinity, radius: Radius.zero),
        errorWidget: (_, _, _) => const ColoredBox(color: AppColors.foam, child: Icon(Icons.broken_image_outlined)),
      ),
    );
  }
}

class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.name, this.url, this.radius = 28});
  final String name;
  final String? url;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase();
    return CircleAvatar(
      radius: radius,
      backgroundColor: AppColors.latte,
      foregroundImage: url == null ? null : CachedNetworkImageProvider(url!),
      child: Text(initial, style: AppTypography.headline.copyWith(color: AppColors.roast, fontSize: radius * 0.9)),
    );
  }
}

/// Badge artwork: bundled art for `asset:<name>`, else a Material icon.
class BadgeIcon extends StatelessWidget {
  const BadgeIcon({super.key, required this.badge, this.size = 56, this.earned = true});
  final BadgeDef? badge;
  final double size;
  final bool earned;

  static const _icons = <String, IconData>{
    'palette': Icons.palette_rounded,
    'local_cafe': Icons.local_cafe_rounded,
    'search': Icons.search_rounded,
    'schedule': Icons.schedule_rounded,
    'wb_twilight': Icons.wb_twilight_rounded,
    'looks': Icons.looks_rounded,
    'explore': Icons.explore_rounded,
    'directions_walk': Icons.directions_walk_rounded,
    'brush': Icons.brush_rounded,
    'workspace_premium': Icons.workspace_premium_rounded,
    'people': Icons.people_rounded,
    'star': Icons.star_rounded,
  };

  static const iconKeys = ['palette', 'local_cafe', 'search', 'schedule', 'wb_twilight', 'looks', 'explore',
    'directions_walk', 'brush', 'workspace_premium', 'people', 'star', 'asset:night_owl', 'asset:social_butterfly',
    'asset:it_park_regular', 'asset:busay_climber'];

  @override
  Widget build(BuildContext context) {
    final b = badge;
    final rare = b?.isRare ?? false;
    final ring = rare ? AppColors.gold : AppColors.sage;
    Widget inner;
    if (b != null && b.icon.startsWith('asset:')) {
      inner = ClipOval(
        child: Image.asset('assets/badges/${b.icon.substring(6)}.png', fit: BoxFit.cover, width: size, height: size,
            errorBuilder: (_, _, _) => Icon(Icons.emoji_events_rounded, color: ring, size: size * 0.5)),
      );
    } else {
      inner = Icon(_icons[b?.icon] ?? Icons.emoji_events_rounded, color: earned ? Colors.white : AppColors.inkFaint, size: size * 0.48);
    }
    final circle = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: earned ? (rare ? AppColors.goldDeep : AppColors.success) : AppColors.foam,
        border: Border.all(color: earned ? ring : AppColors.latte, width: 2.5),
        boxShadow: earned && rare ? const [BoxShadow(color: Color(0x44C9A04E), blurRadius: 12)] : null,
      ),
      child: Center(child: inner),
    );
    return earned
        ? circle
        // A greyscale matrix rather than a blend-mode filter: Impeller on some
        // Android GPUs applies BlendMode.saturation to the whole screen.
        : ColorFiltered(colorFilter: const ColorFilter.matrix(_greyscale), child: Opacity(opacity: 0.5, child: circle));
  }

  static const _greyscale = <double>[
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0.2126, 0.7152, 0.0722, 0, 0,
    0, 0, 0, 1, 0,
  ];
}
