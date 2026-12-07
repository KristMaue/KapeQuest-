import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/errors.dart';
import '../../core/utils/geo.dart';
import '../../core/utils/haptics.dart';
import '../../shared/models/cafe.dart';
import '../../shared/models/levels.dart';
import '../../shared/models/passport.dart';
import '../../shared/widgets/cafe_widgets.dart';
import '../../shared/widgets/celebrate.dart';
import '../../shared/widgets/state_views.dart';
import '../../shared/widgets/sub_header.dart';
import '../authentication/application/auth_providers.dart';
import '../discovery/application/cafe_service.dart';
import '../discovery/application/location_service.dart';
import '../explore/presentation/widgets/cafe_card.dart';
import '../notifications/notification_service.dart';
import '../passport/application/passport_services.dart';
import 'check_in_service.dart';

enum _Phase { locating, within, outOfRange, success }

/// Figma "GPS Check-In": shows the café, the user's estimated distance against
/// the check-in radius, and the eligibility checks before calling the server.
/// The distance here is a phone estimate; the checkIn function re-verifies it
/// and rejects mocked locations.
class CheckInScreen extends ConsumerStatefulWidget {
  const CheckInScreen({super.key, required this.cafeId});
  final String cafeId;

  @override
  ConsumerState<CheckInScreen> createState() => _CheckInScreenState();
}

class _CheckInScreenState extends ConsumerState<CheckInScreen> {
  bool _busy = false;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _locate());
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    try {
      final access = await ref.read(userLocationProvider.notifier).enable();
      if (!mounted) return;
      if (access == LocationAccess.deniedForever || access == LocationAccess.serviceOff) {
        final open = await confirm(
          context,
          title: access == LocationAccess.serviceOff ? 'Location is off' : 'Location is blocked',
          message: 'Check-ins need your GPS location to confirm you’re at the café.',
          confirmLabel: 'Open Settings',
        );
        if (open) await ref.read(locationServiceProvider).openSettings(access);
      }
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _checkIn(Cafe cafe) async {
    setState(() => _busy = true);
    try {
      final r = await ref.read(checkInServiceProvider).checkIn(cafe.id);
      if (!mounted) return;
      if (r.newStamp) {
        await celebrate(
          context,
          title: 'Visit stamp collected!',
          message: '${cafe.name} is now in your passport.',
          hero: const StampSeal(state: StampState.visit, size: 84),
          rewards: [
            RewardLine(Icons.bolt_rounded, '+${r.xpAwarded} XP', color: AppColors.terracotta),
            if (r.levelUp) RewardLine(Icons.trending_up_rounded, 'Level up: ${r.levelTitle}', color: AppColors.success),
            if (r.activeQuestTitle != null) RewardLine(Icons.flag_rounded, 'Quest ready: ${r.activeQuestTitle}'),
          ],
          buttonLabel: r.activeQuestTitle != null ? 'See the quest' : 'Nice!',
        );
        if (mounted) await askForPushIfUseful(context, ref);
      } else {
        Haptics.success();
        showSnack(context, 'Checked in! This café is already in your passport.');
      }
      if (mounted) context.pop(r.activeQuestTitle != null ? 'quest' : null);
    } catch (e) {
      if (!mounted) return;
      final msg = friendlyError(e);
      showSnack(context, msg, error: true);
      if (msg.contains('Settings')) {
        final open = await confirm(context, title: 'Location is blocked', message: msg, confirmLabel: 'Open Settings');
        if (open) await ref.read(locationServiceProvider).openSettings(LocationAccess.deniedForever);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cafeAsync = ref.watch(cafeProvider(widget.cafeId));
    final xp = ref.watch(currentUserProvider).value?.xp;
    return cafeAsync.when(
      loading: () => const Scaffold(body: LoadingView()),
      error: (e, _) => Scaffold(appBar: AppBar(), body: ErrorView(message: friendlyError(e))),
      data: (cafe) {
        if (cafe == null) {
          return Scaffold(appBar: AppBar(), body: const EmptyView(icon: Icons.storefront_outlined, title: 'Café unavailable', message: 'This café was removed.'));
        }
        final loc = ref.watch(userLocationProvider).value;
        final distance = cafe.distanceFrom(loc?.lat, loc?.lng);
        final checkedIn = ref.watch(checkedInTodayProvider(cafe.id)).value ?? false;
        final stamp = ref.watch(myStampsProvider).value?[cafe.id];
        final radius = cafe.checkInRadiusM.toDouble();
        final phase = checkedIn
            ? _Phase.success
            : (distance == null ? _Phase.locating : (distance <= radius ? _Phase.within : _Phase.outOfRange));

        return Scaffold(
          body: Column(
            children: [
              SubHeader(
                title: 'GPS Check-In',
                subtitle: [cafe.name, ?cafeArea(cafe.address)].join(' · '),
                action: xp == null ? null : _XpChip(xp: xp),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(Space.md),
                  children: [
                    _PhaseBar(phase: phase, radius: cafe.checkInRadiusM),
                    const SizedBox(height: Space.md),
                    _CafeSummary(cafe: cafe),
                    const SizedBox(height: Space.md),
                    _RadiusView(cafe: cafe, userLat: loc?.lat, userLng: loc?.lng, distance: distance, locating: _locating),
                    const SizedBox(height: Space.md),
                    _Eligibility(
                      phase: phase,
                      distance: distance,
                      radius: cafe.checkInRadiusM,
                      checkedIn: checkedIn,
                      locating: _locating,
                    ),
                    const SizedBox(height: Space.lg),
                    _CheckInButton(
                      label: switch (phase) {
                        _Phase.success => 'Checked in today',
                        _Phase.outOfRange => 'Out of range · Refresh location',
                        _ => stamp == null ? 'Check In Here (+${XpRewards.firstCheckIn} XP)' : 'Check In Here',
                      },
                      busy: _busy || (_locating && phase == _Phase.locating),
                      onTap: switch (phase) {
                        _Phase.success => null,
                        _Phase.outOfRange => _locate,
                        // While locating, the server still verifies the fix it takes itself.
                        _ => () => _checkIn(cafe),
                      },
                    ),
                    const SizedBox(height: Space.sm),
                    const Text(
                      'Your phone’s distance is an estimate. KapeQuest’s server confirms your location when you check in.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, height: 18 / 12, letterSpacing: 0.1, color: AppColors.inkMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _XpChip extends StatelessWidget {
  const _XpChip({required this.xp});
  final int xp;

  @override
  Widget build(BuildContext context) => Semantics(
        label: '$xp XP',
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.parchment,
            borderRadius: const BorderRadius.all(Radii.pill),
            border: Border.all(color: AppColors.latte),
          ),
          child: Text('$xp XP', style: const TextStyle(fontFamily: AppTypography.mono, fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.ink)),
        ),
      );
}

/// Figma status segments: the current state is highlighted (not tappable).
class _PhaseBar extends StatelessWidget {
  const _PhaseBar({required this.phase, required this.radius});
  final _Phase phase;
  final int radius;

  @override
  Widget build(BuildContext context) {
    final items = [
      (label: 'Within $radius m', on: phase == _Phase.within),
      (label: 'Out of Range', on: phase == _Phase.outOfRange),
      (label: 'Success', on: phase == _Phase.success),
    ];
    return Semantics(
      label: 'Status: ${phase == _Phase.locating ? 'Finding your location' : items.firstWhere((i) => i.on).label}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: AppColors.parchment,
          borderRadius: const BorderRadius.all(Radii.pill),
          border: Border.all(color: AppColors.latte),
        ),
        child: Row(
          children: [
            for (final i in items)
              Expanded(
                child: AnimatedContainer(
                  duration: Motion.base,
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: i.on ? AppColors.roast : Colors.transparent, borderRadius: const BorderRadius.all(Radii.pill)),
                  child: Text(i.label,
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, letterSpacing: 0.1, color: i.on ? Colors.white : AppColors.inkMuted)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CafeSummary extends StatelessWidget {
  const _CafeSummary({required this.cafe});
  final Cafe cafe;

  @override
  Widget build(BuildContext context) {
    final s = cafe.statusAt(DateTime.now());
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.card, border: Border.all(color: AppColors.latte)),
      child: Row(
        children: [
          CafeCover(url: cafe.coverUrl, width: 56, height: 56, radius: const BorderRadius.all(Radius.circular(12)), iconSize: 22),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(cafe.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 18, height: 24 / 18, fontWeight: FontWeight.w600, color: AppColors.ink)),
                Text(
                  [?cafeArea(cafe.address), s.label].join(' · '),
                  maxLines: 2,
                  style: const TextStyle(fontSize: 12, height: 18 / 12, letterSpacing: 0.1, color: AppColors.inkMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Schematic of the check-in radius with the café at the centre and the
/// user's estimated position (real bearing and distance, not a map).
class _RadiusView extends StatelessWidget {
  const _RadiusView({required this.cafe, required this.userLat, required this.userLng, required this.distance, required this.locating});
  final Cafe cafe;
  final double? userLat, userLng;
  final double? distance;
  final bool locating;

  @override
  Widget build(BuildContext context) {
    final radius = cafe.checkInRadiusM.toDouble();
    Offset? user; // in metres, x east / y south
    if (cafe.hasLocation && userLat != null && userLng != null) {
      final dx = (userLng! - cafe.lng!) * 111320 * math.cos(cafe.lat! * math.pi / 180);
      final dy = -(userLat! - cafe.lat!) * 110540;
      user = Offset(dx, dy);
    }
    return Container(
      height: 210,
      decoration: BoxDecoration(color: AppColors.foam, borderRadius: Radii.card, border: Border.all(color: AppColors.latte)),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(builder: (context, c) {
        final center = Offset(c.maxWidth / 2, c.maxHeight / 2);
        const ringPx = 62.0; // the radius ring's size on screen
        final scale = ringPx / radius;
        Offset? userPx;
        if (user != null) {
          final v = user * scale;
          // Pin far-away users to the card's edge, keeping their direction.
          final hx = c.maxWidth / 2 - 16, hy = c.maxHeight / 2 - 16;
          final t = math.min(1.0, math.min(v.dx == 0 ? double.infinity : hx / v.dx.abs(), v.dy == 0 ? double.infinity : hy / v.dy.abs()));
          userPx = center + v * t;
        }
        return Stack(
          children: [
            Positioned.fill(child: CustomPaint(painter: _GridPainter())),
            Positioned(
              left: center.dx - ringPx,
              top: center.dy - ringPx,
              child: Container(
                width: ringPx * 2,
                height: ringPx * 2,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.roast.withValues(alpha: 0.06),
                  border: Border.all(color: AppColors.roast, width: 1.5),
                ),
              ),
            ),
            Positioned(
              left: center.dx - 17,
              top: center.dy - 17,
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(color: AppColors.roast, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                child: const Icon(Icons.local_cafe_outlined, size: 17, color: Colors.white),
              ),
            ),
            if (userPx != null) ...[
              Positioned(
                left: userPx.dx - 9,
                top: userPx.dy - 9,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(color: AppColors.caramel, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)),
                ),
              ),
              // Label above or below the dot (away from the edge), never over the café.
              Positioned(
                left: (userPx.dx - 70).clamp(8.0, math.max(8.0, c.maxWidth - 148)),
                width: 140,
                top: userPx.dy > center.dy ? userPx.dy - 40 : userPx.dy + 14,
                child: Center(child: _MapChip(text: 'You · ${Geo.formatDistance(distance!)}')),
              ),
            ],
            Positioned(
              left: 12,
              top: 12,
              child: _MapChip(
                icon: SvgPicture.asset('assets/figma/locate.svg', width: 14, height: 14),
                text: 'Max radius: ${cafe.checkInRadiusM} m',
              ),
            ),
            if (userPx == null)
              Positioned(
                left: 0,
                right: 0,
                bottom: 12,
                child: Center(child: _MapChip(text: locating ? 'Finding your location…' : 'Location unavailable')),
              ),
          ],
        );
      }),
    );
  }
}

class _MapChip extends StatelessWidget {
  const _MapChip({required this.text, this.icon});
  final String text;
  final Widget? icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: const BorderRadius.all(Radii.pill),
          border: Border.all(color: AppColors.latte),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[icon!, const SizedBox(width: 6)],
          Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, letterSpacing: 0.1, color: AppColors.ink)),
        ]),
      );
}

class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = AppColors.latte.withValues(alpha: 0.5)
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 28) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
    }
    for (var y = 0.0; y < size.height; y += 28) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Eligibility extends StatelessWidget {
  const _Eligibility({required this.phase, required this.distance, required this.radius, required this.checkedIn, required this.locating});
  final _Phase phase;
  final double? distance;
  final int radius;
  final bool checkedIn;
  final bool locating;

  @override
  Widget build(BuildContext context) {
    final (chip, chipColor) = switch (phase) {
      _Phase.within => ('Ready', AppColors.roast),
      _Phase.outOfRange => ('Too far', AppColors.error),
      _Phase.success => ('Done', AppColors.success),
      _Phase.locating => (locating ? 'Locating' : 'Waiting', AppColors.inkMuted),
    };
    const mono = TextStyle(fontFamily: AppTypography.mono, fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.roast);
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.card, border: Border.all(color: AppColors.latte)),
      child: Column(
        children: [
          Row(children: [
            const Expanded(child: Text('Eligibility Check', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.ink))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(color: chipColor, borderRadius: const BorderRadius.all(Radii.pill)),
              child: Text(chip, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: Colors.white)),
            ),
          ]),
          const SizedBox(height: Space.sm),
          _Row(
            ok: distance == null ? null : distance! <= radius,
            label: 'Distance to cafe',
            value: Text('${distance == null ? '–' : (distance! < 1000 ? '${distance!.round()} m' : Geo.formatDistance(distance!))} / $radius m', style: mono),
          ),
          // Once checked in, the day's one check-in is used, not failed: show it as done.
          _Row(ok: true, label: 'Daily limit (once/day)', value: Text('${checkedIn ? 1 : 0} / 1 today', style: mono)),
          const _Row(
            ok: true,
            shield: true,
            label: 'GPS integrity',
            value: Text('Checked by server', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.roast)),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.ok, required this.label, required this.value, this.shield = false});
  /// Null while unknown (no GPS fix yet): shown as pending, not failed.
  final bool? ok;
  final String label;
  final Widget value;
  final bool shield;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          Icon(
            shield
                ? Icons.shield_outlined
                : switch (ok) { true => Icons.check_circle_outline_rounded, false => Icons.highlight_off_rounded, null => Icons.radio_button_unchecked_rounded },
            size: 20,
            color: switch (ok) { true => AppColors.roast, false => AppColors.error, null => AppColors.inkFaint },
          ),
          const SizedBox(width: Space.sm),
          Expanded(child: Text(label, style: const TextStyle(fontSize: 14, color: AppColors.ink))),
          value,
        ]),
      );
}

class _CheckInButton extends StatelessWidget {
  const _CheckInButton({required this.label, required this.busy, required this.onTap});
  final String label;
  final bool busy;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !busy;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: onTap == null ? AppColors.sage.withValues(alpha: 0.18) : AppColors.roast,
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: enabled
              ? () {
                  Haptics.tap();
                  onTap!();
                }
              : null,
          child: SizedBox(
            height: 52,
            child: Center(
              child: busy
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                  : Row(mainAxisSize: MainAxisSize.min, children: [
                      if (onTap != null)
                        SvgPicture.asset('assets/figma/checkin_pin.svg', width: 18, height: 18)
                      else
                        const Icon(Icons.check_rounded, size: 18, color: AppColors.success),
                      const SizedBox(width: 8),
                      Text(label,
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: onTap == null ? AppColors.success : Colors.white)),
                    ]),
            ),
          ),
        ),
      ),
    );
  }
}
