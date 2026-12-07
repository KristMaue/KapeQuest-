import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/validators.dart';
import '../../../shared/widgets/kq_button.dart';
import '../../../shared/widgets/labeled_field.dart';
import '../application/auth_providers.dart';
import 'widgets/auth_scaffold.dart';
import 'widgets/password_field.dart';

class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(authControllerProvider.notifier).clearError());
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!_form.currentState!.validate()) return;
    // The router redirects automatically once signed in.
    await ref.read(authControllerProvider.notifier).run((r) => r.signInWithEmail(_email.text, _password.text));
  }

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(authControllerProvider).isLoading;
    return AuthScaffold(
      title: 'Sign In',
      subtitle: "Hi! Welcome back, you've been missed",
      children: [
        const AuthErrorNotice(),
        Form(
          key: _form,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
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
                  validator: (v) => Validators.required(v, field: 'Password'),
                  autofillHints: const [AutofillHints.password],
                  onSubmitted: (_) => _submit(),
                ),
              ],
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: InkWell(
            onTap: () => context.push(Routes.forgotPassword),
            borderRadius: BorderRadius.circular(4),
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('Forgot Password?', style: authLinkText),
            ),
          ),
        ),
        const SizedBox(height: Space.xs),
        KqButton(label: 'Sign In', loading: busy, onPressed: _submit),
        const SizedBox(height: Space.xl),
        const SocialSignInButtons(),
        const SizedBox(height: Space.md),
        AuthSwitchLink(
          prompt: "Don't have an account?",
          action: 'Sign Up',
          onTap: () => context.go(Routes.signUp),
        ),
      ],
    );
  }
}
