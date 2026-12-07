import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/validators.dart';
import '../../../shared/widgets/kq_button.dart';
import '../../../shared/widgets/labeled_field.dart';
import '../application/auth_providers.dart';
import 'widgets/auth_scaffold.dart';
import 'widgets/password_field.dart';

class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key});

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  late final _termsTap = TapGestureRecognizer()..onTap = () => context.push(Routes.privacyNotice);
  bool _consent = false;
  bool _showConsentError = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(authControllerProvider.notifier).clearError());
  }

  @override
  void dispose() {
    for (final c in [_name, _email, _password]) {
      c.dispose();
    }
    _termsTap.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final valid = _form.currentState!.validate();
    setState(() => _showConsentError = !_consent);
    if (!valid || !_consent) return;
    await ref.read(authControllerProvider.notifier).run(
          (r) => r.signUpWithEmail(name: _name.text, email: _email.text, password: _password.text),
        );
    // On success the router sends the user to the verify-email screen.
  }

  void _toggleConsent() => setState(() {
        _consent = !_consent;
        if (_consent) _showConsentError = false;
      });

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(authControllerProvider).isLoading;
    return AuthScaffold(
      title: 'Create Account',
      subtitle: 'Fill your information below or register with your social account.',
      children: [
        const AuthErrorNotice(),
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LabeledTextField(
                  label: 'Name',
                  controller: _name,
                  hint: 'Your name',
                  textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.nickname],
                  validator: Validators.displayName,
                ),
                const SizedBox(height: 14),
                LabeledTextField(
                  label: 'Email',
                  controller: _email,
                  hint: 'you@example.com',
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  validator: Validators.email,
                ),
                const SizedBox(height: 14),
                PasswordField(
                  controller: _password,
                  autofillHints: const [AutofillHints.newPassword],
                  validator: Validators.password,
                  onSubmitted: (_) => _submit(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        // Data Privacy Act of 2012: explicit, informed consent before collecting
        // data. "Terms & Condition" opens the Privacy Notice.
        Semantics(
          checked: _consent,
          label: 'Agree with Terms and Condition',
          child: InkWell(
            onTap: _toggleConsent,
            borderRadius: BorderRadius.circular(6),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  AnimatedContainer(
                    duration: Motion.fast,
                    width: 18,
                    height: 18,
                    decoration: BoxDecoration(
                      color: _consent ? AppColors.roast : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _consent ? Colors.transparent : AppColors.latte),
                    ),
                    alignment: Alignment.center,
                    child: _consent ? SvgPicture.asset('assets/figma/check.svg', width: 16, height: 16) : null,
                  ),
                  const SizedBox(width: Space.xs),
                  Text.rich(
                    TextSpan(
                      style: authSmallText.copyWith(color: AppColors.ink),
                      children: [
                        const TextSpan(text: 'Agree with '),
                        TextSpan(text: 'Terms & Condition', style: authLinkText, recognizer: _termsTap),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_showConsentError)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 26),
            child: Text(
              'Please accept the Terms & Condition (Privacy Notice) to continue.',
              style: authSmallText.copyWith(color: AppColors.error),
            ),
          ),
        const SizedBox(height: 18),
        KqButton(label: 'Sign Up', loading: busy, onPressed: _submit),
        const SizedBox(height: Space.lg),
        const SocialSignInButtons(signUp: true),
        const SizedBox(height: Space.md),
        AuthSwitchLink(
          prompt: 'Already have an account?',
          action: 'Sign In',
          onTap: () => context.go(Routes.signIn),
        ),
      ],
    );
  }
}
