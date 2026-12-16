import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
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

/// Like [testApp], but with a router, for screens that close themselves with
/// `context.pop(result)`. A home page opens [screen] on start and shows what
/// it popped with: "Popped: `result`". Each of [otherPaths] (go_router
/// patterns such as '/cafe/:id') is a stand-in page that shows "Opened `uri`",
/// so a test can check where the screen navigated.
Widget testRouterApp(Widget screen, {List<dynamic> overrides = const [], List<String> otherPaths = const []}) {
  final router = GoRouter(routes: [
    GoRoute(path: '/', builder: (_, _) => const _PopRecorder()),
    GoRoute(path: '/screen', builder: (_, _) => screen),
    for (final p in otherPaths)
      GoRoute(path: p, builder: (_, state) => Scaffold(body: Center(child: Text('Opened ${state.uri}')))),
  ]);
  return ProviderScope(
    overrides: overrides.cast(),
    child: MaterialApp.router(theme: AppTheme.light(), routerConfig: router),
  );
}

class _PopRecorder extends StatefulWidget {
  const _PopRecorder();
  @override
  State<_PopRecorder> createState() => _PopRecorderState();
}

class _PopRecorderState extends State<_PopRecorder> {
  String? _result;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final r = await context.push<Object?>('/screen');
      if (mounted) setState(() => _result = 'Popped: $r');
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(body: Center(child: Text(_result ?? 'Home')));
}
