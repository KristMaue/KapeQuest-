import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kapequest/core/theme/app_theme.dart';

/// Wraps [child] in the app theme and a ProviderScope with [overrides].
Widget testApp(Widget child, {List<dynamic> overrides = const []}) => ProviderScope(
      overrides: overrides.cast(),
      child: MaterialApp(theme: AppTheme.light(), home: child),
    );

/// Uses a phone-sized screen so the screens lay out as on a device.
void usePhoneScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1179, 2556);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}
