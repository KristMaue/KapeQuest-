import 'dart:math';

import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/haptics.dart';
import 'kq_button.dart';

/// One reward line in the celebration dialog, e.g. "+20 XP".
class RewardLine {
  // ignore: prefer_initializing_formals
  const RewardLine(this.icon, this.text, {Color? color}) : _color = color;
  final IconData icon;
  final String text;
  final Color? _color;
  Color get color => _color ?? AppColors.roast;
}

/// Confetti, a haptic, and a short summary. Used for check-in stamps, quest
/// rewards, level-ups and votes (requirements: confetti for voting and rewards).
Future<void> celebrate(
  BuildContext context, {
  required String title,
  String? message,
  List<RewardLine> rewards = const [],
  Widget? hero,
  String buttonLabel = 'Nice!',
}) {
  Haptics.reward();
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: AppColors.scrim,
    transitionDuration: Motion.slow,
    transitionBuilder: (context, a, _, child) => ScaleTransition(
      scale: CurvedAnimation(parent: a, curve: Curves.easeOutBack),
      child: FadeTransition(opacity: a, child: child),
    ),
    pageBuilder: (context, _, _) => _CelebrationDialog(
      title: title,
      message: message,
      rewards: rewards,
      hero: hero,
      buttonLabel: buttonLabel,
    ),
  );
}

class _CelebrationDialog extends StatefulWidget {
  const _CelebrationDialog({required this.title, this.message, required this.rewards, this.hero, required this.buttonLabel});
  final String title;
  final String? message;
  final List<RewardLine> rewards;
  final Widget? hero;
  final String buttonLabel;

  @override
  State<_CelebrationDialog> createState() => _CelebrationDialogState();
}

class _CelebrationDialogState extends State<_CelebrationDialog> {
  late final _confetti = ConfettiController(duration: const Duration(milliseconds: 900));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!MediaQuery.of(context).disableAnimations) _confetti.play();
    });
  }

  @override
  void dispose() {
    _confetti.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Center(
          child: Material(
            color: AppColors.cream,
            borderRadius: const BorderRadius.all(Radii.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(Space.xl, Space.xl, Space.xl, Space.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.hero != null) ...[widget.hero!, const SizedBox(height: Space.md)],
                    Text(widget.title, style: AppTypography.headline, textAlign: TextAlign.center),
                    if (widget.message != null) ...[
                      const SizedBox(height: Space.xs),
                      Text(
                        widget.message!,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.inkMuted),
                      ),
                    ],
                    if (widget.rewards.isNotEmpty) ...[
                      const SizedBox(height: Space.md),
                      for (final r in widget.rewards)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(r.icon, color: r.color, size: 18),
                              const SizedBox(width: Space.xs),
                              Flexible(
                                child: Text(r.text, style: Theme.of(context).textTheme.titleSmall?.copyWith(color: r.color)),
                              ),
                            ],
                          ),
                        ),
                    ],
                    const SizedBox(height: Space.lg),
                    KqButton(label: widget.buttonLabel, onPressed: () => Navigator.of(context).pop()),
                  ],
                ),
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.topCenter,
          child: ConfettiWidget(
            confettiController: _confetti,
            blastDirectionality: BlastDirectionality.explosive,
            blastDirection: pi / 2,
            numberOfParticles: 24,
            emissionFrequency: 0.08,
            gravity: 0.25,
            colors: [AppColors.terracotta, AppColors.sage, AppColors.gold, AppColors.roast, AppColors.creamFixed],
          ),
        ),
      ],
    );
  }
}

/// Plain success / error snackbars, consistent everywhere.
void showSnack(BuildContext context, String message, {bool error = false}) {
  if (error) Haptics.error();
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Row(
        children: [
          Icon(error ? Icons.error_outline : Icons.check_circle_outline, color: error ? const Color(0xFFF5B3A3) : AppColors.sage, size: 20),
          const SizedBox(width: Space.sm),
          Expanded(child: Text(message)),
        ],
      ),
    ));
}

/// Confirmation dialog for destructive or important actions.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  bool destructive = false,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title, style: AppTypography.title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        TextButton(
          onPressed: () => Navigator.pop(c, true),
          style: destructive ? TextButton.styleFrom(foregroundColor: AppColors.error) : null,
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok ?? false;
}
