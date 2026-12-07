import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/haptics.dart';
import '../../../core/utils/week.dart';
import '../../../shared/models/cafe.dart';
import '../../../shared/models/community.dart';
import '../../../shared/widgets/cafe_widgets.dart';
import '../../../shared/widgets/celebrate.dart';
import '../../../shared/widgets/countdown.dart';
import '../../../shared/widgets/skeleton.dart';
import '../../../shared/widgets/state_views.dart';
import '../../../shared/widgets/sub_header.dart';
import '../../checkin/check_in_service.dart';
import '../../discovery/application/cafe_service.dart';
import '../../explore/presentation/widgets/cafe_card.dart';
import '../../notifications/notification_service.dart';
import '../application/vote_service.dart';

/// Tab 3: weekly ranking and voting (SDD LeaderboardScreen), laid out per
/// Figma "Leaderboard — Weekly Voting" and "Leaderboard — Cast Your Vote".
class LeaderboardScreen extends ConsumerStatefulWidget {
  const LeaderboardScreen({super.key});

  @override
  ConsumerState<LeaderboardScreen> createState() => _LeaderboardScreenState();
}

class _LeaderboardScreenState extends ConsumerState<LeaderboardScreen> {
  int _tab = 0;

  Future<void> _refresh() async {
    ref.invalidate(leaderboardProvider);
    ref.invalidate(myBallotProvider);
    ref.invalidate(weekCheckinsProvider);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cream,
      body: Column(
        children: [
          BrandBar(
            trailing: RoundIconButton(
              tooltip: 'Hall of Fame',
              size: 40,
              onTap: () => context.push(Routes.hallOfFame),
              child: SvgPicture.asset('assets/figma/crown.svg', width: 18, height: 18, colorFilter: const ColorFilter.mode(AppColors.roast, BlendMode.srcIn)),
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.roast,
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, Space.xxl),
                children: [
                  const _TitleRow(),
                  const SizedBox(height: Space.md),
                  _Segmented(
                    labels: const ['Top 10 Rankings', 'Cast Your Vote'],
                    selected: _tab,
                    onChanged: (i) => setState(() => _tab = i),
                  ),
                  const SizedBox(height: Space.md),
                  if (_tab == 0) const _Rankings() else const _BallotCard(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Weekly Leaderboard" + "Asia/Manila · Winner Mon 8:00 AM" + time-left chip.
class _TitleRow extends ConsumerWidget {
  const _TitleRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = PhWeek.isVotingOpen(DateTime.now());
    return Row(
      children: [
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Weekly Leaderboard', style: TextStyle(fontSize: 18, height: 24 / 18, fontWeight: FontWeight.w700, color: AppColors.ink)),
              Text('Asia/Manila · Winner Mon 8:00 AM', style: TextStyle(fontSize: 12, height: 16 / 12, letterSpacing: 0.1, color: AppColors.inkMuted)),
            ],
          ),
        ),
        Countdown(
          target: PhWeek.votingClosesAt(DateTime.now()),
          onDone: () => ref.invalidate(currentWeekProvider),
          builder: (context, left) {
            final d = left.inDays, h = left.inHours % 24, m = left.inMinutes % 60;
            final text = !open ? 'Voting closed' : (d > 0 ? '${d}d ${h}h left' : '${h}h ${m}m left');
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.terracottaSoft,
                borderRadius: const BorderRadius.all(Radii.pill),
                border: Border.all(color: AppColors.terracottaBorder),
              ),
              child: Text(text, style: const TextStyle(fontFamily: AppTypography.mono, fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.terracottaInk)),
            );
          },
        ),
      ],
    );
  }
}

class _Segmented extends StatelessWidget {
  const _Segmented({required this.labels, required this.selected, required this.onChanged});
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: AppColors.parchment, borderRadius: const BorderRadius.all(Radii.pill), border: Border.all(color: AppColors.latte)),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: Semantics(
                button: true,
                selected: i == selected,
                label: labels[i],
                excludeSemantics: true,
                child: Material(
                  color: i == selected ? AppColors.roast : Colors.transparent,
                  borderRadius: const BorderRadius.all(Radii.pill),
                  child: InkWell(
                    borderRadius: const BorderRadius.all(Radii.pill),
                    onTap: () => onChanged(i),
                    child: SizedBox(
                      height: 40,
                      child: Center(
                        child: Text(labels[i],
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: i == selected ? Colors.white : AppColors.inkMuted)),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ---- Top 10 Rankings ----------------------------------------------------------

class _Rankings extends ConsumerWidget {
  const _Rankings();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final board = ref.watch(leaderboardProvider);
    final lastWeek = ref.watch(cafeOfWeekProvider).value;
    final cafes = {for (final c in ref.watch(activeCafesProvider).value ?? const <Cafe>[]) c.id: c};

    return board.when(
      loading: () => const Column(children: [
        Skeleton(height: 260, width: double.infinity, radius: Radii.md),
        SizedBox(height: Space.md),
        Skeleton(height: 180, width: double.infinity, radius: Radii.md),
      ]),
      error: (e, _) => ErrorView(message: friendlyError(e), onRetry: () => ref.invalidate(leaderboardProvider)),
      data: (rows) {
        if (rows.isEmpty) {
          return const Padding(
            padding: EdgeInsets.only(top: Space.lg),
            child: EmptyView(
              icon: Icons.how_to_vote_outlined,
              title: 'No votes yet this week',
              message: 'Check in at cafés, then rank them. Your vote could crown the next Café of the Week.',
            ),
          );
        }
        final rest = rows.length > 3 ? rows.sublist(3) : const <LeaderboardEntry>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Podium(top: rows.take(3).toList(), cafes: cafes),
            const SizedBox(height: Space.sm),
            const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.sync_rounded, size: 14, color: AppColors.inkMuted),
              SizedBox(width: 4),
              Text('Rankings update live · Voting closes Sun 11:59 PM PHT', style: TextStyle(fontSize: 11, color: AppColors.inkMuted)),
            ]),
            if (rest.isNotEmpty) ...[
              const SizedBox(height: Space.md),
              Container(
                decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.card, border: Border.all(color: AppColors.latte)),
                clipBehavior: Clip.antiAlias,
                child: Column(children: [
                  for (var i = 0; i < rest.length; i++) ...[
                    if (i > 0) const Divider(height: 1, color: AppColors.foam),
                    _RankRow(rank: i + 4, entry: rest[i], cafe: cafes[rest[i].cafeId], trend: trendFor(rest[i].cafeId, i + 4, lastWeek)),
                  ],
                ]),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Figma podium: photos with rank badges above three blocks (2 · 1 · 3).
class _Podium extends StatelessWidget {
  const _Podium({required this.top, required this.cafes});
  final List<LeaderboardEntry> top;
  final Map<String, Cafe> cafes;

  @override
  Widget build(BuildContext context) {
    LeaderboardEntry? at(int i) => i < top.length ? top[i] : null;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(child: _PodiumColumn(rank: 2, entry: at(1), cafe: cafes[at(1)?.cafeId])),
        const SizedBox(width: Space.xs),
        Expanded(child: _PodiumColumn(rank: 1, entry: at(0), cafe: cafes[at(0)?.cafeId])),
        const SizedBox(width: Space.xs),
        Expanded(child: _PodiumColumn(rank: 3, entry: at(2), cafe: cafes[at(2)?.cafeId])),
      ],
    );
  }
}

class _PodiumColumn extends StatelessWidget {
  const _PodiumColumn({required this.rank, this.entry, this.cafe});
  final int rank;
  final LeaderboardEntry? entry;
  final Cafe? cafe;

  @override
  Widget build(BuildContext context) {
    final first = rank == 1;
    final photo = first ? 64.0 : 52.0;
    final e = entry;
    final area = cafe == null ? null : cafeArea(cafe!.address);

    final block = Container(
      width: double.infinity,
      height: first ? 104 : 76,
      decoration: BoxDecoration(
        color: first ? AppColors.roast : AppColors.surface,
        borderRadius: Radii.card,
        border: Border.all(color: first ? AppColors.caramel : AppColors.latte, width: first ? 2 : 1),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        Text('$rank', style: TextStyle(fontSize: first ? 22 : 20, fontWeight: FontWeight.w700, color: first ? AppColors.caramel : AppColors.ink)),
        if (area != null)
          Text(area, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: first ? AppColors.peach : AppColors.inkMuted)),
      ]),
    );

    if (e == null) {
      return Column(children: [
        const SizedBox(height: Space.lg),
        const Text('—', style: TextStyle(fontSize: 13, color: AppColors.inkFaint)),
        const SizedBox(height: Space.xs),
        Opacity(opacity: 0.5, child: block),
      ]);
    }

    return Semantics(
      button: true,
      label: 'Rank $rank, ${e.cafeName}, ${e.points} points, ${e.voterCount} voters',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => context.push(Routes.cafe(e.cafeId)),
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: first ? AppColors.caramel : AppColors.latte, width: first ? 3 : 2)),
                  child: CafeCover(url: cafe?.coverUrl ?? e.cafePhoto, width: photo, height: photo, radius: BorderRadius.circular(photo / 2), iconSize: 20),
                ),
                Positioned(
                  right: -4,
                  top: -4,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: first ? AppColors.caramel : AppColors.surface,
                      shape: BoxShape.circle,
                      border: Border.all(color: first ? AppColors.surface : AppColors.latte, width: 1.5),
                    ),
                    child: Center(
                      child: first
                          ? SvgPicture.asset('assets/figma/crown.svg', width: 12, height: 12, colorFilter: const ColorFilter.mode(AppColors.roast, BlendMode.srcIn))
                          : Text('$rank', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.ink)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(cafe?.name ?? e.cafeName,
                maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, height: 1.25, fontWeight: FontWeight.w600, color: AppColors.ink)),
            Text('${e.points} pts', style: const TextStyle(fontFamily: AppTypography.mono, fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.inkMuted)),
            const SizedBox(height: Space.xs),
            block,
          ],
        ),
      ),
    );
  }
}

class _RankRow extends StatelessWidget {
  const _RankRow({required this.rank, required this.entry, this.cafe, required this.trend});
  final int rank;
  final LeaderboardEntry entry;
  final Cafe? cafe;
  final RankTrend trend;

  @override
  Widget build(BuildContext context) {
    final (trendIcon, trendColor, trendLabel) = switch (trend) {
      RankTrend.up => (Icons.arrow_upward_rounded, AppColors.sage, 'up from last week'),
      RankTrend.down => (Icons.arrow_downward_rounded, AppColors.terracotta, 'down from last week'),
      RankTrend.same => (Icons.remove_rounded, AppColors.inkFaint, 'same as last week'),
      RankTrend.newEntry => (Icons.fiber_new_rounded, AppColors.terracotta, 'new this week'),
    };
    final area = cafe == null ? null : cafeArea(cafe!.address);
    return Semantics(
      label: 'Rank $rank, ${entry.cafeName}, ${entry.points} points, ${entry.voterCount} voters, $trendLabel',
      button: true,
      excludeSemantics: true,
      child: InkWell(
        onTap: () => context.push(Routes.cafe(entry.cafeId)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 10),
          child: Row(
            children: [
              _RankBadge(rank: rank, tone: _BadgeTone.light),
              const SizedBox(width: Space.sm),
              CafeCover(url: cafe?.coverUrl ?? entry.cafePhoto, width: 40, height: 40, radius: BorderRadius.circular(20), iconSize: 16),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(cafe?.name ?? entry.cafeName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.ink)),
                  Row(children: [
                    if (area != null) ...[
                      Flexible(child: Text(area, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: AppColors.inkMuted))),
                      const Text(' · ', style: TextStyle(fontSize: 12, color: AppColors.inkMuted)),
                    ],
                    Icon(trendIcon, size: 13, color: trendColor),
                  ]),
                ]),
              ),
              Text('${entry.points} pts', style: const TextStyle(fontFamily: AppTypography.mono, fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.ink)),
            ],
          ),
        ),
      ),
    );
  }
}

enum _BadgeTone { gold, dark, light }

class _RankBadge extends StatelessWidget {
  const _RankBadge({required this.rank, required this.tone});
  final int rank;
  final _BadgeTone tone;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      _BadgeTone.gold => (AppColors.caramel, AppColors.ink),
      _BadgeTone.dark => (AppColors.roast, Colors.white),
      _BadgeTone.light => (AppColors.parchment, AppColors.inkMuted),
    };
    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle, border: tone == _BadgeTone.light ? Border.all(color: AppColors.latte) : null),
      child: Center(child: Text('$rank', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg))),
    );
  }
}

// ---- Cast Your Vote -----------------------------------------------------------

/// Figma "Your Weekly Ballot": every café checked into this week, top five
/// ranked (5 → 1 pts), reordered with up/down arrows. The server re-checks
/// that each café was visited this week before counting the ballot.
class _BallotCard extends ConsumerStatefulWidget {
  const _BallotCard();

  @override
  ConsumerState<_BallotCard> createState() => _BallotCardState();
}

class _BallotCardState extends ConsumerState<_BallotCard> {
  List<String>? _order;
  List<String> _saved = const [];
  bool _busy = false;

  static const _max = 5;

  void _init(Map<String, String> eligible, List<String> existing) {
    if (_order != null) return;
    _saved = existing.where(eligible.containsKey).toList();
    _order = [..._saved, ...eligible.keys.where((id) => !_saved.contains(id))];
  }

  List<String> get _ranked => _order!.take(_max).toList();

  bool get _changed {
    final r = _ranked;
    if (r.length != _saved.length) return true;
    for (var i = 0; i < r.length; i++) {
      if (r[i] != _saved[i]) return true;
    }
    return false;
  }

  void _move(int from, int to) {
    Haptics.toggle();
    setState(() => _order!.insert(to, _order!.removeAt(from)));
  }

  Future<void> _submit() async {
    final firstTime = _saved.isEmpty;
    setState(() => _busy = true);
    try {
      await ref.read(voteServiceProvider).castBallot(_ranked);
      if (!mounted) return;
      setState(() {
        _saved = _ranked;
        _busy = false;
      });
      Haptics.success();
      await celebrate(
        context,
        title: firstTime ? 'Vote cast!' : 'Ballot updated',
        message: 'Your ranking counts toward this week’s Café of the Week. You can edit it until Sunday 11:59 PM.',
        hero: const Icon(Icons.how_to_vote_rounded, size: 56, color: AppColors.terracotta),
        buttonLabel: 'Done',
      );
      if (mounted) await askForPushIfUseful(context, ref);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showSnack(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final eligibleAsync = ref.watch(weekCheckinsProvider);
    final ballotAsync = ref.watch(myBallotProvider);
    final cafes = {for (final c in ref.watch(activeCafesProvider).value ?? const <Cafe>[]) c.id: c};
    final open = PhWeek.isVotingOpen(DateTime.now());

    Widget shell(List<Widget> children, {String? count}) => Container(
          padding: const EdgeInsets.all(Space.md),
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: Radii.card, border: Border.all(color: AppColors.latte)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const Expanded(child: Text('Your Weekly Ballot', style: TextStyle(fontSize: 16, height: 22 / 16, fontWeight: FontWeight.w600, color: AppColors.ink))),
              if (count != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: AppColors.parchment, borderRadius: const BorderRadius.all(Radii.pill), border: Border.all(color: AppColors.latte)),
                  child: Text(count, style: const TextStyle(fontFamily: AppTypography.mono, fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.ink)),
                ),
            ]),
            const SizedBox(height: 4),
            const Text('Rank cafes you checked into this week (1st = 5 pts, 5th = 1 pt). Editable until Sunday midnight.',
                style: TextStyle(fontSize: 12, height: 17 / 12, color: AppColors.inkMuted)),
            const SizedBox(height: Space.md),
            ...children,
          ]),
        );

    if (eligibleAsync.isLoading || ballotAsync.isLoading) {
      return shell(const [Skeleton(height: 220, width: double.infinity, radius: Radii.md)]);
    }
    if (eligibleAsync.hasError) return ErrorView(message: friendlyError(eligibleAsync.error!), onRetry: () => ref.invalidate(weekCheckinsProvider));
    final eligible = eligibleAsync.value ?? const <String, String>{};

    if (!open) {
      return shell(const [InlineNotice(message: 'Voting for this week has closed. Results are revealed Monday 8 AM; a new round opens right after.')]);
    }
    if (eligible.isEmpty) {
      return shell(const [
        Row(children: [
          Icon(Icons.storefront_outlined, color: AppColors.inkMuted),
          SizedBox(width: Space.sm),
          Expanded(
            child: Text('No check-ins this week yet. Check in at a café, then come back to rank it.',
                style: TextStyle(fontSize: 14, height: 20 / 14, color: AppColors.inkMuted)),
          ),
        ]),
      ], count: '0 / $_max');
    }

    _init(eligible, ballotAsync.value?.rankings ?? const []);
    final order = _order!;
    final ranked = _ranked.length;
    String nameOf(String id) => cafes[id]?.name ?? eligible[id] ?? 'Café';

    final rows = <Widget>[];
    for (var i = 0; i < order.length; i++) {
      if (i == _max) {
        rows.add(const Padding(
          padding: EdgeInsets.fromLTRB(4, Space.xs, 4, Space.xs),
          child: Text('Also visited · move up to rank', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.inkMuted)),
        ));
      }
      final id = order[i];
      final isRanked = i < _max;
      final cafe = cafes[id];
      final area = cafe == null ? null : cafeArea(cafe.address);
      rows.add(Padding(
        padding: const EdgeInsets.only(bottom: Space.xs),
        child: Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
          decoration: BoxDecoration(
            color: isRanked ? AppColors.parchment : AppColors.surface,
            borderRadius: const BorderRadius.all(Radii.md),
            border: Border.all(color: AppColors.latte),
          ),
          child: Row(children: [
            if (isRanked)
              _RankBadge(rank: i + 1, tone: i == 0 ? _BadgeTone.gold : (i < 3 ? _BadgeTone.dark : _BadgeTone.light))
            else
              const SizedBox(width: 28, child: Icon(Icons.remove_rounded, size: 16, color: AppColors.inkFaint)),
            const SizedBox(width: Space.sm),
            CafeCover(url: cafe?.coverUrl, width: 40, height: 40, radius: BorderRadius.circular(20), iconSize: 16),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(nameOf(id), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.ink)),
                Text(
                  [?area, isRanked ? '${_max - i} point${_max - i == 1 ? '' : 's'}' : 'Not ranked'].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: AppColors.inkMuted),
                ),
              ]),
            ),
            IconButton(
              tooltip: 'Move ${nameOf(id)} up',
              visualDensity: VisualDensity.compact,
              onPressed: i == 0 || _busy ? null : () => _move(i, i - 1),
              icon: const Icon(Icons.arrow_upward_rounded, size: 18),
              color: AppColors.ink,
              disabledColor: AppColors.latte,
            ),
            IconButton(
              tooltip: 'Move ${nameOf(id)} down',
              visualDensity: VisualDensity.compact,
              onPressed: i == order.length - 1 || _busy ? null : () => _move(i, i + 1),
              icon: const Icon(Icons.arrow_downward_rounded, size: 18),
              color: AppColors.ink,
              disabledColor: AppColors.latte,
            ),
          ]),
        ),
      ));
    }

    final voted = _saved.isNotEmpty;
    final canSubmit = !_busy && (_changed || !voted);
    return shell([
      ...rows,
      const SizedBox(height: Space.sm),
      Semantics(
        button: true,
        enabled: canSubmit,
        child: Material(
          color: canSubmit ? AppColors.roast : AppColors.sage.withValues(alpha: 0.18),
          shape: const StadiumBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: canSubmit ? _submit : null,
            child: SizedBox(
              height: 50,
              child: Center(
                child: _busy
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white))
                    : Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(canSubmit ? Icons.how_to_vote_outlined : Icons.check_rounded, size: 18, color: canSubmit ? Colors.white : AppColors.success),
                        const SizedBox(width: 8),
                        Text(
                          canSubmit ? (voted ? 'Update Weekly Ballot' : 'Submit Weekly Ballot') : 'Ballot submitted',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: canSubmit ? Colors.white : AppColors.success),
                        ),
                      ]),
              ),
            ),
          ),
        ),
      ),
    ], count: '$ranked / $_max');
  }
}
