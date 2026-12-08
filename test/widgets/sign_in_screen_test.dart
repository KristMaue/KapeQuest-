import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kapequest/features/authentication/application/auth_providers.dart';
import 'package:kapequest/features/authentication/data/auth_repository.dart';
import 'package:kapequest/features/authentication/presentation/sign_in_screen.dart';
import 'package:mocktail/mocktail.dart';

import '../widget_test_utils.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  late _MockAuthRepository repo;

  setUp(() => repo = _MockAuthRepository());

  Future<void> pumpSignIn(WidgetTester tester) async {
    usePhoneScreen(tester);
    await tester.pumpWidget(testApp(
      const SignInScreen(),
      overrides: [authRepositoryProvider.overrideWithValue(repo)],
    ));
    await tester.pumpAndSettle();
  }

  Finder field(int i) => find.byType(TextFormField).at(i);
  Finder signInButton() => find.text('Sign In').last; // The first is the page title.

  testWidgets('empty form shows validation errors and does not sign in', (tester) async {
    await pumpSignIn(tester);
    await tester.tap(signInButton());
    await tester.pumpAndSettle();

    expect(find.text('Enter your email address.'), findsOneWidget);
    expect(find.text('Password is required.'), findsOneWidget);
    verifyNever(() => repo.signInWithEmail(any(), any()));
  });

  testWidgets('rejects a malformed email', (tester) async {
    await pumpSignIn(tester);
    await tester.enterText(field(0), 'not-an-email');
    await tester.enterText(field(1), 'secret123');
    await tester.tap(signInButton());
    await tester.pumpAndSettle();

    expect(find.text('That email address doesn’t look right.'), findsOneWidget);
    verifyNever(() => repo.signInWithEmail(any(), any()));
  });

  testWidgets('valid form signs in with the entered credentials', (tester) async {
    when(() => repo.signInWithEmail(any(), any())).thenAnswer((_) async {});
    await pumpSignIn(tester);
    await tester.enterText(field(0), 'bea@example.com');
    await tester.enterText(field(1), 'secret123');
    await tester.tap(signInButton());
    await tester.pumpAndSettle();

    verify(() => repo.signInWithEmail('bea@example.com', 'secret123')).called(1);
    expect(find.byType(Text).evaluate().where((e) => (e.widget as Text).data?.contains('incorrect') ?? false), isEmpty);
  });

  testWidgets('shows the error message when sign-in fails', (tester) async {
    when(() => repo.signInWithEmail(any(), any()))
        .thenThrow(const AuthFailure('Email or password is incorrect.'));
    await pumpSignIn(tester);
    await tester.enterText(field(0), 'bea@example.com');
    await tester.enterText(field(1), 'wrong-pass1');
    await tester.tap(signInButton());
    await tester.pumpAndSettle();

    expect(find.text('Email or password is incorrect.'), findsOneWidget);
  });

  testWidgets('password is hidden until the eye button is tapped', (tester) async {
    await pumpSignIn(tester);
    bool obscured() => tester.widget<EditableText>(find.descendant(of: field(1), matching: find.byType(EditableText))).obscureText;

    expect(obscured(), isTrue);
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(obscured(), isFalse);
    await tester.tap(find.byTooltip('Hide password'));
    await tester.pump();
    expect(obscured(), isTrue);
  });
}
