import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import 'wordmark.dart';

/// Shown for the moment it takes Firebase Auth to restore the session.
class SplashView extends StatelessWidget {
  const SplashView({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      backgroundColor: AppColors.espresso,
      body: Center(child: Wordmark(size: 40, color: AppColors.latte)),
    );
  }
}
