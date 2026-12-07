import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../shared/widgets/kq_button.dart';
import '../../../shared/widgets/state_views.dart';
import '../application/auth_providers.dart';
import 'widgets/auth_scaffold.dart';

/// Shown to email/password users until they confirm their address. Checks
/// automatically every few seconds, so the user only has to tap the link.
class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key});

  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  Timer? _poll;
  Timer? _cooldownTimer;
  int _cooldown = 0;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _poll = Timer.periodic(const Duration(seconds: 4), (_) => _check(silent: true));
  }

  @override
  void dispose() {
    _poll?.cancel();
    _cooldownTimer?.cancel();
    super.dispose();
  }

  Future<void> _check({bool silent = false}) async {
    final verified = await ref.read(authRepositoryProvider).refreshVerified();
    // When verified, userChanges() emits and the router moves on by itself.
    if (!verified && !silent && mounted) {
      setState(() => _notice = 'Not verified yet. Open the link in the email, then try again.');
    }
  }

  Future<void> _resend() async {
    final ok = await ref.read(authControllerProvider.notifier).run((r) => r.resendVerification());
    if (!ok || !mounted) return;
    setState(() {
      _notice = 'Sent a new verification email.';
      _cooldown = 60;
    });
    _cooldownTimer?.cancel();
    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _cooldown--);
      if (_cooldown <= 0) t.cancel();
    });
  }

  @override
  Widget build(BuildContext context) {
    final email = ref.watch(authStateProvider).value?.email ?? 'your email';
    final busy = ref.watch(authControllerProvider).isLoading;
    return AuthScaffold(
      title: 'Check your inbox',
      subtitle: 'We sent a verification link to $email. Tap it to activate your account.',
      children: [
        const AuthErrorNotice(),
        Container(
          height: 120,
          decoration: const BoxDecoration(color: AppColors.foam, borderRadius: Radii.card),
          child: const Center(child: Icon(Icons.mark_email_unread_outlined, size: 48, color: AppColors.roast)),
        ),
        const SizedBox(height: Space.lg),
        if (_notice != null) ...[
          InlineNotice(message: _notice!, isError: _notice!.startsWith('Not')),
          const SizedBox(height: Space.md),
        ],
        KqButton(label: 'I’ve verified my email', onPressed: () => _check()),
        const SizedBox(height: Space.sm),
        KqButton(
          label: _cooldown > 0 ? 'Resend in ${_cooldown}s' : 'Resend email',
          variant: KqButtonVariant.outline,
          loading: busy,
          onPressed: _cooldown > 0 ? null : _resend,
        ),
        const SizedBox(height: Space.sm),
        KqButton(
          label: 'Use a different account',
          variant: KqButtonVariant.ghost,
          onPressed: () => ref.read(authRepositoryProvider).signOut(),
        ),
      ],
    );
  }
}
