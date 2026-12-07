import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/services/firebase_bootstrap.dart';
import 'core/services/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  final results = await Future.wait([FirebaseBootstrap.init(), SharedPreferences.getInstance()]);

  runApp(
    ProviderScope(
      overrides: [
        bootstrapResultProvider.overrideWithValue(results[0] as BootstrapResult),
        sharedPreferencesProvider.overrideWithValue(results[1] as SharedPreferences),
      ],
      child: const KapeQuestApp(),
    ),
  );
}
