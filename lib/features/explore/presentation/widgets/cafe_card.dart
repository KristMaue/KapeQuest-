import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/errors.dart';
import '../../../../core/utils/geo.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../shared/models/cafe.dart';
import '../../../../shared/models/passport.dart';
import '../../../../shared/widgets/cafe_widgets.dart';
import '../../../../shared/widgets/celebrate.dart';
import '../../../discovery/application/cafe_service.dart';
import '../../../favorites/favorite_service.dart';
import '../../../passport/application/passport_services.dart';

/// "Salinas Drive, Lahug, Cebu City" -> "Lahug".
String? cafeArea(String address) {
  final parts = address.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
  if (parts.isEmpty) return null;
  if (parts.length == 1) return parts.first;
  return parts[parts.length - 2];
}

/// "Lahug · Wi-Fi · Outlets · 24/7" for card subtitles.
String cafeMetaLine(Cafe cafe, {bool includeOpen = false}) {
  return [
    cafeArea(cafe.address),
    if (includeOpen) cafe.statusAt(DateTime.now()).isOpen ? 'Open now' : 'Closed',
    for (final a in Amenity.values)
      if (cafe.hasAmenity(a)) a.label,
    if (cafe.is24h) '24/7',
  ].whereType<String>().join(' · ');
}

/// Figma "Feed Card": photo with favourite + open status, then the meta
/// line, name and the café's standing this week. Tapping opens the café.
class CafeCard extends ConsumerWidget {
  const CafeCard({super.key, required this.view});
  final CafeView view;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cafe = view.cafe;
    final stamp = ref.watch(myStampsProvider).value?[cafe.id];
    final distance = view.distanceM == null ? null : Geo.formatDistance(view.distanceM!);

    return Semantics(
      button: true,
      label: '${cafe.name}${cafe.verified ? ', verified' : ''}${distance == null ? '' : ', $distance away'}',
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: Radii.card, side: const BorderSide(color: AppColors.latte)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            Haptics.tap();
            context.push(Routes.cafe(cafe.id));
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                children: [
                  Hero(
                    tag: 'cafe-cover-${cafe.id}',
                    child: CafeCover(url: cafe.coverUrl, height: 176, width: double.infinity),
                  ),
                  Positioned(left: 12, top: 12, child: FavoriteButton(cafeId: cafe.id, cafeName: cafe.name)),
                  Positioned(right: 12, top: 12, child: OpenDistanceChip(cafe: cafe, distance: distance)),
                  if (cafe.isSample) const Positioned(left: 12, bottom: 12, child: SampleTag()),
                ],
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            cafeMetaLine(cafe),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, height: 18 / 12, letterSpacing: 0.1, color: AppColors.inkMuted),
                          ),
                        ),
                        SvgPicture.asset('assets/figma/chevron_right.svg', width: 18, height: 18),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  cafe.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w600, color: AppColors.ink),
                                ),
                              ),
                              if (cafe.verified) ...[const SizedBox(width: 4), const VerifiedMark(size: 15)],
                            ],
                          ),
                        ),
                        if (_standing(view, stamp).isNotEmpty) ...[
                          const SizedBox(width: Space.xs),
                          Text(_standing(view, stamp), style: _standingStyle),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static const _standingStyle = TextStyle(
    fontSize: 12,
    height: 16 / 12,
    letterSpacing: 0.1,
    fontWeight: FontWeight.w500,
    color: AppColors.roast,
  );

  /// Real data in the slot Figma uses for a star rating (KapeQuest has no
  /// ratings): weekly rank first, then the user's stamp at this café.
  static String _standing(CafeView v, Stamp? stamp) {
    if (v.isCafeOfWeek) return 'Café of the Week';
    if (v.weeklyRank != null) return '#${v.weeklyRank} this week';
    return switch (stamp?.state) {
      StampState.gold => 'Gold stamp',
      StampState.visit => 'Visited',
      null => '',
    };
  }
}

/// "Open · 350 m" / "Closed · 1.4 km" chip over a café photo.
class OpenDistanceChip extends StatelessWidget {
  const OpenDistanceChip({super.key, required this.cafe, this.distance});
  final Cafe cafe;
  final String? distance;

  @override
  Widget build(BuildContext context) {
    final open = cafe.statusAt(DateTime.now()).isOpen;
    final label = [open ? 'Open' : 'Closed', ?distance].join(' · ');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: open ? AppColors.sageSoft : AppColors.terracottaSoft,
        borderRadius: const BorderRadius.all(Radii.pill),
        border: Border.all(color: open ? AppColors.sageBorder : AppColors.terracottaBorder),
        boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: open ? AppColors.sage : AppColors.terracotta, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              height: 16 / 12,
              letterSpacing: 0.1,
              fontWeight: FontWeight.w500,
              color: open ? AppColors.sageInk : AppColors.terracottaInk,
            ),
          ),
        ],
      ),
    );
  }
}

/// Round heart toggle (Figma favourite button); updates instantly
/// (optimistic, queued offline by Firestore).
class FavoriteButton extends ConsumerWidget {
  const FavoriteButton({super.key, required this.cafeId, this.cafeName, this.onDark = false});
  final String cafeId;
  final String? cafeName;
  final bool onDark;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isFav = ref.watch(favoritesProvider).value?.contains(cafeId) ?? false;
    return Tooltip(
      message: isFav ? 'Remove from favorites' : 'Add to favorites',
      child: Semantics(
        button: true,
        toggled: isFav,
        label: isFav ? 'Remove from favorites' : 'Add to favorites',
        excludeSemantics: true,
        child: Material(
          color: isFav ? AppColors.terracottaSoft : Colors.white.withValues(alpha: 0.9),
          shape: CircleBorder(side: isFav ? const BorderSide(color: AppColors.terracottaBorder) : BorderSide.none),
          elevation: 0,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () async {
              Haptics.toggle();
              try {
                final now = await ref.read(favoriteServiceProvider).toggle(cafeId, isFavorite: isFav, cafeName: cafeName);
                if (context.mounted) showSnack(context, now ? 'Saved to favorites' : 'Removed from favorites');
              } catch (e) {
                if (context.mounted) showSnack(context, friendlyError(e), error: true);
              }
            },
            child: SizedBox(
              width: 36,
              height: 36,
              child: Center(
                child: AnimatedSwitcher(
                  duration: Motion.fast,
                  transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                  child: SvgPicture.asset(
                    isFav ? 'assets/figma/heart_filled.svg' : 'assets/figma/heart_outline.svg',
                    key: ValueKey(isFav),
                    width: 19,
                    height: 19,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
