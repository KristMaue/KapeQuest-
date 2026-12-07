import 'package:flutter/material.dart';

import '../../core/services/firebase_bootstrap.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import 'wordmark.dart';

/// Shown when the app has no backend to talk to. Tells the developer exactly
/// what to do; see docs/SETUP.md.
class BackendSetupScreen extends StatelessWidget {
  const BackendSetupScreen({super.key, required this.result});
  final BootstrapResult result;

  @override
  Widget build(BuildContext context) {
    final body = Theme.of(context).textTheme.bodyMedium;
    final failed = result.status == BackendStatus.failed;
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(Space.xl),
          children: [
            const Wordmark(),
            const SizedBox(height: Space.xxl),
            Text(failed ? 'Couldn’t start Firebase' : 'Backend not connected', style: AppTypography.headline),
            const SizedBox(height: Space.sm),
            Text(
              failed
                  ? 'Firebase failed to initialise: ${result.error}'
                  : 'No Firebase project is configured yet. Choose one of these:',
              style: body,
            ),
            const SizedBox(height: Space.lg),
            const _Step(
              n: '01',
              title: 'Local emulators',
              code: 'npm run emulators\nflutter run --dart-define=USE_EMULATORS=true',
            ),
            const _Step(
              n: '02',
              title: 'Real Firebase project',
              code: 'flutterfire configure --project=<project-id>\nflutter run',
            ),
            Text('Full steps: docs/SETUP.md', style: body?.copyWith(color: AppColors.inkMuted)),
          ],
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.n, required this.title, required this.code});
  final String n;
  final String title;
  final String code;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$n.  $title', style: AppTypography.index.copyWith(fontSize: 13)),
          const SizedBox(height: Space.xs),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(Space.sm),
            decoration: const BoxDecoration(color: AppColors.foam, borderRadius: BorderRadius.all(Radii.sm)),
            child: SelectableText(code, style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5)),
          ),
        ],
      ),
    );
  }
}
