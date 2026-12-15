import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../shared/widgets/app_shell.dart';
import '../../../shared/widgets/kq_svg.dart';
import '../../../core/routing/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/haptics.dart';
import '../../../shared/models/cafe.dart';
import '../../../shared/widgets/celebrate.dart';
import '../../../shared/widgets/kq_button.dart';
import '../../../shared/widgets/kq_card.dart';
import '../../../shared/widgets/skeleton.dart';
import '../../../shared/widgets/state_views.dart';
import '../../../shared/widgets/wordmark.dart';
import '../../discovery/application/cafe_service.dart';
import '../../discovery/application/location_service.dart';
import '../../favorites/favorite_service.dart';
import '../../leaderboard/application/vote_service.dart';
import '../../notifications/notification_service.dart';
import 'widgets/cafe_card.dart';
import 'widgets/explore_filter_tabs.dart';
import 'widgets/winner_banner.dart';

/// Tab 1: the discovery feed (SDD FeedScreen), laid out per Figma
/// "Explore — Cafe Discovery".
class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _search.text = ref.read(exploreQueryProvider);
    TabReselect.of(TabReselect.explore).addListener(_scrollToTop);
  }

  @override
  void dispose() {
    TabReselect.of(TabReselect.explore).removeListener(_scrollToTop);
    _debounce?.cancel();
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  /// Explore tapped in the nav bar while already on Explore: glide back to
  /// the top of the feed. Skipped when a café page is open over the feed, so
  /// going back from it keeps the feed where the user left it.
  void _scrollToTop() {
    if (!mounted || !_scroll.hasClients) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    if (_scroll.offset <= 0) return;
    _scroll.animateTo(0, duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic);
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 200), () => ref.read(exploreQueryProvider.notifier).set(v));
    setState(() {});
  }

  Future<void> _refresh() async {
    ref.invalidate(activeCafesProvider);
    await ref.read(userLocationProvider.notifier).refresh();
  }

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(exploreQueryProvider);
    final favOnly = ref.watch(exploreFavoritesOnlyProvider);
    final favorites = ref.watch(favoritesProvider).value ?? const <String>{};
    final feed = ref.watch(exploreFeedProvider).whenData(
          (views) => favOnly ? views.where((v) => favorites.contains(v.cafe.id)).toList() : views,
        );
    final cotw = ref.watch(cafeOfWeekProvider).value;
    final allCafes = ref.watch(activeCafesProvider).value ?? const <Cafe>[];
    final cotwCafe = cotw == null ? null : allCafes.where((c) => c.id == cotw.winnerCafeId).firstOrNull;
    final searching = query.trim().isNotEmpty;
    final filtering = searching || favOnly || ref.watch(amenityFiltersProvider).isNotEmpty;

    return Scaffold(
      body: Column(
        children: [
          const _Header(),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.roast,
              onRefresh: _refresh,
              child: CustomScrollView(
                controller: _scroll,
                keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(Space.md, 12, Space.md, 0),
                    sliver: SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _SearchField(controller: _search, onChanged: _onSearch),
                          const SizedBox(height: 6),
                          const ExploreFilterTabs(),
                          const SizedBox(height: Space.md),
                        ],
                      ),
                    ),
                  ),
                  if (!searching) ...[
                    SliverToBoxAdapter(
                      child: _SectionTitle('Recommended Cafes', trailing: cotw != null ? 'Weekly #1 First' : null),
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(Space.md, Space.xs, Space.md, Space.md),
                        child: cotw != null ? WinnerBanner(result: cotw, cafe: cotwCafe) : const _NoWinnerYetCard(),
                      ),
                    ),
                    const SliverToBoxAdapter(child: _LocationPrompt()),
                  ],
                  SliverToBoxAdapter(
                    child: _SectionTitle(
                      filtering ? 'Results' : 'Cebu Discovery Feed',
                      trailing: 'Open map',
                      onTrailing: () => context.go(Routes.map),
                    ),
                  ),
                  const SliverToBoxAdapter(child: _SortMenu()),
                  ...feed.when(
                    loading: () => [const SliverToBoxAdapter(child: SkeletonList())],
                    error: (e, _) => [
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: ErrorView(message: friendlyError(e), onRetry: () => ref.invalidate(activeCafesProvider)),
                      ),
                    ],
                    data: (views) => views.isEmpty
                        ? [
                            SliverFillRemaining(
                              hasScrollBody: false,
                              child: _EmptyFeed(searching: searching, hasCafes: allCafes.isNotEmpty, favoritesOnly: favOnly),
                            ),
                          ]
                        : [
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(Space.md, Space.md, Space.md, Space.xxl),
                              sliver: SliverList.separated(
                                itemCount: views.length,
                                separatorBuilder: (_, _) => const SizedBox(height: Space.md),
                                itemBuilder: (_, i) => CafeCard(view: views[i]),
                              ),
                            ),
                          ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Figma "App Brand Header": white bar with logo + wordmark. The
/// notifications bell is kept from the SDD.
class _Header extends ConsumerWidget {
  const _Header();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadCountProvider);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.latte)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.md, 6, 4, 6),
          child: Row(
            children: [
              const BrandMark(),
              const Spacer(),
              IconButton(
                tooltip: unread == 0 ? 'Notifications' : 'Notifications, $unread unread',
                onPressed: () => context.push(Routes.notifications),
                icon: Badge(
                  isLabelVisible: unread > 0,
                  label: Text(unread > 9 ? '9+' : '$unread'),
                  backgroundColor: AppColors.terracotta,
                  child: Icon(Icons.notifications_none_rounded, size: 24, color: AppColors.inkMuted),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Figma "searchbar-standard": white pill with a light border.
class _SearchField extends StatelessWidget {
  const _SearchField({required this.controller, required this.onChanged});
  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.all(Radii.pill),
      borderSide: BorderSide(color: AppColors.latte),
    );
    return DecoratedBox(
      decoration: const BoxDecoration(
        borderRadius: BorderRadius.all(Radii.pill),
        boxShadow: [BoxShadow(color: Color(0x0D000000), blurRadius: 1, offset: Offset(0, 1))],
      ),
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        style: TextStyle(fontSize: 14, color: AppColors.ink),
        decoration: InputDecoration(
          isDense: true,
          filled: true,
          fillColor: AppColors.surface,
          hintText: 'Search cafes, Lahug, IT Park...',
          hintStyle: TextStyle(fontSize: 14, color: AppColors.inkMuted),
          contentPadding: const EdgeInsets.symmetric(vertical: 11),
          border: border,
          enabledBorder: border,
          focusedBorder: border.copyWith(borderSide: BorderSide(color: AppColors.roast, width: 1.2)),
          prefixIcon: Padding(
            padding: const EdgeInsets.only(left: 15, right: 8),
            child: KqSvg('assets/figma/search.svg', width: 19, height: 19),
          ),
          prefixIconConstraints: const BoxConstraints(minWidth: 42, minHeight: 42),
          suffixIcon: controller.text.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Clear search',
                  icon: Icon(Icons.close_rounded, size: 18, color: AppColors.inkMuted),
                  onPressed: () {
                    controller.clear();
                    onChanged('');
                  },
                ),
        ),
      ),
    );
  }
}

/// Bold 20px section title with an optional small espresso label on the right.
class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, {this.trailing, this.onTrailing});
  final String title;
  final String? trailing;
  final VoidCallback? onTrailing;

  @override
  Widget build(BuildContext context) {
    final trailingStyle = TextStyle(fontSize: 12, height: 16 / 12, letterSpacing: 0.1, fontWeight: FontWeight.w500, color: AppColors.roast);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                title,
                style: TextStyle(fontSize: 20, height: 26 / 20, letterSpacing: -0.1, fontWeight: FontWeight.w700, color: AppColors.ink),
              ),
            ),
          ),
          if (trailing != null)
            onTrailing == null
                ? Text(trailing!, style: trailingStyle)
                : InkWell(
                    onTap: onTrailing,
                    borderRadius: BorderRadius.circular(4),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
                      child: Text(trailing!, style: trailingStyle),
                    ),
                  ),
        ],
      ),
    );
  }
}

/// "Sort: Recommended ▾" above the feed. Nearest needs location; without it
/// the user is told how to turn it on and the order stays the same.
class _SortMenu extends ConsumerWidget {
  const _SortMenu();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sort = ref.watch(exploreSortProvider);
    final hasLocation = ref.watch(userLocationProvider).value != null;
    final style = TextStyle(fontSize: 12, height: 16 / 12, letterSpacing: 0.1, fontWeight: FontWeight.w500, color: AppColors.ink);
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.md, 2, Space.md, 0),
      child: Align(
        alignment: Alignment.centerLeft,
        child: PopupMenuButton<CafeSort>(
          tooltip: 'Sort cafés',
          initialValue: sort,
          position: PopupMenuPosition.under,
          onSelected: (s) {
            Haptics.toggle();
            if (s == CafeSort.distance && !hasLocation) {
              showSnack(context, 'Turn on location to sort by distance.');
              return;
            }
            ref.read(exploreSortProvider.notifier).set(s);
          },
          itemBuilder: (_) => [
            for (final s in CafeSort.values)
              PopupMenuItem(
                value: s,
                child: Row(children: [
                  Icon(s.icon, size: 18, color: s == sort ? AppColors.roast : AppColors.inkMuted),
                  const SizedBox(width: Space.sm),
                  Text(s.label, style: TextStyle(fontWeight: s == sort ? FontWeight.w700 : FontWeight.w400)),
                ]),
              ),
          ],
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.parchment,
              borderRadius: const BorderRadius.all(Radii.pill),
              border: Border.all(color: AppColors.latte),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.sort_rounded, size: 16, color: AppColors.roast),
              const SizedBox(width: 6),
              Text('Sort: ${sort.label}', style: style),
              Icon(Icons.arrow_drop_down_rounded, size: 20, color: AppColors.inkMuted),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Asks for location only when the user chooses to see distances.
class _LocationPrompt extends ConsumerWidget {
  const _LocationPrompt();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final loc = ref.watch(userLocationProvider);
    if (loc.isLoading || loc.value != null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.md, 0, Space.md, Space.md),
      child: KqCard(
        color: AppColors.foam,
        flat: true,
        child: Row(
          children: [
            Icon(Icons.near_me_outlined, color: AppColors.roast),
            const SizedBox(width: Space.sm),
            const Expanded(child: Text('Turn on location to see how far each café is and sort by distance.')),
            const SizedBox(width: Space.xs),
            KqButton(
              label: 'Turn on',
              compact: true,
              expand: false,
              onPressed: () async {
                final access = await ref.read(userLocationProvider.notifier).enable();
                if (!context.mounted) return;
                if (access == LocationAccess.deniedForever || access == LocationAccess.serviceOff) {
                  final open = await confirm(
                    context,
                    title: access == LocationAccess.serviceOff ? 'Location is off' : 'Location is blocked',
                    message: access == LocationAccess.serviceOff
                        ? 'Turn on Location Services to see distances.'
                        : 'Allow location for KapeQuest in your phone’s Settings to see distances.',
                    confirmLabel: 'Open Settings',
                  );
                  if (open) await ref.read(locationServiceProvider).openSettings(access);
                } else if (access == LocationAccess.denied) {
                  showSnack(context, 'No problem. You can still browse every café.');
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _NoWinnerYetCard extends StatelessWidget {
  const _NoWinnerYetCard();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Café of the Week: no winner announced yet. Opens the leaderboard.',
      excludeSemantics: true,
      child: HeroCafeCard(
        showPhoto: false,
        badge: 'Cafe of the Week',
        title: 'No winner announced yet',
        subtitle: 'Visit cafés, then rank them before Sunday 11:59 PM. Winners are revealed Mondays at 8 AM.',
        actionLabel: 'Vote',
        onTap: () => context.go(Routes.leaderboard),
      ),
    );
  }
}

class _EmptyFeed extends ConsumerWidget {
  const _EmptyFeed({required this.searching, required this.hasCafes, required this.favoritesOnly});
  final bool searching;
  final bool hasCafes;
  final bool favoritesOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filters = ref.watch(amenityFiltersProvider);
    if (!hasCafes) {
      return const EmptyView(
        icon: Icons.storefront_outlined,
        title: 'No cafés yet',
        message: 'The café list is empty. An admin can add cafés or import the curated CSV.',
      );
    }
    if (favoritesOnly && !searching && filters.isEmpty) {
      return EmptyView(
        icon: Icons.favorite_border_rounded,
        title: 'No favorites yet',
        message: 'Tap the heart on a café to save it here.',
        actionLabel: 'Show all cafés',
        onAction: () => ref.read(exploreFavoritesOnlyProvider.notifier).clear(),
      );
    }
    final anyFilter = filters.isNotEmpty || favoritesOnly;
    return EmptyView(
      icon: Icons.search_off_rounded,
      title: searching ? 'No cafés match your search' : 'No cafés match these filters',
      message: searching ? 'Try a café name or an area such as IT Park, Lahug or Banilad.' : 'Try removing a filter.',
      actionLabel: anyFilter ? 'Clear filters' : null,
      onAction: anyFilter
          ? () {
              ref.read(amenityFiltersProvider.notifier).clear();
              ref.read(exploreFavoritesOnlyProvider.notifier).clear();
            }
          : null,
    );
  }
}
