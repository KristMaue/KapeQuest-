import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kapequest/features/authentication/application/auth_providers.dart';
import 'package:kapequest/features/checkin/check_in_service.dart';
import 'package:kapequest/features/discovery/application/cafe_service.dart';
import 'package:kapequest/features/discovery/application/location_service.dart';
import 'package:kapequest/features/map/presentation/map_screen.dart';
import 'package:kapequest/features/map/presentation/widgets/map_pins.dart';
import 'package:kapequest/features/passport/application/passport_services.dart';
import 'package:kapequest/features/quests/application/quest_service.dart';
import 'package:kapequest/shared/models/cafe.dart';
import 'package:kapequest/shared/models/passport.dart';
import 'package:kapequest/shared/models/review.dart';
import 'package:kapequest/shared/models/rewards.dart';
import 'package:mocktail/mocktail.dart';

import '../widget_test_utils.dart';

class _MockLocationService extends Mock implements LocationService {}

/// The phone's location without GPS; [access] is what "turn on location" returns.
class _FakeLocation extends UserLocationController {
  _FakeLocation(this.location, this.access);
  final UserLocation? location;
  final LocationAccess access;

  @override
  Future<UserLocation?> build() async => location;

  @override
  Future<LocationAccess> enable() async => access;
}

class _RunningQuest extends ActiveQuest {
  _RunningQuest(this.session);
  final QuestSession? session;
  @override
  QuestSession? build() => session;
}

/// The map opens on Cebu City (10.3157, 123.8854) before the location arrives, so the
/// test cafés sit there, where their pins are on screen.
const _kapel = Cafe(
  id: 'kapel', name: 'Kapel', address: 'Lahug, Cebu City', lat: 10.3157, lng: 123.8854,
  is24h: true, amenities: {Amenity.wifi}, activeQuestId: 'cd01', rating: CafeRating(4.6, 5),
);
const _psalms = Cafe(id: 'psalms', name: 'Psalms Coffee', address: 'Banilad, Cebu City', lat: 10.3197, lng: 123.8854);
const _unpinned = Cafe(id: 'unpinned', name: 'No Pin Café', address: 'Cebu City');

/// Next to Kapel, so it is listed first (nearest).
const _nearKapel = UserLocation(lat: 10.3158, lng: 123.8854);

void main() {
  late _MockLocationService locationService;

  setUpAll(() => registerFallbackValue(LocationAccess.granted));
  setUp(() {
    locationService = _MockLocationService();
    when(() => locationService.openSettings(any())).thenAnswer((_) async {});
  });

  Future<void> pumpMap(
    WidgetTester tester, {
    UserLocation? at = _nearKapel,
    LocationAccess access = LocationAccess.granted,
    QuestSession? quest,
  }) async {
    usePhoneScreen(tester);
    await tester.pumpWidget(testRouterApp(
      const MapScreen(),
      otherPaths: const ['/cafe/:id', '/cafe/:id/quest'],
      overrides: [
        authStateProvider.overrideWith((ref) => Stream.value(null)),
        activeCafesProvider.overrideWith((ref) => Stream.value(const [_kapel, _psalms, _unpinned])),
        myStampsProvider.overrideWith((ref) => Stream.value(const {
              'kapel': Stamp(cafeId: 'kapel', cafeName: 'Kapel', state: StampState.gold),
              'psalms': Stamp(cafeId: 'psalms', cafeName: 'Psalms Coffee', state: StampState.visit),
            })),
        checkedInTodayProvider.overrideWith((ref, id) => Stream.value(false)),
        userLocationProvider.overrideWith(() => _FakeLocation(at, access)),
        locationServiceProvider.overrideWithValue(locationService),
        activeQuestProvider.overrideWith(() => _RunningQuest(quest)),
      ],
    ));
    await tester.pumpAndSettle();
  }

  Finder pin(String name) => find.byWidgetPredicate((w) => w is MapPin && w.name == name);
  Finder labelled(String label) => find.byWidgetPredicate((w) => w is Semantics && w.properties.label == label);

  /// Pulls the café list up from its peek height.
  Future<void> openList(WidgetTester tester) async {
    await tester.drag(find.textContaining('on the map'), const Offset(0, -300));
    await tester.pumpAndSettle();
  }

  testWidgets('pins every café with a location and lists them nearest first', (tester) async {
    await pumpMap(tester);

    expect(find.text('Cebu Cafe Map'), findsOneWidget);
    expect(find.text('2 cafés on the map'), findsOneWidget);
    expect(pin('Kapel'), findsOneWidget);
    expect(pin('Psalms Coffee'), findsOneWidget);
    expect(pin('No Pin Café'), findsNothing);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);

    await openList(tester);
    Finder row(String name) => find.descendant(of: find.byType(ListTile), matching: find.text(name));
    final kapelRow = tester.getTopLeft(row('Kapel'));
    final psalmsRow = tester.getTopLeft(row('Psalms Coffee'));
    expect(kapelRow.dy, lessThan(psalmsRow.dy));
    expect(find.textContaining('★ 4.6 (5) · Lahug'), findsOneWidget);
  });

  testWidgets('tapping a pin shows the café card with its stamp', (tester) async {
    await pumpMap(tester);
    await tester.tap(pin('Kapel'));
    await tester.pumpAndSettle();

    expect(find.text('Gold Stamp'), findsWidgets); // the legend has one too
    expect(find.textContaining('Open · 24 hours'), findsOneWidget);
    expect(labelled('Check In'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(labelled('Check In'), findsNothing);
    expect(find.text('2 cafés on the map'), findsOneWidget);
  });

  testWidgets('Check In on the card opens the café page', (tester) async {
    await pumpMap(tester);
    await openList(tester);
    await tester.tap(find.descendant(of: find.byType(ListTile), matching: find.text('Psalms Coffee')));
    await tester.pumpAndSettle();

    expect(find.text('Visited Stamp'), findsOneWidget);
    await tester.tap(labelled('Check In'));
    await tester.pumpAndSettle();
    expect(find.text('Opened /cafe/psalms'), findsOneWidget);
  });

  testWidgets('Quest is disabled without a quest and resumes a running one', (tester) async {
    final session = QuestSession(
      submissionId: 's1', cafeId: 'kapel', questId: 'cd01', title: 'Photograph the logo.', instructions: '',
      needsNote: false, timeLimitMin: 30, expiresAt: DateTime.now().add(const Duration(minutes: 20)),
    );
    await pumpMap(tester, quest: session);

    await tester.tap(pin('Psalms Coffee'));
    await tester.pumpAndSettle();
    expect(labelled('Quest, No quest this week'), findsOneWidget);

    await tester.tap(pin('Kapel'));
    await tester.pumpAndSettle();
    await tester.tap(labelled('Quest'));
    await tester.pumpAndSettle();
    expect(find.text('Opened /cafe/kapel/quest'), findsOneWidget);
  });

  testWidgets('search and filters narrow the map', (tester) async {
    await pumpMap(tester);
    await tester.tap(find.byTooltip('Search and filters'));
    await tester.pumpAndSettle();
    expect(find.text('Search & filter'), findsOneWidget);
    expect(find.text('Show 2 cafés'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'psalms');
    await tester.pumpAndSettle();
    expect(find.text('Show 1 café'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Wi-Fi'));
    await tester.pumpAndSettle();
    expect(find.text('Show 1 café'), findsOneWidget);
    await tester.tap(find.text('Show 1 café'));
    await tester.pumpAndSettle();

    expect(find.text('1 café on the map'), findsOneWidget);
    expect(pin('Kapel'), findsOneWidget);
    expect(pin('Psalms Coffee'), findsNothing);
    expect(find.byTooltip('Search and filters (active)'), findsOneWidget);
  });

  testWidgets('centring on the user asks for location when it is off', (tester) async {
    await pumpMap(tester, at: null, access: LocationAccess.deniedForever);
    await tester.tap(find.byTooltip('Center on my GPS location'));
    await tester.pumpAndSettle();

    expect(find.text('Allow location access to centre the map on you.'), findsOneWidget);
    verify(() => locationService.openSettings(LocationAccess.deniedForever)).called(1);
  });
}
