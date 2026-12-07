import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/validators.dart';
import '../../../shared/widgets/kq_button.dart';
import '../../../shared/widgets/state_views.dart';
import '../application/auth_providers.dart';
import 'widgets/auth_scaffold.dart';

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  String? _sentTo;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(authControllerProvider.notifier).clearError());
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final ok = await ref.read(authControllerProvider.notifier).run((r) => r.sendPasswordReset(_email.text));
    if (ok && mounted) setState(() => _sentTo = _email.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(authControllerProvider).isLoading;
    return AuthScaffold(
      showBack: true,
      title: 'Reset password',
      subtitle: 'Enter your account email and we’ll send you a link to set a new password.',
      children: [
        const AuthErrorNotice(),
        if (_sentTo != null) ...[
          InlineNotice(
            isError: false,
            message: 'If an account exists for $_sentTo, a reset link is on its way. Check your inbox and spam folder.',
          ),
          const SizedBox(height: Space.md),
        ],
        Form(
          key: _form,
          child: TextFormField(
            controller: _email,
            decoration: const InputDecoration(labelText: 'Email'),
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            validator: Validators.email,
            onFieldSubmitted: (_) => _submit(),
          ),
        ),
        const SizedBox(height: Space.lg),
        KqButton(
          label: _sentTo == null ? 'Send reset link' : 'Send again',
          loading: busy,
          onPressed: _submit,
        ),
      ],
    );
  }
}
