import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kapequest/features/authentication/application/auth_providers.dart';
import 'package:kapequest/features/cafe/presentation/cafe_details_screen.dart';
import 'package:kapequest/features/checkin/check_in_service.dart';
import 'package:kapequest/features/discovery/application/cafe_service.dart';
import 'package:kapequest/features/discovery/application/location_service.dart';
import 'package:kapequest/features/favorites/favorite_service.dart';
import 'package:kapequest/features/gallery/gallery_service.dart';
import 'package:kapequest/features/leaderboard/application/vote_service.dart';
import 'package:kapequest/features/passport/application/passport_services.dart';
import 'package:kapequest/features/quests/application/quest_service.dart';
import 'package:kapequest/features/reviews/review_service.dart';
import 'package:kapequest/shared/models/cafe.dart';
import 'package:kapequest/shared/models/community.dart';
import 'package:kapequest/shared/models/passport.dart';
import 'package:kapequest/shared/models/quest.dart';
import 'package:kapequest/shared/models/review.dart';
import 'package:kapequest/shared/models/rewards.dart';
import 'package:mocktail/mocktail.dart';

import '../widget_test_utils.dart';

class _MockQuests extends Mock implements QuestService {}

class _FakeLocation extends UserLocationController {
  @override
  Future<UserLocation?> build() async => null;
}

class _NoQuestRunning extends ActiveQuest {
  @override
  QuestSession? build() => null;
}

const _kapel = Cafe(
  id: 'kapel', name: 'Kapel', address: 'Lahug, Cebu City', lat: 10.33, lng: 123.90,
  is24h: true, verified: true, amenities: {Amenity.wifi, Amenity.outlets}, activeQuestId: 'cd01',
);

/// A café with nothing filled in yet: unverified, no hours, no amenities, no quest.
const _bare = Cafe(id: 'bare', name: 'Bare Café', address: 'Cebu City');

const _quest = Quest(id: 'cd01', title: 'Photograph the café’s logo.', instructions: 'Find the logo and take a clear photo.', xpReward: 50);

QuestPhoto _photo(String id) => QuestPhoto(id: id, uid: 'u1', cafeId: 'kapel', storagePath: 'quests/$id.jpg', visibility: 'public');

void main() {
  late _MockQuests quests;

  setUp(() => quests = _MockQuests());

  Future<void> pumpCafe(
    WidgetTester tester, {
    Cafe? cafe = _kapel,
    Stamp? stamp,
    bool checkedIn = false,
    QuestSubmission? submission,
    int? rank,
  }) async {
    usePhoneScreen(tester);
    final id = cafe?.id ?? 'gone';
    await tester.pumpWidget(const SizedBox()); // a fresh app each time, when a test pumps twice
    await tester.pumpWidget(testRouterApp(
      CafeDetailsScreen(cafeId: id),
      otherPaths: const ['/cafe/:id/check-in', '/cafe/:id/quest', '/cafe/:id/gallery'],
      overrides: [
        authStateProvider.overrideWith((ref) => Stream.value(null)),
        cafeProvider.overrideWith((ref, id) => Stream.value(cafe)),
        myStampsProvider.overrideWith((ref) => Stream.value({id: ?stamp})),
        checkedInTodayProvider.overrideWith((ref, id) => Stream.value(checkedIn)),
        userLocationProvider.overrideWith(() => _FakeLocation()),
        leaderboardProvider.overrideWith((ref) => Stream.value([
              if (rank != null) LeaderboardEntry(cafeId: id, cafeName: 'Kapel', points: 12, voterCount: 4, rank: rank),
            ])),
        cafeGalleryProvider.overrideWith((ref, id) => Stream.value([_photo('p1'), _photo('p2')])),
        cafeReviewsProvider.overrideWith((ref, id) => Stream.value(const <Review>[])),
        favoritesProvider.overrideWith((ref) => Stream.value(const <String>{})),
        questProvider.overrideWith((ref, id) => Stream.value(_quest)),
        mySubmissionProvider.overrideWith((ref, key) => Stream.value(submission)),
        activeQuestProvider.overrideWith(() => _NoQuestRunning()),
        questServiceProvider.overrideWithValue(quests),
      ],
    ));
    await tester.pumpAndSettle();
  }

  /// Scrolls the page until [finder] is on screen.
  Future<void> scrollTo(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(finder, 200, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
  }

  testWidgets('shows the café’s stamp, rank, hours, amenities and gallery', (tester) async {
    await pumpCafe(tester, stamp: const Stamp(cafeId: 'kapel', cafeName: 'Kapel', state: StampState.gold), rank: 2);

    expect(find.textContaining('Kapel', findRichText: true), findsOneWidget);
    // A weekly rank takes the chip's place; the stamp shows in the line under the buttons.
    expect(find.text('#2 this week'), findsOneWidget);
    expect(find.text('Gold stamp'), findsNothing);
    expect(find.text('Open now · Open 24 hours'), findsOneWidget);
    expect(find.text('Verified Amenities'), findsOneWidget);
    for (final chip in ['Wi-Fi', 'Power Outlets', 'Open 24/7']) {
      expect(find.text(chip), findsOneWidget);
    }
    expect(find.text('Quiet Study Corner'), findsNothing);
    expect(find.text('2 public quest photos →'), findsOneWidget);
    expect(find.text('Weekly Rank #2'), findsOneWidget);
    expect(find.text('Gold stamp collected: you completed a quest here.'), findsOneWidget);

    // A gold stamp means the quest only pays the return-visit XP.
    await scrollTo(tester, find.text('+30 XP · return visit'));
    expect(find.text('Photograph the café’s logo.'), findsOneWidget);
  });

  testWidgets('a café with nothing listed says so instead of guessing', (tester) async {
    await pumpCafe(tester, cafe: _bare);

    expect(find.text('Not visited'), findsOneWidget);
    expect(find.text('Opening hours not listed yet'), findsOneWidget);
    expect(find.text('Amenities (not yet verified)'), findsOneWidget);
    expect(find.text('No amenities listed'), findsOneWidget);
    expect(find.text('Not ranked yet'), findsOneWidget);
    expect(find.textContaining('Check in to collect a visit stamp (+20 XP)'), findsOneWidget);

    await scrollTo(tester, find.text('No quest this week. New quests arrive every Monday at 12:00 AM.'));
  });

  testWidgets('a removed or inactive café is shown as unavailable', (tester) async {
    await pumpCafe(tester, cafe: null);
    expect(find.text('Café unavailable'), findsOneWidget);

    await pumpCafe(tester, cafe: const Cafe(id: 'shut', name: 'Shut Café', isActive: false));
    expect(find.text('Café unavailable'), findsOneWidget);
    expect(find.text('Shut Café'), findsNothing);
  });

  testWidgets('Check In and the locked quest both open the check-in page', (tester) async {
    await pumpCafe(tester);
    await tester.tap(find.text('Check In (50 m)'));
    await tester.pumpAndSettle();
    expect(find.text('Opened /cafe/kapel/check-in'), findsOneWidget);

    await pumpCafe(tester);
    await scrollTo(tester, find.text('Check in to unlock'));
    await tester.tap(find.text('Check in to unlock'));
    await tester.pumpAndSettle();
    expect(find.text('Opened /cafe/kapel/check-in'), findsOneWidget);
  });

  testWidgets('the gallery tile opens the café gallery', (tester) async {
    await pumpCafe(tester);
    await tester.tap(find.text('Cafe Gallery'));
    await tester.pumpAndSettle();
    expect(find.text('Opened /cafe/kapel/gallery'), findsOneWidget);
  });

  testWidgets('after checking in, Start Quest asks first and then opens the camera', (tester) async {
    when(() => quests.start('kapel')).thenAnswer((_) async => QuestSession(
          submissionId: 's1', cafeId: 'kapel', questId: 'cd01', title: _quest.title, instructions: _quest.instructions,
          needsNote: false, timeLimitMin: 30, expiresAt: DateTime.now().add(const Duration(minutes: 30)),
        ));
    await pumpCafe(tester, checkedIn: true, stamp: const Stamp(cafeId: 'kapel', cafeName: 'Kapel', state: StampState.visit));

    expect(find.text('Visited'), findsOneWidget); // no rank, so the chip shows the stamp
    expect(find.text('Checked in today'), findsOneWidget);
    expect(find.textContaining('Check In ('), findsNothing);
    await scrollTo(tester, find.text('Start Quest'));
    expect(find.text('Gold Stamp +50 XP'), findsOneWidget);

    // Cancelling the dialog starts nothing.
    await tester.tap(find.text('Start Quest'));
    await tester.pumpAndSettle();
    expect(find.text('Start the quest?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    verifyNever(() => quests.start(any()));

    await tester.tap(find.text('Start Quest'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    verify(() => quests.start('kapel')).called(1);
    expect(find.text('Opened /cafe/kapel/quest'), findsOneWidget);
  });

  testWidgets('a rejected attempt shows why, and an accepted one shows Completed', (tester) async {
    await pumpCafe(tester, checkedIn: true, submission: const QuestSubmission(id: 's1', status: 'rejected', rejectReason: 'The logo is not visible.'));
    await scrollTo(tester, find.text('Start Quest'));
    expect(find.text('Last attempt: The logo is not visible.'), findsOneWidget);

    await pumpCafe(tester, checkedIn: true, submission: const QuestSubmission(id: 's1', status: 'accepted'));
    await scrollTo(tester, find.text('Quest completed this week'));
    expect(find.text('Start Quest'), findsNothing);
    expect(find.textContaining('Last attempt'), findsNothing);
  });
}
