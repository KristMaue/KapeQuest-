import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kapequest/features/discovery/application/cafe_service.dart';
import 'package:kapequest/features/gallery/gallery_service.dart';
import 'package:kapequest/features/notifications/notification_service.dart';
import 'package:kapequest/features/passport/application/passport_services.dart';
import 'package:kapequest/features/quests/application/quest_service.dart';
import 'package:kapequest/features/quests/presentation/quest_camera_screen.dart';
import 'package:kapequest/shared/models/cafe.dart';
import 'package:kapequest/shared/models/passport.dart';
import 'package:kapequest/shared/models/quest.dart';
import 'package:kapequest/shared/models/rewards.dart';
import 'package:mocktail/mocktail.dart';

import '../widget_test_utils.dart';

class _MockQuests extends Mock implements QuestService {}

class _MockGallery extends Mock implements GalleryService {}

class _MockNotifications extends Mock implements NotificationService {}

/// A 1×1 PNG, standing in for the camera's photo.
final _photo = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

/// A phone camera without hardware: one back camera that "takes" [_photo].
class _FakeCamera extends CameraPlatform {
  _FakeCamera({this.cameras = const [CameraDescription(name: 'back', lensDirection: CameraLensDirection.back, sensorOrientation: 90)]});
  final List<CameraDescription> cameras;
  int shots = 0;
  final _never = StreamController<CameraErrorEvent>.broadcast();

  @override
  Future<List<CameraDescription>> availableCameras() async => cameras;
  @override
  Future<int> createCameraWithSettings(CameraDescription d, MediaSettings s) async => 1;
  @override
  Stream<CameraInitializedEvent> onCameraInitialized(int id) =>
      Stream.value(CameraInitializedEvent(id, 1920, 1080, ExposureMode.auto, false, FocusMode.auto, false));
  @override
  Stream<CameraErrorEvent> onCameraError(int id) => _never.stream;
  @override
  Stream<DeviceOrientationChangedEvent> onDeviceOrientationChanged() => const Stream.empty();
  @override
  Future<void> initializeCamera(int id, {ImageFormatGroup imageFormatGroup = ImageFormatGroup.unknown}) async {}
  @override
  Widget buildPreview(int id) => const ColoredBox(color: Colors.black);
  @override
  Future<void> setFlashMode(int id, FlashMode mode) async {}
  @override
  Future<XFile> takePicture(int id) async {
    shots++;
    return XFile.fromData(_photo, mimeType: 'image/png');
  }

  @override
  Future<void> dispose(int id) async {}
}

/// Starts the test with a quest already running, as after "Start quest".
class _RunningQuest extends ActiveQuest {
  _RunningQuest(this.session);
  final QuestSession? session;
  @override
  QuestSession? build() => session;
}

const _cafe = Cafe(id: 'kapel', name: 'Kapel', address: 'Lahug, Cebu City', lat: 10.29568, lng: 123.88022);
const _quest = Quest(id: 'cd01', title: 'Photograph the café’s logo.', instructions: 'Find the logo and take a clear photo.', xpReward: 50);

QuestSession _session({bool needsNote = false}) => QuestSession(
      submissionId: 'bloom_kapel_cd01_2026-W51',
      cafeId: 'kapel',
      questId: 'cd01',
      title: _quest.title,
      instructions: _quest.instructions,
      needsNote: needsNote,
      timeLimitMin: 30,
      expiresAt: DateTime.now().add(const Duration(minutes: 30)),
    );

/// The Semantics widget the screen labels for screen readers (the shutter, the
/// visibility segments), found by its label.
Finder _labelled(String label) => find.byWidgetPredicate((w) => w is Semantics && w.properties.label == label);

const _accepted = QuestResult(photoId: 'p1', visibility: 'public', xpAwarded: 50, returnVisit: false, badges: ['Detail Detective']);

void main() {
  late _MockQuests quests;
  late _MockGallery gallery;
  late _FakeCamera camera;

  setUpAll(() {
    registerFallbackValue(_session());
    registerFallbackValue(Uint8List(0));
  });

  setUp(() {
    quests = _MockQuests();
    gallery = _MockGallery();
    camera = _FakeCamera();
    CameraPlatform.instance = camera;
    when(() => quests.compress(any())).thenAnswer((i) async => i.positionalArguments.first as Uint8List);
    when(() => gallery.setVisibility(any(), public: any(named: 'public'))).thenAnswer((_) async {});
  });

  Future<void> pumpQuest(WidgetTester tester, {QuestSession? session, Map<String, Stamp> stamps = const {}}) async {
    usePhoneScreen(tester);
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final notifications = _MockNotifications();
    when(() => notifications.pushAvailable).thenReturn(false);
    await tester.pumpWidget(testRouterApp(
      QuestCameraScreen(cafeId: _cafe.id),
      overrides: [
        activeQuestProvider.overrideWith(() => _RunningQuest(session)),
        cafeProvider.overrideWith((ref, id) => Stream.value(_cafe)),
        questProvider.overrideWith((ref, id) => Stream.value(_quest)),
        myStampsProvider.overrideWith((ref) => Stream.value(stamps)),
        questServiceProvider.overrideWithValue(quests),
        galleryServiceProvider.overrideWithValue(gallery),
        notificationServiceProvider.overrideWithValue(notifications),
      ],
    ));
    await tester.pumpAndSettle();
  }

  QuestSession? running(WidgetTester tester) =>
      ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(activeQuestProvider);

  /// Scrolls to the bottom of the quest screen, where the shutter and buttons
  /// are on a phone, then taps [finder].
  Future<void> tapBelow(WidgetTester tester, Finder finder) async {
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.tap(finder);
  }

  Future<void> capture(WidgetTester tester) async {
    await tapBelow(tester, _labelled('Take photo'));
    await tester.pumpAndSettle();
  }

  /// Submits, then waits for the celebration (the busy overlay spins behind it).
  Future<void> submit(WidgetTester tester) async {
    await tapBelow(tester, find.text('Submit'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }

  void acceptWith(QuestResult result) => when(() => quests.submit(any(), any(), note: any(named: 'note'), onStage: any(named: 'onStage')))
      .thenAnswer((_) async => result);

  testWidgets('says no quest is running without a session', (tester) async {
    await pumpQuest(tester);
    expect(find.text('No quest running'), findsOneWidget);
    expect(camera.shots, 0);
  });

  testWidgets('shows the quest, its reward and the live camera', (tester) async {
    await pumpQuest(tester, session: _session());

    expect(find.text('Weekly Cafe Quest'), findsOneWidget);
    expect(find.text(_quest.title), findsOneWidget);
    expect(find.text('Gold Stamp +50 XP'), findsOneWidget);
    expect(find.text('Live Camera'), findsOneWidget);
    expect(find.text('Submit'), findsNothing);
  });

  testWidgets('captures a photo, and Retake goes back to the camera', (tester) async {
    await pumpQuest(tester, session: _session());

    await capture(tester);
    expect(camera.shots, 1);
    expect(find.text('Captured'), findsOneWidget);
    expect(find.text('Submit'), findsOneWidget);

    await tapBelow(tester, find.text('Retake'));
    await tester.pumpAndSettle();
    expect(find.text('Live Camera'), findsOneWidget);
    expect(find.text('Submit'), findsNothing);
  });

  testWidgets('an accepted quest celebrates the gold stamp and badge, then closes', (tester) async {
    acceptWith(_accepted);
    await pumpQuest(tester, session: _session());
    await capture(tester);
    await submit(tester);

    expect(find.text('Gold stamp earned!'), findsOneWidget);
    expect(find.text('+50 XP'), findsOneWidget);
    expect(find.text('Badge: Detail Detective'), findsOneWidget);
    expect(find.text('Photo shown in the café gallery'), findsOneWidget);

    await tester.tap(find.text('Nice!'));
    await tester.pumpAndSettle();
    expect(find.text('Popped: null'), findsOneWidget);
    expect(running(tester), isNull);
    verify(() => quests.submit(any(), any(), note: null, onStage: any(named: 'onStage'))).called(1);
    verifyNever(() => gallery.setVisibility(any(), public: any(named: 'public')));
  });

  testWidgets('keeps the photo private when the user chose Private', (tester) async {
    acceptWith(_accepted); // the server's default was public
    await pumpQuest(tester, session: _session());
    await tapBelow(tester, _labelled('Private'));
    await capture(tester);
    await submit(tester);

    expect(find.text('Photo kept private'), findsOneWidget);
    verify(() => gallery.setVisibility('p1', public: false)).called(1);
  });

  testWidgets('a return visit shows the smaller reward', (tester) async {
    await pumpQuest(tester, session: _session(), stamps: {
      'kapel': const Stamp(cafeId: 'kapel', cafeName: 'Kapel', state: StampState.gold),
    });
    expect(find.text('+30 XP · return visit'), findsOneWidget);
  });

  testWidgets('note quests need a short note before submitting', (tester) async {
    acceptWith(_accepted);
    await pumpQuest(tester, session: _session(needsNote: true));
    await capture(tester);

    await tester.enterText(find.byType(TextField), 'ok');
    await tapBelow(tester, find.text('Submit'));
    await tester.pumpAndSettle();
    expect(find.text('Add a short note for this quest (at least 3 characters).'), findsOneWidget);
    verifyNever(() => quests.submit(any(), any(), note: any(named: 'note'), onStage: any(named: 'onStage')));

    // Let the error snackbar go away; it covers the Submit button.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '  Smooth and nutty  ');
    await submit(tester);
    verify(() => quests.submit(any(), any(), note: 'Smooth and nutty', onStage: any(named: 'onStage'))).called(1);
  });

  testWidgets('a refused quest explains why and lets the user try again', (tester) async {
    when(() => quests.submit(any(), any(), note: any(named: 'note'), onStage: any(named: 'onStage'))).thenThrow(
      FirebaseFunctionsException(code: 'failed-precondition', message: 'You left the café. You’re about 140 m away; you need to be within 50 m.'),
    );
    await pumpQuest(tester, session: _session());
    await capture(tester);
    await tapBelow(tester, find.text('Submit'));
    await tester.pumpAndSettle();

    expect(find.text('Quest not accepted'), findsOneWidget);
    expect(find.textContaining('You left the café.'), findsOneWidget);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Submit'), findsOneWidget, reason: 'the photo stays, ready to resubmit');
    expect(running(tester), isNotNull);
  });

  testWidgets('when time is up, the quest ends and the screen closes', (tester) async {
    when(() => quests.submit(any(), any(), note: any(named: 'note'), onStage: any(named: 'onStage'))).thenThrow(
      FirebaseFunctionsException(code: 'failed-precondition', message: 'Time is up. The 30-minute window has closed; start the quest again.'),
    );
    await pumpQuest(tester, session: _session());
    await capture(tester);
    await tapBelow(tester, find.text('Submit'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Back to café'));
    await tester.pumpAndSettle();
    expect(find.text('Popped: null'), findsOneWidget);
    expect(running(tester), isNull);
  });

  testWidgets('skipping keeps the visit stamp and ends the quest', (tester) async {
    await pumpQuest(tester, session: _session());

    await tapBelow(tester, find.text('Skip Quest · Keep Visit Stamp'));
    await tester.pumpAndSettle();
    expect(find.text('Skip this quest?'), findsOneWidget);
    await tester.tap(find.text('Skip quest'));
    await tester.pumpAndSettle();

    expect(find.text('Popped: null'), findsOneWidget);
    expect(running(tester), isNull);
  });

  testWidgets('explains when the phone has no camera', (tester) async {
    CameraPlatform.instance = _FakeCamera(cameras: const []);
    await pumpQuest(tester, session: _session());
    expect(find.text('No camera found on this device.'), findsOneWidget);
  });
}
