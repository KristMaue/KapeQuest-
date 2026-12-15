import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kapequest/core/routing/redirect.dart';
import 'package:kapequest/core/routing/routes.dart';
import 'package:kapequest/core/utils/geo.dart';
import 'package:kapequest/core/utils/week.dart';
import 'package:kapequest/features/discovery/application/cafe_service.dart';
import 'package:kapequest/features/discovery/application/location_service.dart';
import 'package:kapequest/features/discovery/data/cafe_repository.dart';
import 'package:kapequest/features/explore/presentation/widgets/cafe_card.dart';
import 'package:kapequest/shared/models/cafe.dart';
import 'package:kapequest/shared/models/community.dart';
import 'package:kapequest/shared/models/levels.dart';
import 'package:kapequest/shared/models/review.dart';

void main() {
  group('Levels (SDD Appendix B)', () {
    test('thresholds and titles', () {
      expect(Levels.forXp(0).title, 'Coffee Curious');
      expect(Levels.forXp(99).level, 1);
      expect(Levels.forXp(100).title, 'Bean Seeker');
      expect(Levels.forXp(300).title, 'Café Hopper');
      expect(Levels.forXp(600).title, 'Barista Master');
      expect(Levels.forXp(1000).title, 'Roast Ranger');
      expect(Levels.forXp(1600).title, 'Cebu Coffee Legend');
      expect(Levels.next(1600), isNull);
    });

    test('XP rewards', () {
      expect(XpRewards.firstCheckIn, 20);
      expect(XpRewards.questCompleted, 50);
      expect(XpRewards.returnVisitQuest, 30);
      expect(XpRewards.comboQuest, 100);
    });
  });

  group('PhWeek (Asia/Manila, UTC+8)', () {
    test('week rolls over at Monday 00:00 PHT, not UTC', () {
      expect(PhWeek.weekId(DateTime.utc(2026, 12, 6, 15, 59)), '2026-W49'); // Sun 23:59 PHT
      expect(PhWeek.weekId(DateTime.utc(2026, 12, 6, 16, 0)), '2026-W50'); // Mon 00:00 PHT
      expect(PhWeek.previousWeekId(DateTime.utc(2026, 12, 7)), '2026-W49');
    });

    test('ISO year boundary', () {
      expect(PhWeek.weekId(DateTime.utc(2027, 1, 1, 4)), '2026-W53');
      expect(PhWeek.weekId(DateTime.utc(2027, 1, 4, 4)), '2027-W01');
    });

    test('voting closes Sunday 11:59 PM PHT', () {
      final close = PhWeek.votingClosesAt(DateTime.utc(2026, 12, 8));
      expect(close, DateTime.utc(2026, 12, 13, 15, 59));
      expect(PhWeek.isVotingOpen(DateTime.utc(2026, 12, 13, 15, 58)), isTrue);
      expect(PhWeek.isVotingOpen(DateTime.utc(2026, 12, 13, 15, 59, 30)), isFalse);
    });

    test('day key uses PHT date', () {
      expect(PhWeek.dayKey(DateTime.utc(2026, 12, 7, 17)), '2026-12-08');
    });
  });

  group('Geo', () {
    test('distance', () {
      expect(Geo.distanceMeters(10, 123, 11, 123), closeTo(111195, 50));
      expect(Geo.distanceMeters(10.3, 123.9, 10.3, 123.9), 0);
    });

    test('geohash matches the reference encoding', () {
      expect(Geo.geohash(57.64911, 10.40744, precision: 11), 'u4pruydqqvj');
    });

    test('neighbour cells cover the 3x3 block', () {
      final cells = GeohashCells.withNeighbours('u4pru');
      expect(cells, hasLength(9));
      expect(cells, contains('u4pru'));
      expect(cells.toSet(), hasLength(9));
    });
  });

  group('Café hours and filters', () {
    // 2026-12-07 is a Monday.
    DateTime pht(int day, int h, [int m = 0]) => DateTime.utc(2026, 12, day, h, m).subtract(const Duration(hours: 8));
    const overnight = Cafe(id: 'a', name: 'Night Brew', hours: {1: DayHours(18 * 60, 2 * 60)}, amenities: {Amenity.wifi});
    const day = Cafe(id: 'b', name: 'Day Cup', hours: {1: DayHours(7 * 60, 22 * 60)}, amenities: {Amenity.quiet, Amenity.outlets});
    const allDay = Cafe(id: 'c', name: 'Always Open', is24h: true);

    test('regular and overnight hours in PHT', () {
      expect(day.isOpenAt(pht(7, 7)), isTrue);
      expect(day.isOpenAt(pht(7, 22)), isFalse);
      expect(overnight.isOpenAt(pht(7, 23)), isTrue);
      expect(overnight.isOpenAt(pht(8, 1, 30)), isTrue); // Tuesday early morning, from Monday's hours
      expect(overnight.isOpenAt(pht(8, 2)), isFalse);
      expect(allDay.isOpenAt(pht(9, 4)), isTrue);
    });

    test('filters combine with AND', () {
      final now = pht(7, 12);
      expect(day.matches({AmenityFilter.quiet, AmenityFilter.outlets, AmenityFilter.openNow}, now), isTrue);
      expect(day.matches({AmenityFilter.wifi}, now), isFalse);
      expect(allDay.matches({AmenityFilter.open24}, now), isTrue);
      expect(overnight.matches({AmenityFilter.openNow}, now), isFalse);
    });

    test('no hours listed is unknown, not closed', () {
      const noHours = Cafe(id: 'e', name: 'Imported Café', source: 'openstreetmap');
      final s = noHours.statusAt(pht(7, 12));
      expect(noHours.hasHours, isFalse);
      expect(s.known, isFalse);
      expect(s.label, 'Hours not listed');
      expect(noHours.fromOpenStreetMap, isTrue);
      expect(day.statusAt(pht(7, 23)).known, isTrue);
      expect(allDay.hasHours, isTrue);
    });

    test('community photo is the cover only without an admin cover', () {
      final community = Cafe.fromMap('f', {
        'name': 'Photo Café',
        'communityCover': {'photoId': 'p1', 'storagePath': 'quest_photos/u1/p1.jpg'},
      });
      expect(community.coverUrl, isNull);
      expect(community.coverPhotoPath, 'quest_photos/u1/p1.jpg');
      final withAdminCover = Cafe.fromMap('g', {
        'name': 'Covered Café',
        'photos': ['https://example.com/cover.jpg'],
        'communityCover': {'photoId': 'p1', 'storagePath': 'quest_photos/u1/p1.jpg'},
      });
      expect(withAdminCover.coverUrl, 'https://example.com/cover.jpg');
      expect(withAdminCover.coverPhotoPath, isNull);
      expect(Cafe.fromMap('h', {'name': 'Bare', 'communityCover': null}).coverPhotoPath, isNull);
    });

    test('search ignores case and accents', () {
      const c = Cafe(id: 'd', name: 'Café Niño', address: 'IT Park, Lahug');
      expect(c.matchesQuery('cafe nino'), isTrue);
      expect(c.matchesQuery('lahug'), isTrue);
      expect(c.matchesQuery('mandaue'), isFalse);
    });
  });

  group('Recommendation order', () {
    Cafe cafe(String id, double lat) => Cafe(id: id, name: id, lat: lat, lng: 123.9, is24h: true);
    final cafes = [cafe('near', 10.30), cafe('far', 10.40), cafe('ranked2', 10.50), cafe('ranked1', 10.60), cafe('winner', 10.70)];
    const me = UserLocation(lat: 10.30, lng: 123.9);

    test('Café of the Week, then weekly ranking, then distance', () {
      final out = CafeService.recommend(
        cafes: cafes,
        filters: const {},
        query: '',
        now: DateTime.utc(2026, 12, 7),
        location: me,
        cafeOfWeekId: 'winner',
        weeklyTop: const [
          LeaderboardEntry(cafeId: 'ranked1', cafeName: 'ranked1', points: 20, voterCount: 4),
          LeaderboardEntry(cafeId: 'ranked2', cafeName: 'ranked2', points: 9, voterCount: 3),
        ],
      );
      expect(out.map((v) => v.cafe.id), ['winner', 'ranked1', 'ranked2', 'near', 'far']);
      expect(out[1].weeklyRank, 1);
    });

    test('filters and search still apply to featured cafés', () {
      final out = CafeService.recommend(
        cafes: cafes,
        filters: const {AmenityFilter.wifi},
        query: '',
        now: DateTime.utc(2026, 12, 7),
        cafeOfWeekId: 'winner',
      );
      expect(out, isEmpty);
    });
  });

  test('ballot points are 5..1 by rank', () {
    const b = Ballot(weekId: '2026-W50', rankings: ['a', 'b', 'c', 'd', 'e']);
    expect([for (final id in ['a', 'b', 'c', 'd', 'e', 'x']) b.points(id)], [5, 4, 3, 2, 1, 0]);
  });

  group('Route guard', () {
    const signedOut = RouteGuardState(onboardingSeen: true, authResolved: true, signedIn: false, needsVerification: false);
    const unverified = RouteGuardState(onboardingSeen: true, authResolved: true, signedIn: true, needsVerification: true);
    const explorer = RouteGuardState(onboardingSeen: true, authResolved: true, signedIn: true, needsVerification: false, isAdmin: false);
    const admin = RouteGuardState(onboardingSeen: true, authResolved: true, signedIn: true, needsVerification: false, isAdmin: true);

    test('first launch shows onboarding', () {
      const fresh = RouteGuardState(onboardingSeen: false, authResolved: true, signedIn: false, needsVerification: false);
      expect(resolveRedirect(Routes.explore, fresh), Routes.onboarding);
    });

    test('signed-out users go to sign in', () {
      expect(resolveRedirect(Routes.map, signedOut), Routes.signIn);
      expect(resolveRedirect(Routes.signUp, signedOut), isNull);
    });

    test('unverified email is held at verification', () {
      expect(resolveRedirect(Routes.leaderboard, unverified), Routes.verifyEmail);
    });

    test('admin area requires the admin claim', () {
      expect(resolveRedirect(Routes.adminCafes, explorer), Routes.explore);
      expect(resolveRedirect(Routes.adminCafes, admin), isNull);
      expect(resolveRedirect(Routes.cafe('x'), explorer), isNull);
    });
  });

  group('Reviews and ratings', () {
    test('café rating parses, ignores empty summaries and formats labels', () {
      final c = Cafe.fromMap('c1', {'name': 'Kape', 'rating': {'avg': 4.25, 'count': 12}});
      expect(c.rating!.average, 4.25);
      expect(c.rating!.averageLabel, '4.3');
      expect(c.rating!.countLabel, '12 reviews');
      expect(c.rating!.short, '★ 4.3 (12)');
      expect(CafeRating.fromMap({'avg': 5, 'count': 1})!.countLabel, '1 review');
      expect(Cafe.fromMap('c2', {'name': 'X'}).rating, isNull);
      expect(Cafe.fromMap('c3', {'name': 'X', 'rating': null}).rating, isNull);
      expect(CafeRating.fromMap({'avg': 0, 'count': 0}), isNull);
    });

    test('review parses with safe defaults', () {
      final r = Review.fromMap(Review.docId('cafe1', 'u1'), {
        'cafeId': 'cafe1',
        'uid': 'u1',
        'rating': 9,
        'text': '  Great latte  ',
        'authorName': ' ',
      });
      expect(r.id, 'cafe1_u1');
      expect(r.rating, 5);
      expect(r.text, 'Great latte');
      expect(r.authorName, 'Explorer');
      expect(r.hidden, isFalse);
      expect(Review.fromMap('x', {'rating': 0}).rating, 1);
    });

    test('rating shows first in the card meta line', () {
      final c = Cafe.fromMap('c1', {'name': 'Kape', 'address': 'Lahug, Cebu City', 'rating': {'avg': 4.5, 'count': 2}});
      expect(cafeMetaLine(c).startsWith('★ 4.5 (2)'), isTrue);
      expect(cafeMetaLine(Cafe.fromMap('c2', {'name': 'X', 'address': 'Lahug, Cebu City'})).contains('★'), isFalse);
    });
  });

  group('Filter and sort by rating', () {
    final now = DateTime.utc(2026, 12, 15, 4);
    const me = UserLocation(lat: 10.30, lng: 123.90);
    Cafe cafe(String id, {double? avg, int count = 0, double lat = 10.30}) => Cafe.fromMap(id, {
          'name': id,
          'geo': GeoPoint(lat, 123.90),
          if (avg != null) 'rating': {'avg': avg, 'count': count},
        });
    final cafes = [
      cafe('near-unrated', lat: 10.300),
      cafe('far-4.8', avg: 4.8, count: 3, lat: 10.40),
      cafe('mid-4.8-many', avg: 4.8, count: 20, lat: 10.35),
      cafe('near-3.9', avg: 3.9, count: 5, lat: 10.301),
      cafe('far-5', avg: 5, count: 1, lat: 10.45),
    ];
    List<String> ids(List<CafeView> v) => [for (final x in v) x.cafe.id];

    test('4★ & up keeps only cafés averaging at least 4 stars', () {
      final out = CafeService.recommend(cafes: cafes, filters: {AmenityFilter.topRated}, query: '', now: now, location: me);
      expect(ids(out).toSet(), {'far-4.8', 'mid-4.8-many', 'far-5'});
    });

    test('top rated: highest average, then more reviews, unrated last', () {
      final out = CafeService.recommend(cafes: cafes, filters: const {}, query: '', now: now, location: me, sort: CafeSort.rating);
      expect(ids(out), ['far-5', 'mid-4.8-many', 'far-4.8', 'near-3.9', 'near-unrated']);
    });

    test('nearest sort ignores ratings and the weekly ranking', () {
      final out = CafeService.recommend(
        cafes: cafes,
        filters: const {},
        query: '',
        now: now,
        location: me,
        cafeOfWeekId: 'far-5',
        sort: CafeSort.distance,
      );
      expect(ids(out), ['near-unrated', 'near-3.9', 'mid-4.8-many', 'far-4.8', 'far-5']);
    });

    test('recommended still puts the Café of the Week first', () {
      final out = CafeService.recommend(cafes: cafes, filters: const {}, query: '', now: now, location: me, cafeOfWeekId: 'far-5');
      expect(ids(out).first, 'far-5');
      expect(ids(out)[1], 'near-unrated');
    });
  });
}
