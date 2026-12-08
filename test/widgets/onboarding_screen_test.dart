import 'package:flutter_test/flutter_test.dart';
import 'package:kapequest/core/services/providers.dart';
import 'package:kapequest/features/onboarding/application/onboarding_controller.dart';
import 'package:kapequest/features/onboarding/presentation/onboarding_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widget_test_utils.dart';

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  Future<void> pumpOnboarding(WidgetTester tester) async {
    usePhoneScreen(tester);
    await tester.pumpWidget(testApp(
      const OnboardingScreen(),
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    ));
    await tester.pumpAndSettle();
  }

  bool seen() => prefs.getBool(OnboardingController.key) ?? false;

  testWidgets('Next walks through the pages, Get Started finishes', (tester) async {
    await pumpOnboarding(tester);
    expect(find.text('Find Your Vibe'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Spot the Best'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('Sip & Collect'), findsOneWidget);
    expect(find.text('Next'), findsNothing);
    expect(seen(), isFalse);

    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();
    expect(seen(), isTrue);
  });

  testWidgets('Skip finishes onboarding from the first page', (tester) async {
    await pumpOnboarding(tester);
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(seen(), isTrue);
  });

  testWidgets('tapping a step dot jumps to that page', (tester) async {
    await pumpOnboarding(tester);
    await tester.tap(find.bySemanticsLabel('Step 3: Sip & Collect'));
    await tester.pumpAndSettle();
    expect(find.text('Get Started'), findsOneWidget);
  });
}
