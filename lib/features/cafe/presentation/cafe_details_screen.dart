import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/kq_svg.dart';
import '../../../core/routing/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/directions.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/geo.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/utils/week.dart';
import '../../../shared/models/cafe.dart';
import '../../../shared/models/levels.dart';
import '../../../shared/models/passport.dart';
import '../../../shared/models/quest.dart';
import '../../../shared/widgets/cafe_widgets.dart';
import '../../../shared/widgets/celebrate.dart';
import '../../../shared/widgets/countdown.dart';
import '../../../shared/widgets/kq_button.dart';
import '../../../shared/widgets/state_views.dart';
import '../../../shared/widgets/sub_header.dart';
import '../../checkin/check_in_service.dart';
import '../../discovery/application/cafe_service.dart';
import '../../discovery/application/location_service.dart';
import '../../explore/presentation/widgets/cafe_card.dart';
import '../../gallery/gallery_service.dart';
import '../../gallery/presentation/cafe_gallery_screen.dart';
import '../../leaderboard/application/vote_service.dart';
import '../../leaderboard/presentation/ballot_sheet.dart';
import '../../passport/application/passport_services.dart';
import '../../quests/application/quest_service.dart';
import '../../reviews/presentation/reviews_section.dart';

/// SDD CafePage, laid out per Figma "Cafe Details": hero photo, an
/// overlapping details sheet, amenities, ambiance photos, gallery and rank
/// tiles, Directions + Check In, then this week's quest and opening hours.
class CafeDetailsScreen extends ConsumerStatefulWidget {
  const CafeDetailsScreen({super.key, required this.cafeId, this.initialTab = 0});
  final String cafeId;

  /// 1 scrolls to the quest card on open (deep links use ?tab=quest).
  final int initialTab;

  @override
  ConsumerState<CafeDetailsScreen> createState() => _CafeDetailsScreenState();
}

class _CafeDetailsScreenState extends ConsumerState<CafeDetailsScreen> {
  final _questKey = GlobalKey();
  final _reviewsKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (widget.initialTab == 1) WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToQuest());
  }

  void _scrollToQuest() {
    final ctx = _questKey.currentContext;
    if (ctx != null) Scrollable.ensureVisible(ctx, duration: Motion.slow, curve: Motion.curve, alignment: 0.1);
  }

  void _scrollToReviews() {
    final ctx = _reviewsKey.currentContext;
    if (ctx != null) Scrollable.ensureVisible(ctx, duration: Motion.slow, curve: Motion.curve, alignment: 0.1);
  }

  Future<void> _openCheckIn(Cafe cafe) async {
    final result = await context.push<String>(Routes.checkIn(cafe.id));
    if (result == 'quest' && mounted) _scrollToQuest();
  }

  Future<void> _openGallery(Cafe cafe) async {
    final result = await context.push<String>(Routes.cafeGallery(cafe.id));
    if (result == galleryAddPhotoResult && mounted) _scrollToQuest();
  }

  Future<void> _directions(Cafe cafe) async {
    if (!cafe.hasLocation) return;
    if (!await openDirections(cafe) && mounted) {
      showSnack(context, 'Couldn’t open a maps app.', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cafeAsync = ref.watch(cafeProvider(widget.cafeId));
    return cafeAsync.when(
      loading: () => const Scaffold(body: LoadingView()),
      error: (e, _) => Scaffold(appBar: AppBar(), body: ErrorView(message: friendlyError(e))),
      data: (cafe) {
        if (cafe == null || !cafe.isActive) {
          return Scaffold(
            appBar: AppBar(),
            body: const EmptyView(icon: Icons.storefront_outlined, title: 'Café unavailable', message: 'This café was removed or is temporarily inactive.'),
          );
        }
        return _buildCafe(context, cafe);
      },
    );
  }

  Widget _buildCafe(BuildContext context, Cafe cafe) {
    final stamp = ref.watch(myStampsProvider).value?[cafe.id];
    final checkedIn = ref.watch(checkedInTodayProvider(cafe.id)).value ?? false;
    final location = ref.watch(userLocationProvider).value;
    final distance = cafe.distanceFrom(location?.lat, location?.lng);
    final now = DateTime.now();
    final status = cafe.statusAt(now);
    final today = cafe.hours[PhWeek.toPht(now).weekday];

    return Scaffold(
      body: Column(
        children: [
          const BrandBar(),
          Expanded(
            child: CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 224,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Hero(tag: 'cafe-cover-${cafe.id}', child: CafeCover(url: cafe.coverUrl, storagePath: cafe.coverPhotoPath, iconSize: 64)),
                        Positioned(
                          left: 12,
                          right: 12,
                          top: 12,
                          child: Row(
                            children: [
                              _HeroButton(
                                tooltip: 'Back',
                                onTap: () => context.canPop() ? context.pop() : context.go(Routes.explore),
                                child: KqSvg('assets/figma/back.svg', width: 20, height: 20),
                              ),
                              const Spacer(),
                              FavoriteButton(cafeId: cafe.id, cafeName: cafe.name),
                            ],
                          ),
                        ),
                        if (cafe.isSample) const Positioned(left: 12, bottom: 32, child: SampleTag()),
                      ],
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Transform.translate(
                    offset: const Offset(0, -20),
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                        border: Border(top: BorderSide(color: AppColors.latte)),
                      ),
                      padding: const EdgeInsets.fromLTRB(Space.md, 17, Space.md, Space.xl),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _TitleBlock(cafe: cafe, stamp: stamp, distance: distance, status: status, today: today, onRating: _scrollToReviews),
                          const SizedBox(height: Space.md),
                          _Amenities(cafe: cafe),
                          if (cafe.photos.length > 1) ...[
                            const SizedBox(height: Space.md),
                            _Ambiance(photos: cafe.photos),
                          ],
                          const SizedBox(height: Space.md),
                          _GalleryAndRank(cafe: cafe, onGallery: () => _openGallery(cafe)),
                          const SizedBox(height: Space.md),
                          Row(
                            children: [
                              _PillAction(
                                label: 'Directions',
                                icon: KqSvg('assets/figma/directions.svg', width: 18, height: 18),
                                onTap: cafe.hasLocation ? () => _directions(cafe) : null,
                              ),
                              const SizedBox(width: Space.xs),
                              Expanded(
                                child: checkedIn
                                    ? const KqButton(label: 'Checked in', done: true, doneLabel: 'Checked in today', onPressed: null, compact: true)
                                    : _PillAction(
                                        label: 'Check In (${cafe.checkInRadiusM} m)',
                                        dark: true,
                                        icon: KqSvg('assets/figma/checkin_pin.svg', width: 18, height: 18),
                                        onTap: () => _openCheckIn(cafe),
                                      ),
                              ),
                            ],
                          ),
                          const SizedBox(height: Space.sm),
                          _StampExplainer(stamp: stamp),
                          const SizedBox(height: Space.lg),
                          KeyedSubtree(
                            key: _questKey,
                            child: _QuestSection(cafe: cafe, checkedIn: checkedIn, onCheckIn: () => _openCheckIn(cafe)),
                          ),
                          const SizedBox(height: Space.lg),
                          KeyedSubtree(key: _reviewsKey, child: ReviewsSection(cafe: cafe)),
                          const SizedBox(height: Space.lg),
                          _AboutSection(cafe: cafe),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 44px translucent-white round button over the hero photo.
class _HeroButton extends StatelessWidget {
  const _HeroButton({required this.tooltip, required this.onTap, required this.child});
  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        excludeSemantics: true,
        child: Material(
          color: Colors.white.withValues(alpha: 0.9),
          shape: const CircleBorder(),
          elevation: 1,
          shadowColor: const Color(0x33000000),
          clipBehavior: Clip.antiAlias,
          child: InkWell(onTap: onTap, child: SizedBox(width: 44, height: 44, child: Center(child: child))),
        ),
      ),
    );
  }
}

final _sectionTitle = TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, color: AppColors.ink);
final _small = TextStyle(fontSize: 12, height: 18 / 12, letterSpacing: 0.1, color: AppColors.inkMuted);
final _smallLink = TextStyle(fontSize: 12, height: 16 / 12, letterSpacing: 0.1, fontWeight: FontWeight.w500, color: AppColors.roast);

/// Name + standing chip, address · distance, open status · today's hours.
class _TitleBlock extends ConsumerWidget {
  const _TitleBlock({required this.cafe, required this.stamp, required this.distance, required this.status, required this.today, required this.onRating});
  final Cafe cafe;
  final Stamp? stamp;
  final double? distance;
  final OpenStatus status;
  final DayHours? today;
  final VoidCallback onRating;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rank = (ref.watch(leaderboardProvider).value ?? const []).where((e) => e.cafeId == cafe.id).firstOrNull?.rank;
    // Figma's chip held a star rating; the rating has its own line below, so
    // the chip shows the café's standing this week or the user's stamp.
    final chip = rank != null
        ? '#$rank this week'
        : switch (stamp?.state) {
            StampState.gold => 'Gold stamp',
            StampState.visit => 'Visited',
            null => 'Not visited',
          };
    final hours = cafe.is24h ? 'Open 24 hours' : (today == null ? 'Closed today' : today.toString());
    final statusLine = status.known ? '${status.isOpen ? 'Open now' : 'Closed now'} · $hours' : 'Opening hours not listed yet';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: cafe.name),
                  if (cafe.verified)
                    const WidgetSpan(alignment: PlaceholderAlignment.middle, child: Padding(padding: EdgeInsets.only(left: 6), child: VerifiedMark(size: 18))),
                ]),
                style: TextStyle(fontSize: 24, height: 30 / 24, letterSpacing: -0.2, fontWeight: FontWeight.w700, color: AppColors.ink),
              ),
            ),
            const SizedBox(width: Space.xs),
            Container(
              margin: const EdgeInsets.only(top: 4),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: AppColors.isDark ? AppColors.parchment : const Color(0xFFE9E1D9), borderRadius: const BorderRadius.all(Radii.pill)),
              child: Text(chip, style: TextStyle(fontSize: 12, height: 16 / 12, letterSpacing: 0.1, fontWeight: FontWeight.w500, color: AppColors.inkMuted)),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          [cafe.address.isEmpty ? 'Address not listed' : cafe.address, if (distance != null) '${Geo.formatDistance(distance!)} away'].join(' · '),
          style: TextStyle(fontSize: 14, height: 21 / 14, color: AppColors.inkMuted),
        ),
        const SizedBox(height: 2),
        Align(alignment: Alignment.centerLeft, child: RatingSummaryLine(rating: cafe.rating, onTap: onRating)),
        const SizedBox(height: 2),
        Text(
          statusLine,
          style: TextStyle(
            fontSize: 12,
            height: 16 / 12,
            letterSpacing: 0.1,
            fontWeight: FontWeight.w500,
            color: !status.known ? AppColors.inkMuted : (status.isOpen ? AppColors.roast : AppColors.error),
          ),
        ),
        if (cafe.description.isNotEmpty) ...[
          const SizedBox(height: Space.sm),
          Text(cafe.description, style: TextStyle(fontSize: 14, height: 21 / 14, color: AppColors.ink)),
        ],
      ],
    );
  }
}

/// "Verified Amenities" chips with the Figma icons.
class _Amenities extends StatelessWidget {
  const _Amenities({required this.cafe});
  final Cafe cafe;

  static const _icons = {
    Amenity.wifi: ('assets/figma/amenity_wifi.svg', 'Wi-Fi'),
    Amenity.outlets: ('assets/figma/amenity_outlets.svg', 'Power Outlets'),
    Amenity.quiet: ('assets/figma/amenity_quiet.svg', 'Quiet Study Corner'),
  };

  @override
  Widget build(BuildContext context) {
    final chips = <Widget>[
      for (final a in Amenity.values)
        if (cafe.hasAmenity(a)) _chip(KqSvg(_icons[a]!.$1, width: 15, height: 15), _icons[a]!.$2),
      if (cafe.is24h) _chip(Icon(Icons.nightlight_outlined, size: 15, color: AppColors.roast), 'Open 24/7'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(cafe.verified ? 'Verified Amenities' : 'Amenities (not yet verified)', style: _sectionTitle),
        const SizedBox(height: Space.xs),
        if (chips.isEmpty) Text('No amenities listed', style: _small) else Wrap(spacing: 8, runSpacing: 8, children: chips),
      ],
    );
  }

  Widget _chip(Widget icon, String label) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.parchment,
          borderRadius: const BorderRadius.all(Radii.pill),
          border: Border.all(color: AppColors.latte),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          icon,
          const SizedBox(width: 4),
          Text(label, style: TextStyle(fontSize: 12, height: 16 / 12, letterSpacing: 0.1, fontWeight: FontWeight.w500, color: AppColors.ink)),
        ]),
      );
}

/// "Shop Ambiance": the café's own photos after the cover, three across.
class _Ambiance extends StatelessWidget {
  const _Ambiance({required this.photos});
  final List<String> photos;

  @override
  Widget build(BuildContext context) {
    final shown = photos.skip(1).take(3).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Shop Ambiance', style: _sectionTitle),
        const SizedBox(height: Space.xs),
        Row(
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: AspectRatio(
                  aspectRatio: 1,
                  child: i < shown.length
                      ? Container(
                          decoration: BoxDecoration(borderRadius: Radii.card, border: Border.all(color: AppColors.latte)),
                          padding: const EdgeInsets.all(1),
                          child: CafeCover(url: shown[i], radius: const BorderRadius.all(Radius.circular(15)), iconSize: 24),
                        )
                      : const SizedBox.shrink(),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}

/// Figma "Cafe Gallery Preview & Voting Status" tiles.
class _GalleryAndRank extends ConsumerWidget {
  const _GalleryAndRank({required this.cafe, required this.onGallery});
  final Cafe cafe;
  final VoidCallback onGallery;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photos = ref.watch(cafeGalleryProvider(cafe.id)).value;
    final entry = (ref.watch(leaderboardProvider).value ?? const []).where((e) => e.cafeId == cafe.id).firstOrNull;
    final visitedThisWeek = ref.watch(weekCheckinsProvider).value?.containsKey(cafe.id) ?? false;
    final inBallot = ref.watch(myBallotProvider).value?.rankings.contains(cafe.id) ?? false;
    final open = PhWeek.isVotingOpen(DateTime.now());
    final count = photos?.length;

    final String voteLine;
    final VoidCallback voteTap;
    if (!open) {
      voteLine = 'Voting closed until Monday';
      voteTap = () => showSnack(context, 'Voting is closed until Monday.');
    } else if (inBallot) {
      voteLine = 'In your ballot · Edit →';
      voteTap = () => showBallotSheet(context, ref, addCafeId: cafe.id);
    } else if (visitedThisWeek) {
      voteLine = 'Eligible for voting →';
      voteTap = () => showBallotSheet(context, ref, addCafeId: cafe.id);
    } else {
      voteLine = 'Check in this week to vote';
      voteTap = () => showSnack(context, 'Check in here this week to rank this café.');
    }

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _Tile(
              title: 'Cafe Gallery',
              line: count == null ? 'Public quest photos →' : '$count public quest photo${count == 1 ? '' : 's'} →',
              onTap: onGallery,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _Tile(
              title: entry?.rank != null ? 'Weekly Rank #${entry!.rank}' : 'Not ranked yet',
              line: voteLine,
              lineColor: AppColors.roast,
              onTap: voteTap,
            ),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  // ignore: prefer_initializing_formals
  const _Tile({required this.title, required this.line, required this.onTap, Color? lineColor}) : _lineColor = lineColor;
  final String title;
  final String line;
  final VoidCallback onTap;
  final Color? _lineColor;
  Color get lineColor => _lineColor ?? AppColors.inkMuted;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.parchment,
      shape: RoundedRectangleBorder(borderRadius: Radii.card, side: BorderSide(color: AppColors.latte)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Haptics.tap();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.all(13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: _sectionTitle),
              const SizedBox(height: 4),
              Text(line, style: _small.copyWith(color: lineColor)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Pill button: dark espresso (primary) or parchment with a border.
class _PillAction extends StatelessWidget {
  const _PillAction({required this.label, required this.icon, required this.onTap, this.dark = false});
  final String label;
  final Widget icon;
  final VoidCallback? onTap;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      excludeSemantics: true,
      child: Opacity(
        opacity: onTap == null ? 0.45 : 1,
        child: Material(
          color: dark ? AppColors.roast : AppColors.parchment,
          shape: StadiumBorder(side: dark ? BorderSide.none : BorderSide(color: AppColors.latte)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap == null
                ? null
                : () {
                    Haptics.tap();
                    onTap!();
                  },
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 46),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: dark ? 20 : 17),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    icon,
                    const SizedBox(width: 6),
                    Text(
                      label,
                      style: dark
                          ? const TextStyle(fontSize: 14, height: 20 / 14, fontWeight: FontWeight.w600, color: Colors.white)
                          : TextStyle(fontSize: 12, height: 16 / 12, letterSpacing: 0.1, fontWeight: FontWeight.w500, color: AppColors.ink),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Explains the difference between a visit stamp and a gold stamp.
class _StampExplainer extends StatelessWidget {
  const _StampExplainer({required this.stamp});
  final Stamp? stamp;

  @override
  Widget build(BuildContext context) {
    final (text, color) = switch (stamp?.state) {
      StampState.gold => ('Gold stamp collected: you completed a quest here.', AppColors.goldDeep),
      StampState.visit => ('Visit stamp collected. Complete this week’s quest to turn it gold.', AppColors.roast),
      null => ('Check in to collect a visit stamp (+${XpRewards.firstCheckIn} XP), then finish the quest for gold.', AppColors.inkMuted),
    };
    return Text(text, textAlign: TextAlign.center, style: _small.copyWith(color: color, fontWeight: FontWeight.w500));
  }
}

// ---- Quest -------------------------------------------------------------------

/// This week's quest (kept from the SDD; Figma shows it on the quest screen).
class _QuestSection extends ConsumerStatefulWidget {
  const _QuestSection({required this.cafe, required this.checkedIn, required this.onCheckIn});
  final Cafe cafe;
  final bool checkedIn;
  final VoidCallback onCheckIn;

  @override
  ConsumerState<_QuestSection> createState() => _QuestSectionState();
}

class _QuestSectionState extends ConsumerState<_QuestSection> {
  bool _starting = false;

  Future<void> _start(Quest quest) async {
    final ok = await confirm(
      context,
      title: 'Start the quest?',
      message: 'You’ll have ${quest.timeLimitMin} minutes to take and submit your photo with the in-app camera. '
          'Stay at the café until you submit.',
      confirmLabel: 'Start',
    );
    if (!ok || !mounted) return;
    setState(() => _starting = true);
    try {
      final session = await ref.read(questServiceProvider).start(widget.cafe.id);
      ref.read(activeQuestProvider.notifier).set(session);
      if (mounted) await context.push(Routes.questCamera(widget.cafe.id));
    } catch (e) {
      if (mounted) showSnack(context, friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cafe = widget.cafe;
    final heading = Text('This Week’s Quest', style: _sectionTitle);
    if (cafe.activeQuestId == null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        heading,
        SizedBox(height: Space.xs),
        Text('No quest this week. New quests arrive every Monday at 12:00 AM.', style: _small),
      ]);
    }
    final questAsync = ref.watch(questProvider(cafe.activeQuestId!));
    final submission = ref.watch(mySubmissionProvider((cafe.id, cafe.activeQuestId!))).value;
    final session = ref.watch(activeQuestProvider);
    final running = session != null && session.cafeId == cafe.id && !session.expired;
    final stamp = ref.watch(myStampsProvider).value?[cafe.id];
    final combos = (ref.watch(combosProvider).value ?? const <Quest>[]).where((c) => c.parts.contains(cafe.activeQuestId)).toList();
    final completedThisWeek = ref.watch(weekCompletedQuestsProvider).value ?? const <String>{};
    final badges = ref.watch(badgeCatalogProvider).value ?? const {};

    return questAsync.when(
      loading: () => const Padding(padding: EdgeInsets.all(Space.lg), child: Center(child: CircularProgressIndicator())),
      error: (e, _) => Text(friendlyError(e), style: _small.copyWith(color: AppColors.error)),
      data: (quest) {
        if (quest == null || !quest.isActive) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            heading,
            SizedBox(height: Space.xs),
            Text('Quest unavailable. Check back after Monday’s quest rotation.', style: _small),
          ]);
        }
        final done = submission?.accepted ?? false;
        final returnVisit = stamp?.isGold() ?? false;
        final xp = returnVisit ? XpRewards.returnVisitQuest : quest.xpReward;
        final badge = quest.badgeId == null ? null : badges[quest.badgeId];
        final comboDone = combos.isEmpty ? null : combos.first.parts.where(completedThisWeek.contains).length;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            heading,
            const SizedBox(height: Space.xs),
            QuestCard(
              quest: quest,
              rewardLabel: returnVisit ? '+$xp XP · return visit' : 'Gold Stamp +$xp XP',
              comboLabel: comboDone == null ? null : 'Combo $comboDone/${combos.first.parts.length}',
              badgeName: badge?.name,
            ),
            const SizedBox(height: Space.sm),
            _Rule(icon: Icons.where_to_vote_outlined, text: 'Check in here today first (within ${cafe.checkInRadiusM} m).'),
            const _Rule(icon: Icons.photo_camera_outlined, text: 'Take the photo with the in-app camera. Gallery uploads aren’t allowed.'),
            _Rule(icon: Icons.timer_outlined, text: 'Submit within ${quest.timeLimitMin} minutes of starting, while still at the café.'),
            if (quest.needsNote) const _Rule(icon: Icons.edit_note_rounded, text: 'Add a short note (review, rating or shoutout).'),
            for (final h in quest.ruleHints()) _Rule(icon: Icons.schedule_rounded, text: h),
            const SizedBox(height: Space.sm),
            if (submission?.rejectReason != null && !done)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.sm),
                child: InlineNotice(message: 'Last attempt: ${submission!.rejectReason}'),
              ),
            if (done)
              const KqButton(label: 'Completed', done: true, doneLabel: 'Quest completed this week', onPressed: null)
            else if (!widget.checkedIn)
              KqButton(label: 'Check in to unlock', icon: Icons.where_to_vote_rounded, onPressed: widget.onCheckIn)
            else if (running)
              Countdown(
                target: session.expiresAt,
                builder: (context, left) => KqButton(
                  label: 'Resume quest · ${Countdown.format(left, compact: true)} left',
                  icon: Icons.photo_camera_rounded,
                  onPressed: () => context.push(Routes.questCamera(cafe.id)),
                ),
              )
            else
              KqButton(label: 'Start Quest', icon: Icons.flag_rounded, loading: _starting, onPressed: () => _start(quest)),
            for (final c in combos) ...[
              const SizedBox(height: Space.sm),
              Text(
                'Part of “${c.title}”: ${c.parts.where(completedThisWeek.contains).length} of ${c.parts.length} done this week · +${c.xpReward} XP',
                style: _small,
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Figma quest card: reward chip, combo progress, title and instructions.
/// Shared with the quest camera screen.
class QuestCard extends StatelessWidget {
  const QuestCard({super.key, required this.quest, required this.rewardLabel, this.comboLabel, this.badgeName});
  final Quest quest;
  final String rewardLabel;
  final String? comboLabel;
  final String? badgeName;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: Radii.card,
        border: Border.all(color: AppColors.latte),
        boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: AppColors.caramel, borderRadius: BorderRadius.all(Radii.pill)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  KqSvg('assets/figma/pin_gold.svg', width: 14, height: 14),
                  const SizedBox(width: 4),
                  Text(rewardLabel, style: TextStyle(fontSize: 12, height: 16 / 12, letterSpacing: 0.1, fontWeight: FontWeight.w500, color: AppColors.ink)),
                ]),
              ),
              const Spacer(),
              if (comboLabel != null) Text(comboLabel!, style: _smallLink),
            ],
          ),
          const SizedBox(height: Space.xs),
          Text(quest.title, style: TextStyle(fontSize: 18, height: 24 / 18, fontWeight: FontWeight.w600, color: AppColors.ink)),
          if (quest.instructions.isNotEmpty && quest.instructions != quest.title) ...[
            const SizedBox(height: 4),
            Text(quest.instructions, style: TextStyle(fontSize: 14, height: 21 / 14, color: AppColors.inkMuted)),
          ],
          if (badgeName != null) ...[
            const SizedBox(height: Space.xs),
            Pill(label: 'Badge: $badgeName', icon: Icons.military_tech_rounded, color: AppColors.goldDeep, dense: true),
          ],
        ],
      ),
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 17, color: AppColors.inkMuted),
          const SizedBox(width: Space.xs),
          Expanded(child: Text(text, style: _small.copyWith(color: AppColors.ink))),
        ]),
      );
}

// ---- About -------------------------------------------------------------------

/// Full weekly hours and the check-in radius (from the SDD About tab).
class _AboutSection extends StatelessWidget {
  const _AboutSection({required this.cafe});
  final Cafe cafe;

  @override
  Widget build(BuildContext context) {
    final todayWd = PhWeek.toPht(DateTime.now()).weekday;
    // The tile paints its tap ripple on the nearest Material; without this one
    // that is behind the sheet's white background, where it can't be seen.
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: Material(
        type: MaterialType.transparency,
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: Space.sm),
          title: Text('Opening Hours & Check-in Radius', style: _sectionTitle),
          children: [
            if (cafe.is24h)
              Align(alignment: Alignment.centerLeft, child: Text('Open 24 hours, every day', style: _small))
            else if (!cafe.hasHours)
              Align(alignment: Alignment.centerLeft, child: Text('Opening hours aren’t listed for this café yet.', style: _small))
            else
              for (var d = 1; d <= 7; d++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(children: [
                    SizedBox(
                      width: 110,
                      child: Text(Cafe.dayNames[d - 1],
                          style: _small.copyWith(color: AppColors.ink, fontWeight: d == todayWd ? FontWeight.w700 : FontWeight.w400)),
                    ),
                    Text(cafe.hours[d]?.toString() ?? 'Closed',
                        style: _small.copyWith(
                          color: cafe.hours[d] == null ? AppColors.inkMuted : AppColors.ink,
                          fontWeight: d == todayWd ? FontWeight.w700 : FontWeight.w400,
                        )),
                  ]),
                ),
            const SizedBox(height: Space.xs),
            Align(
              alignment: Alignment.centerLeft,
              child: Text('Times are Philippine Time. Check-in radius: ${cafe.checkInRadiusM} m.', style: _small),
            ),
            if (cafe.fromOpenStreetMap) ...[
              const SizedBox(height: Space.xs),
              Align(
                alignment: Alignment.centerLeft,
                child: Text('Café details © OpenStreetMap contributors', style: _small),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
