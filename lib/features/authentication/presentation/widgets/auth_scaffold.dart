import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../../shared/widgets/wordmark.dart';
import '../../application/auth_providers.dart';
import '../../data/auth_repository.dart';

/// Common layout for the auth screens (Figma "Authentication"): centred
/// logo + wordmark, bold title, small subtitle, then the form.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({
    super.key,
    required this.title,
    required this.subtitle,
    required this.children,
    this.showBack = false,
  });

  final String title;
  final String subtitle;
  final List<Widget> children;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: showBack ? AppBar(backgroundColor: Colors.transparent, shape: const Border()) : null,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: Space.xl),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight - Space.xl * 2),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: BrandMark()),
                      const SizedBox(height: 12),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 24,
                          height: 30 / 24,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.2,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: Space.xs),
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 260),
                          child: Text(subtitle, textAlign: TextAlign.center, style: authSmallText),
                        ),
                      ),
                      const SizedBox(height: Space.xl),
                      ...children,
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 12px muted body text used for subtitles, dividers and switch links.
const authSmallText = TextStyle(fontSize: 12, height: 18 / 12, letterSpacing: 0.1, color: AppColors.inkMuted);

/// Underlined 12px espresso link text ("Forgot Password?", "Sign Up").
const authLinkText = TextStyle(
  fontSize: 12,
  height: 18 / 12,
  letterSpacing: 0.1,
  color: AppColors.roast,
  decoration: TextDecoration.underline,
  decorationColor: AppColors.roast,
);

/// "Don't have an account? Sign Up" row at the bottom of the auth screens.
class AuthSwitchLink extends StatelessWidget {
  const AuthSwitchLink({super.key, required this.prompt, required this.action, required this.onTap});
  final String prompt;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(prompt, style: authSmallText),
        const SizedBox(width: 4),
        Semantics(
          button: true,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(4),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
              child: Text(action, style: authLinkText),
            ),
          ),
        ),
      ],
    );
  }
}

/// Shows the controller's current error, if any.
class AuthErrorNotice extends ConsumerWidget {
  const AuthErrorNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final error = ref.watch(authControllerProvider).error;
    if (error == null) return const SizedBox.shrink();
    final message = error is AuthFailure ? error.message : 'Something went wrong. Please try again.';
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.md),
      child: InlineNotice(message: message),
    );
  }
}

/// "Or sign in with" divider followed by round Apple and Google buttons.
class SocialSignInButtons extends ConsumerWidget {
  const SocialSignInButtons({super.key, this.signUp = false});

  /// Uses "sign up" wording on the Create Account screen.
  final bool signUp;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final busy = ref.watch(authControllerProvider).isLoading;
    final controller = ref.read(authControllerProvider.notifier);
    final verb = signUp ? 'sign up' : 'sign in';
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.md),
          child: Row(
            children: [
              const Expanded(child: Divider(color: AppColors.latte)),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Space.sm),
                child: Text('Or $verb with', style: authSmallText),
              ),
              const Expanded(child: Divider(color: AppColors.latte)),
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _RoundSocialButton(
              label: '${signUp ? 'Sign up' : 'Sign in'} with Apple',
              asset: 'assets/figma/apple.svg',
              size: 24,
              onTap: busy ? null : () => controller.run((r) => r.signInWithApple()),
            ),
            const SizedBox(width: Space.lg),
            _RoundSocialButton(
              label: '${signUp ? 'Sign up' : 'Sign in'} with Google',
              asset: 'assets/figma/google.svg',
              size: 20,
              onTap: busy ? null : () => controller.run((r) => r.signInWithGoogle()),
            ),
          ],
        ),
      ],
    );
  }
}

class _RoundSocialButton extends StatelessWidget {
  const _RoundSocialButton({required this.label, required this.asset, required this.size, required this.onTap});
  final String label;
  final String asset;
  final double size;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: Material(
          color: Colors.white,
          shape: const CircleBorder(side: BorderSide(color: AppColors.latte)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              width: 48,
              height: 48,
              child: Center(child: SvgPicture.asset(asset, width: size, height: size)),
            ),
          ),
        ),
      ),
    );
  }
}
