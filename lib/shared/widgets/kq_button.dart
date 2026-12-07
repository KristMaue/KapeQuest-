import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/haptics.dart';

enum KqButtonVariant {
  /// Filled roast brown: the main action on a screen.
  primary,

  /// Filled terracotta: gamified actions (Check In, Start Quest, Cast Vote).
  accent,

  /// Outlined: secondary actions.
  outline,

  /// Text only.
  ghost,

  /// Cream on dark surfaces, e.g. the Cafe of the Week card.
  inverse,
}

/// The app's one button. It covers every state the requirements list:
/// default, pressed (scale + darker fill), loading, disabled, and
/// "done" (e.g. "Voted" / "Checked in") via [done].
class KqButton extends StatefulWidget {
  const KqButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = KqButtonVariant.primary,
    this.icon,
    this.loading = false,
    this.done = false,
    this.doneLabel,
    this.expand = true,
    this.compact = false,
    this.trailing,
  });

  /// Optional widget after the label, e.g. the Figma arrow on "Next".
  final Widget? trailing;

  final String label;
  final VoidCallback? onPressed;
  final KqButtonVariant variant;
  final IconData? icon;
  final bool loading;

  /// Shows a settled, non-interactive success state with a check icon.
  final bool done;
  final String? doneLabel;
  final bool expand;
  final bool compact;

  @override
  State<KqButton> createState() => _KqButtonState();
}

class _KqButtonState extends State<KqButton> {
  bool _pressed = false;

  bool get _enabled => widget.onPressed != null && !widget.loading && !widget.done;

  ({Color bg, Color fg, Color? border}) _colors() {
    if (widget.done) {
      return (bg: AppColors.sage.withValues(alpha: 0.18), fg: AppColors.success, border: AppColors.sage);
    }
    if (widget.onPressed == null && !widget.loading) {
      return (bg: AppColors.latte.withValues(alpha: 0.6), fg: AppColors.inkFaint, border: null);
    }
    return switch (widget.variant) {
      KqButtonVariant.primary => (bg: _pressed ? AppColors.roastDark : AppColors.roast, fg: Colors.white, border: null),
      KqButtonVariant.accent => (bg: _pressed ? const Color(0xFFC9644A) : AppColors.terracotta, fg: Colors.white, border: null),
      KqButtonVariant.outline => (bg: _pressed ? AppColors.foam : Colors.transparent, fg: AppColors.roast, border: AppColors.roast),
      KqButtonVariant.ghost => (bg: _pressed ? AppColors.foam : Colors.transparent, fg: AppColors.roast, border: null),
      KqButtonVariant.inverse => (bg: _pressed ? AppColors.latte : AppColors.cream, fg: AppColors.roast, border: null),
    };
  }

  @override
  Widget build(BuildContext context) {
    final c = _colors();
    final textStyle = Theme.of(context).textTheme.labelLarge!.copyWith(color: c.fg, fontSize: 14, height: 20 / 14, letterSpacing: 0);
    final height = widget.compact ? Space.touch : 50.0;

    final Widget content = widget.loading
        ? SizedBox(
            width: 20,
            height: 20,
            child: CircularProgressIndicator(strokeWidth: 2.2, color: c.fg),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.done || widget.icon != null) ...[
                Icon(widget.done ? Icons.check_rounded : widget.icon, size: 18, color: c.fg),
                const SizedBox(width: Space.xs),
              ],
              Flexible(
                child: Text(
                  widget.done ? (widget.doneLabel ?? widget.label) : widget.label,
                  style: textStyle,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (widget.trailing != null && !widget.done) ...[
                const SizedBox(width: Space.xs),
                widget.trailing!,
              ],
            ],
          );

    return Semantics(
      button: true,
      enabled: _enabled,
      label: widget.done ? (widget.doneLabel ?? widget.label) : widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        onTapDown: _enabled ? (_) => setState(() => _pressed = true) : null,
        onTapCancel: _enabled ? () => setState(() => _pressed = false) : null,
        onTapUp: _enabled ? (_) => setState(() => _pressed = false) : null,
        onTap: _enabled
            ? () {
                Haptics.tap();
                widget.onPressed!();
              }
            : null,
        child: AnimatedScale(
          scale: _pressed ? 0.97 : 1,
          duration: Motion.fast,
          child: AnimatedContainer(
            duration: Motion.fast,
            height: height,
            width: widget.expand ? double.infinity : null,
            padding: EdgeInsets.symmetric(horizontal: widget.compact ? Space.md : Space.xl),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.bg,
              borderRadius: const BorderRadius.all(Radii.pill),
              border: c.border == null ? null : Border.all(color: c.border!, width: 1.2),
            ),
            child: AnimatedSwitcher(duration: Motion.fast, child: KeyedSubtree(key: ValueKey('${widget.loading}${widget.done}'), child: content)),
          ),
        ),
      ),
    );
  }
}
