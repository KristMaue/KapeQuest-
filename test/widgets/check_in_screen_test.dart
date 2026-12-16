import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kapequest/features/authentication/application/auth_providers.dart';
import 'package:kapequest/features/checkin/check_in_screen.dart';
import 'package:kapequest/features/checkin/check_in_service.dart';
import 'package:kapequest/features/discovery/application/cafe_service.dart';
import 'package:kapequest/features/discovery/application/location_service.dart';
import 'package:kapequest/features/notifications/notification_service.dart';
import 'package:kapequest/features/passport/application/passport_services.dart';
import 'package:kapequest/shared/models/app_user.dart';
import 'package:kapequest/shared/models/cafe.dart';
import 'package:kapequest/shared/models/passport.dart';
import 'package:kapequest/shared/models/rewards.dart';
import 'package:mocktail/mocktail.dart';

import '../widget_test_utils.dart';

class _MockCheckIns extends Mock implements CheckInService {}

class _MockLocationService extends Mock implements LocationService {}

class _MockNotifications extends Mock implements NotificationService {}

/// The phone's location as the screen sees it, without GPS.
class _FakeLocation extends UserLocationController {
  _FakeLocation(this.location, this.access);
  final UserLocation? location;
  final LocationAccess access;
  int refreshes = 0;

  @override
  Future<UserLocation?> build() async => location;

  @override
  Future<LocationAccess> enable() async {
    refreshes++;
    return access;
  }
}

const _cafe = Cafe(id: 'kapel', name: 'Kapel', address: 'Lahug, Cebu City', lat: 10.29568, lng: 123.88022, is24h: true);

/// About [metres] north of the café.
UserLocation _north(double metres) => UserLocation(lat: _cafe.lat! + metres / 111195, lng: _cafe.lng!, accuracy: 8);

void main() {
  late _MockCheckIns checkIns;
  late _MockLocationService locationService;
  late _FakeLocation location;

  setUpAll(() => registerFallbackValue(LocationAccess.granted));

  setUp(() {
    checkIns = _MockCheckIns();
    locationService = _MockLocationService();
    when(() => locationService.openSettings(any())).thenAnswer((_) async {});
  });

  Future<void> pumpCheckIn(
    WidgetTester tester, {
    UserLocation? at,
    LocationAccess access = LocationAccess.granted,
    bool checkedInToday = false,
    Map<String, Stamp> stamps = const {},
  }) async {
    usePhoneScreen(tester);
    // As with "Remove animations" on the phone: no confetti, so frames settle.
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    location = _FakeLocation(at, access);
    final notifications = _MockNotifications();
    when(() => notifications.pushAvailable).thenReturn(false);
    await tester.pumpWidget(testRouterApp(
      CheckInScreen(cafeId: _cafe.id),
      overrides: [
        cafeProvider.overrideWith((ref, id) => Stream.value(_cafe)),
        currentUserProvider.overrideWith((ref) => Stream.value(const AppUser(uid: 'bloom', displayName: 'Bloom', xp: 120))),
        checkedInTodayProvider.overrideWith((ref, id) => Stream.value(checkedInToday)),
        myStampsProvider.overrideWith((ref) => Stream.value(stamps)),
        userLocationProvider.overrideWith(() => location),
        checkInServiceProvider.overrideWithValue(checkIns),
        locationServiceProvider.overrideWithValue(locationService),
        notificationServiceProvider.overrideWithValue(notifications),
      ],
    ));
    // While locating, a spinner turns forever, so pump a few frames instead of settling.
    if (at == null) {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    } else {
      await tester.pumpAndSettle();
    }
  }

  Finder button(String label) => find.bySemanticsLabel(label);

  testWidgets('within range: shows the distance and that the check-in is ready', (tester) async {
    await pumpCheckIn(tester, at: _north(20));

    expect(find.text('GPS Check-In'), findsOneWidget);
    expect(find.text('120 XP'), findsOneWidget);
    expect(find.text('Ready'), findsOneWidget);
    expect(find.text('20 m / 50 m'), findsOneWidget);
    expect(find.text('0 / 1 today'), findsOneWidget);
    expect(button('Check In Here (+20 XP)'), findsOneWidget);
  });

  testWidgets('a first visit celebrates the stamp and opens the quest', (tester) async {
    when(() => checkIns.checkIn('kapel')).thenAnswer(
      (_) async => const CheckInResult(newStamp: true, xpAwarded: 20, activeQuestTitle: 'Take a selfie with your cup.'),
    );
    await pumpCheckIn(tester, at: _north(20));

    await tester.tap(button('Check In Here (+20 XP)'));
    // The button's spinner keeps turning behind the dialog, so pump instead of settling.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Visit stamp collected!'), findsOneWidget);
    expect(find.text('Kapel is now in your stash.'), findsOneWidget);
    expect(find.text('+20 XP'), findsOneWidget);
    expect(find.text('Quest ready: Take a selfie with your cup.'), findsOneWidget);

    await tester.tap(find.text('See the quest'));
    await tester.pumpAndSettle();
    expect(find.text('Popped: quest'), findsOneWidget);
    verify(() => checkIns.checkIn('kapel')).called(1);
  });

  testWidgets('a return visit checks in without a new stamp', (tester) async {
    when(() => checkIns.checkIn('kapel')).thenAnswer((_) async => const CheckInResult(newStamp: false, xpAwarded: 0));
    await pumpCheckIn(tester, at: _north(20), stamps: {
      'kapel': const Stamp(cafeId: 'kapel', cafeName: 'Kapel', state: StampState.visit),
    });

    expect(button('Check In Here (+20 XP)'), findsNothing);
    await tester.tap(button('Check In Here'));
    await tester.pumpAndSettle();
    expect(find.text('Visit stamp collected!'), findsNothing);
    expect(find.text('Popped: null'), findsOneWidget);
  });

  testWidgets('out of range: refreshes the location instead of checking in', (tester) async {
    await pumpCheckIn(tester, at: _north(300));

    expect(find.text('Too far'), findsOneWidget);
    expect(find.text('300 m / 50 m'), findsOneWidget);
    final before = location.refreshes;
    await tester.tap(button('Out of range · Refresh location'));
    await tester.pumpAndSettle();

    expect(location.refreshes, before + 1);
    verifyNever(() => checkIns.checkIn(any()));
  });

  testWidgets('already checked in today: the button is done and disabled', (tester) async {
    await pumpCheckIn(tester, at: _north(20), checkedInToday: true);

    expect(find.text('Done'), findsOneWidget);
    expect(find.text('1 / 1 today'), findsOneWidget);
    await tester.tap(button('Checked in today'));
    await tester.pumpAndSettle();
    verifyNever(() => checkIns.checkIn(any()));
  });

  testWidgets('shows the server’s reason when it refuses the check-in', (tester) async {
    when(() => checkIns.checkIn('kapel')).thenThrow(FirebaseFunctionsException(
      code: 'failed-precondition',
      message: 'Move closer to the café to check in. You’re about 64 m away; you need to be within 50 m.',
    ));
    await pumpCheckIn(tester, at: _north(20));

    await tester.tap(button('Check In Here (+20 XP)'));
    await tester.pumpAndSettle();
    expect(find.textContaining('You’re about 64 m away'), findsOneWidget);
    expect(find.text('GPS Check-In'), findsOneWidget, reason: 'stays on the screen to try again');
    expect(button('Check In Here (+20 XP)'), findsOneWidget);
  });

  testWidgets('blocked location offers to open Settings', (tester) async {
    await pumpCheckIn(tester, access: LocationAccess.deniedForever);

    expect(find.text('Location is blocked'), findsOneWidget);
    await tester.tap(find.text('Open Settings'));
    await tester.pump(const Duration(milliseconds: 500));
    verify(() => locationService.openSettings(LocationAccess.deniedForever)).called(1);

    // With no fix yet the distance is unknown, not failed.
    expect(find.text('Waiting'), findsOneWidget);
    expect(find.text('– / 50 m'), findsOneWidget);
  });
}
