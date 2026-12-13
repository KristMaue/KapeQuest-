import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../shared/widgets/kq_svg.dart';
import '../../../../core/routing/routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../core/utils/week.dart';
import '../../../../shared/models/cafe.dart';
import '../../../../shared/models/community.dart';
import '../../../../shared/widgets/cafe_widgets.dart';
import 'cafe_card.dart';

/// Figma "Weekly #1 · Cafe of the Week" hero card: the announced winner.
// The hero card is a dark brand panel in both modes, so its gold accents keep
// their light-mode values instead of following the dark palette.
const _goldLight = Color(0xFFF3DC8A);
const _goldSoft = Color(0xFFFAF0CA);
const _goldInk = Color(0xFF4A3B12);

class WinnerBanner extends StatelessWidget {
  const WinnerBanner({super.key, required this.result, this.cafe});
  final WeeklyResult result;
  final Cafe? cafe;

  @override
  Widget build(BuildContext context) {
    final name = cafe?.name ?? result.winnerName ?? 'Café of the Week';
    final photo = cafe?.coverUrl ?? result.winnerPhoto;
    final meta = cafe == null ? PhWeek.rangeLabel(result.weekId) : cafeMetaLine(cafe!, includeOpen: true);
    void open() {
      Haptics.tap();
      context.push(Routes.cafe(result.winnerCafeId!));
    }

    return Semantics(
      button: true,
      label: 'Café of the Week, $name, ${result.winnerPoints} points from ${result.winnerVoters} voters',
      excludeSemantics: true,
      child: HeroCafeCard(
        photo: photo,
        photoPath: cafe?.coverUrl == null ? cafe?.coverPhotoPath : null,
        badge: 'Weekly #1 · Cafe of the Week',
        cornerLabel: '${result.winnerPoints} pts',
        title: name,
        subtitle: meta,
        actionLabel: 'Explore',
        onTap: open,
      ),
    );
  }
}

/// The dark, gold-bordered card used for the weekly winner (and for the
/// "no winner yet" state, without a photo).
class HeroCafeCard extends StatelessWidget {
  const HeroCafeCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.actionLabel,
    required this.onTap,
    this.photo,
    this.photoPath,
    this.badge,
    this.cornerLabel,
    this.showPhoto = true,
  });

  final String? photo;

  /// Community cover (storage path), used when [photo] is null.
  final String? photoPath;
  final String? badge;
  final String? cornerLabel;
  final String title;
  final String subtitle;
  final String actionLabel;
  final VoidCallback onTap;
  final bool showPhoto;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.hero,
        borderRadius: Radii.card,
        border: Border.all(color: _goldLight, width: 2),
        boxShadow: const [
          BoxShadow(color: Color(0x1A000000), blurRadius: 6, spreadRadius: -1, offset: Offset(0, 4)),
          BoxShadow(color: Color(0x1A000000), blurRadius: 4, spreadRadius: -2, offset: Offset(0, 2)),
        ],
      ),
      padding: const EdgeInsets.all(2),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Material(
          color: AppColors.hero,
          child: InkWell(
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (showPhoto)
                  SizedBox(
                    height: 208,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CafeCover(url: photo, storagePath: photoPath, iconSize: 64),
                        const DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              colors: [Color(0xB3240D01), Color(0x00240D01), Color(0x00240D01)],
                              stops: [0, 0.5, 1],
                            ),
                          ),
                        ),
                        if (badge != null) Positioned(left: 12, top: 12, child: _GoldBadge(badge!)),
                        if (cornerLabel != null) Positioned(right: 12, top: 12, child: _CornerLabel(cornerLabel!)),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.all(Space.md),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!showPhoto && badge != null) ...[_GoldBadge(badge!), const SizedBox(height: Space.xs)],
                            Text(
                              title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 18, height: 24 / 18, fontWeight: FontWeight.w600, color: Colors.white),
                            ),
                            Text(
                              subtitle,
                              maxLines: showPhoto ? 1 : 4,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, height: 18 / 12, letterSpacing: 0.1, color: AppColors.peach),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: Space.sm),
                      Container(
                        constraints: const BoxConstraints(minHeight: 44),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: _goldSoft, borderRadius: BorderRadius.all(Radii.pill)),
                        child: Text(
                          actionLabel,
                          style: TextStyle(fontSize: 12, height: 16 / 12, letterSpacing: 0.1, fontWeight: FontWeight.w500, color: _goldInk),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GoldBadge extends StatelessWidget {
  const _GoldBadge(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
      decoration: BoxDecoration(
        color: _goldSoft,
        borderRadius: const BorderRadius.all(Radii.pill),
        border: Border.all(color: AppColors.goldBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          KqSvg('assets/figma/crown.svg', width: 15, height: 15),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(fontSize: 12, height: 16 / 12, letterSpacing: 0.1, fontWeight: FontWeight.w500, color: _goldInk)),
        ],
      ),
    );
  }
}

class _CornerLabel extends StatelessWidget {
  const _CornerLabel(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.hero.withValues(alpha: 0.9),
        borderRadius: const BorderRadius.all(Radii.pill),
        border: Border.all(color: _goldLight),
      ),
      child: Text(label, style: const TextStyle(fontSize: 12, height: 16 / 12, letterSpacing: 0.1, fontWeight: FontWeight.w500, color: Colors.white)),
    );
  }
}
