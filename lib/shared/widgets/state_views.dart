import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import 'kq_button.dart';

/// Shared loading, empty and error states so every screen handles them the
/// same way.
class LoadingView extends StatelessWidget {
  const LoadingView({super.key, this.message});
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 2.5)),
          if (message != null) ...[
            const SizedBox(height: Space.md),
            Text(message!, style: Theme.of(context).textTheme.bodySmall),
          ],
        ],
      ),
    );
  }
}

class EmptyView extends StatelessWidget {
  const EmptyView({
    super.key,
    required this.title,
    this.message,
    this.icon = Icons.coffee_outlined,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Space.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(color: AppColors.foam, shape: BoxShape.circle),
              child: Icon(icon, color: AppColors.roast, size: 28),
            ),
            const SizedBox(height: Space.md),
            Text(title, style: AppTypography.title, textAlign: TextAlign.center),
            if (message != null) ...[
              const SizedBox(height: Space.xs),
              Text(message!, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.inkMuted), textAlign: TextAlign.center),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: Space.lg),
              KqButton(label: actionLabel!, onPressed: onAction, expand: false, variant: KqButtonVariant.outline),
            ],
          ],
        ),
      ),
    );
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, this.onRetry});
  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return EmptyView(
      icon: Icons.cloud_off_outlined,
      title: 'Something went wrong',
      message: message,
      actionLabel: onRetry == null ? null : 'Try again',
      onAction: onRetry,
    );
  }
}

/// Inline banner for errors or notices inside forms and sheets.
class InlineNotice extends StatelessWidget {
  const InlineNotice({super.key, required this.message, this.isError = true}) : isInfo = false;

  /// Neutral notice for things that are neither a failure nor a success,
  /// e.g. a feature that needs configuration before it works.
  const InlineNotice.info({super.key, required this.message})
      : isError = false,
        isInfo = true;

  final String message;
  final bool isError;
  final bool isInfo;

  @override
  Widget build(BuildContext context) {
    final color = isInfo ? AppColors.inkMuted : (isError ? AppColors.error : AppColors.success);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Space.sm),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: const BorderRadius.all(Radii.sm),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(isInfo ? Icons.info_outline : (isError ? Icons.error_outline : Icons.check_circle_outline), color: color, size: 18),
          const SizedBox(width: Space.xs),
          Expanded(child: Text(message, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color))),
        ],
      ),
    );
  }
}
