import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/providers.dart';
import '../../../shared/models/cafe.dart';
import '../../../shared/models/community.dart';
import '../../leaderboard/application/vote_service.dart';
import '../data/cafe_repository.dart';
import 'location_service.dart';

final cafeRepositoryProvider = Provider<CafeRepository>((ref) => CafeRepository(ref.watch(firestoreProvider)));

/// All active cafés (realtime; served from the offline cache when offline).
final activeCafesProvider = StreamProvider<List<Cafe>>((ref) => ref.watch(cafeRepositoryProvider).watchActive());

final cafeProvider = StreamProvider.autoDispose.family<Cafe?, String>(
  (ref, id) => ref.watch(cafeRepositoryProvider).watchCafe(id),
);

/// Amenity filters shared by Explore and Map, so switching tabs keeps them.
class AmenityFilters extends Notifier<Set<AmenityFilter>> {
  @override
  Set<AmenityFilter> build() => const {};

  void toggle(AmenityFilter f) => state = state.contains(f) ? ({...state}..remove(f)) : {...state, f};
  void clear() => state = const {};
}

final amenityFiltersProvider = NotifierProvider<AmenityFilters, Set<AmenityFilter>>(AmenityFilters.new);

/// Order of the Explore feed.
enum CafeSort {
  /// Café of the Week, then this week's ranking, then nearest.
  recommended('Recommended', Icons.auto_awesome_outlined),

  /// Highest average stars first; more reviews win ties; unrated last.
  rating('Top rated', Icons.star_rounded),

  /// Nearest first (needs location).
  distance('Nearest', Icons.near_me_outlined);

  const CafeSort(this.label, this.icon);
  final String label;
  final IconData icon;
}

class ExploreSort extends Notifier<CafeSort> {
  @override
  CafeSort build() => CafeSort.recommended;
  void set(CafeSort s) => state = s;
}

final exploreSortProvider = NotifierProvider<ExploreSort, CafeSort>(ExploreSort.new);

class SearchQuery extends Notifier<String> {
  @override
  String build() => '';
  void set(String q) => state = q;
}

final exploreQueryProvider = NotifierProvider<SearchQuery, String>(SearchQuery.new);
final mapQueryProvider = NotifierProvider<SearchQuery, String>(SearchQuery.new);

/// A café as shown in a list: distance and ranking context attached.
class CafeView {
  const CafeView({required this.cafe, this.distanceM, this.isCafeOfWeek = false, this.weeklyRank, this.weeklyPoints});
  final Cafe cafe;
  final double? distanceM;
  final bool isCafeOfWeek;
  final int? weeklyRank;
  final int? weeklyPoints;
}

/// SDD CafeService: filtering, search and the recommendation order.
abstract final class CafeService {
  /// Recommendation priority (requirements, Explore E):
  /// 1. the current Café of the Week;
  /// 2. cafés ranked on this week's leaderboard, by rank;
  /// 3. everything else matching the filters, nearest first (then by name).
  /// Filters and search always apply. [sort] other than recommended replaces
  /// this order (see [CafeSort]).
  static List<CafeView> recommend({
    required List<Cafe> cafes,
    required Set<AmenityFilter> filters,
    required String query,
    required DateTime now,
    UserLocation? location,
    String? cafeOfWeekId,
    List<LeaderboardEntry> weeklyTop = const [],
    CafeSort sort = CafeSort.recommended,
  }) {
    final rankById = {for (var i = 0; i < weeklyTop.length; i++) weeklyTop[i].cafeId: (i + 1, weeklyTop[i].points)};
    final views = [
      for (final c in cafes)
        if (c.matches(filters, now) && c.matchesQuery(query))
          CafeView(
            cafe: c,
            distanceM: c.distanceFrom(location?.lat, location?.lng),
            isCafeOfWeek: c.id == cafeOfWeekId,
            weeklyRank: rankById[c.id]?.$1,
            weeklyPoints: rankById[c.id]?.$2,
          ),
    ];
    int nearestThenName(CafeView a, CafeView b) {
      final da = a.distanceM, db = b.distanceM;
      if (da != null && db != null && da != db) return da.compareTo(db);
      if (da != null && db == null) return -1;
      if (da == null && db != null) return 1;
      return a.cafe.name.compareTo(b.cafe.name);
    }

    switch (sort) {
      case CafeSort.rating:
        views.sort((a, b) {
          final ra = a.cafe.rating, rb = b.cafe.rating;
          if (ra != null && rb == null) return -1;
          if (ra == null && rb != null) return 1;
          if (ra != null && rb != null) {
            final byAvg = rb.average.compareTo(ra.average);
            if (byAvg != 0) return byAvg;
            final byCount = rb.count.compareTo(ra.count);
            if (byCount != 0) return byCount;
          }
          return nearestThenName(a, b);
        });
      case CafeSort.distance:
        views.sort(nearestThenName);
      case CafeSort.recommended:
        int tier(CafeView v) => v.isCafeOfWeek ? 0 : (v.weeklyRank != null ? 1 : 2);
        views.sort((a, b) {
          final t = tier(a).compareTo(tier(b));
          if (t != 0) return t;
          if (tier(a) == 1) return a.weeklyRank!.compareTo(b.weeklyRank!);
          return nearestThenName(a, b);
        });
    }
    return views;
  }

  /// Cafés for the map and its search: filters and query, nearest first.
  static List<CafeView> forMap({
    required List<Cafe> cafes,
    required Set<AmenityFilter> filters,
    required String query,
    required DateTime now,
    UserLocation? location,
  }) {
    final out = [
      for (final c in cafes)
        if (c.hasLocation && c.matches(filters, now) && c.matchesQuery(query))
          CafeView(cafe: c, distanceM: c.distanceFrom(location?.lat, location?.lng)),
    ];
    out.sort((a, b) => (a.distanceM ?? double.infinity).compareTo(b.distanceM ?? double.infinity));
    return out;
  }
}

/// The Explore feed, recomputed whenever cafés, filters, search, location or
/// the weekly ranking change.
final exploreFeedProvider = Provider<AsyncValue<List<CafeView>>>((ref) {
  final cafes = ref.watch(activeCafesProvider);
  final filters = ref.watch(amenityFiltersProvider);
  final query = ref.watch(exploreQueryProvider);
  final location = ref.watch(userLocationProvider).value;
  final cotw = ref.watch(cafeOfWeekProvider).value;
  final top = ref.watch(leaderboardProvider).value ?? const <LeaderboardEntry>[];
  final sort = ref.watch(exploreSortProvider);
  return cafes.whenData((list) => CafeService.recommend(
        sort: sort,
        cafes: list,
        filters: filters,
        query: query,
        now: DateTime.now(),
        location: location,
        cafeOfWeekId: cotw?.winnerCafeId,
        weeklyTop: top,
      ));
});

final mapCafesProvider = Provider<AsyncValue<List<CafeView>>>((ref) {
  final cafes = ref.watch(activeCafesProvider);
  final filters = ref.watch(amenityFiltersProvider);
  final query = ref.watch(mapQueryProvider);
  final location = ref.watch(userLocationProvider).value;
  return cafes.whenData((list) => CafeService.forMap(
        cafes: list,
        filters: filters,
        query: query,
        now: DateTime.now(),
        location: location,
      ));
});
