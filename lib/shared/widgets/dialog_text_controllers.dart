import 'package:flutter/widgets.dart';

/// Creates text controllers for a dialog and disposes them only once the
/// dialog's widgets are gone.
///
/// Disposing a controller right after `await showDialog(...)` is too early:
/// the dialog is still animating closed and its text fields still use the
/// controller, which crashes the app (Flutter asserts `_dependents.isEmpty`).
/// Wrap the dialog in this widget instead and read the controllers' text in
/// the action callbacks.
class DialogTextControllers extends StatefulWidget {
  const DialogTextControllers({super.key, required this.initialTexts, required this.builder});

  /// One controller is created per entry, starting with that text.
  final List<String> initialTexts;
  final Widget Function(BuildContext context, List<TextEditingController> controllers) builder;

  @override
  State<DialogTextControllers> createState() => _DialogTextControllersState();
}

class _DialogTextControllersState extends State<DialogTextControllers> {
  late final List<TextEditingController> _controllers = [
    for (final text in widget.initialTexts) TextEditingController(text: text),
  ];

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _controllers);
}
