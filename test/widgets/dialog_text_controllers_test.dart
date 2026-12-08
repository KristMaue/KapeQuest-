import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kapequest/shared/widgets/dialog_text_controllers.dart';

import '../widget_test_utils.dart';

void main() {
  /// Opens a one-field dialog like the app's, types [input] and taps [button].
  Future<String?> runDialog(WidgetTester tester, {required String button, String input = 'hello'}) async {
    String? result = 'not closed';
    await tester.pumpWidget(testApp(Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () async {
            result = await showDialog<String>(
              context: context,
              builder: (d) => DialogTextControllers(
                initialTexts: const ['start'],
                builder: (d, ctrl) => AlertDialog(
                  content: TextField(controller: ctrl[0]),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
                    TextButton(onPressed: () => Navigator.pop(d, ctrl[0].text), child: const Text('Save')),
                  ],
                ),
              ),
            );
          },
          child: const Text('Open'),
        ),
      ),
    )));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('start'), findsOneWidget, reason: 'controller starts with its initial text');
    await tester.enterText(find.byType(TextField), input);
    await tester.tap(find.text(button));
    // Let the closing animation run while the field is still on screen:
    // disposing the controller here used to crash the app.
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('returns the typed text and closes without errors', (tester) async {
    expect(await runDialog(tester, button: 'Save', input: 'Latte'), 'Latte');
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('cancel returns null without errors', (tester) async {
    expect(await runDialog(tester, button: 'Cancel'), isNull);
    expect(tester.takeException(), isNull);
  });
}
