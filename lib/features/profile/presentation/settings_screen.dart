import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/routing/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/theme_mode_controller.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/validators.dart';
import '../../../shared/models/app_user.dart';
import '../../../shared/widgets/celebrate.dart';
import '../../../shared/widgets/dialog_text_controllers.dart';
import '../../../shared/widgets/kq_card.dart';
import '../../../shared/widgets/media.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/state_views.dart';
import '../../authentication/application/auth_providers.dart';
import '../../authentication/data/auth_repository.dart';
import '../../notifications/notification_service.dart';
import '../data/profile_repository.dart';

/// SDD SettingsScreen.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider).value;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: user == null
          ? const LoadingView()
          : ListView(
              padding: const EdgeInsets.only(bottom: Space.xxl),
              children: [
                const SizedBox(height: Space.sm),
                const SectionHeader('Profile'),
                const SizedBox(height: Space.xs),
                Padding(padding: Space.page, child: _ProfileCard(user: user)),
                const SizedBox(height: Space.xl),
                const SectionHeader('Appearance'),
                const SizedBox(height: Space.xs),
                const Padding(padding: Space.page, child: _AppearanceCard()),
                const SizedBox(height: Space.xl),
                const SectionHeader('Privacy'),
                const SizedBox(height: Space.xs),
                Padding(
                  padding: Space.page,
                  child: KqCard(
                    padding: EdgeInsets.zero,
                    child: Column(children: [
                      SwitchListTile(
                        value: user.defaultPhotoPublic,
                        activeThumbColor: AppColors.roast,
                        title: const Text('Share quest photos publicly by default'),
                        subtitle: const Text('You still choose per photo after each quest. Private photos never appear in café galleries.'),
                        onChanged: (v) => _save(context, () => ref.read(profileRepositoryProvider).setDefaultPhotoPublic(user.uid, v)),
                      ),
                      ListTile(
                        leading: const Icon(Icons.policy_outlined),
                        title: const Text('Privacy notice'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push(Routes.privacyNotice),
                      ),
                    ]),
                  ),
                ),
                const SizedBox(height: Space.xl),
                const SectionHeader('Notifications'),
                const SizedBox(height: Space.xs),
                Padding(padding: Space.page, child: _NotificationsCard(user: user)),
                const SizedBox(height: Space.xl),
                const SectionHeader('Account'),
                const SizedBox(height: Space.xs),
                Padding(padding: Space.page, child: _AccountCard(user: user)),
              ],
            ),
    );
  }

  static Future<void> _save(BuildContext context, Future<void> Function() run, {String? success}) async {
    try {
      await run();
      if (context.mounted && success != null) showSnack(context, success);
    } catch (e) {
      if (context.mounted) showSnack(context, friendlyError(e), error: true);
    }
  }
}

class _ProfileCard extends ConsumerStatefulWidget {
  const _ProfileCard({required this.user});
  final AppUser user;

  @override
  ConsumerState<_ProfileCard> createState() => _ProfileCardState();
}

class _ProfileCardState extends ConsumerState<_ProfileCard> {
  bool _uploading = false;

  Future<void> _editName() async {
    final formKey = GlobalKey<FormState>();
    final name = await showDialog<String>(
      context: context,
      builder: (c) => DialogTextControllers(
        initialTexts: [widget.user.displayName],
        builder: (c, ctrl) => AlertDialog(
          title: Text('Display name', style: AppTypography.title),
          content: Form(
            key: formKey,
            child: TextFormField(controller: ctrl[0], autofocus: true, maxLength: 30, validator: Validators.displayName),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
            TextButton(
              onPressed: () {
                if (formKey.currentState!.validate()) Navigator.pop(c, ctrl[0].text.trim());
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (name == null || name == widget.user.displayName || !mounted) return;
    await SettingsScreen._save(context, () => ref.read(profileRepositoryProvider).setDisplayName(widget.user.uid, name), success: 'Name updated.');
  }

  Future<void> _changePhoto() async {
    final source = await showModalBottomSheet<ImageSource?>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(leading: const Icon(Icons.photo_camera_outlined), title: const Text('Take a photo'), onTap: () => Navigator.pop(c, ImageSource.camera)),
          ListTile(leading: const Icon(Icons.photo_library_outlined), title: const Text('Choose from library'), onTap: () => Navigator.pop(c, ImageSource.gallery)),
          if (widget.user.avatarUrl != null)
            ListTile(
              leading: Icon(Icons.delete_outline_rounded, color: AppColors.error),
              title: Text('Remove photo', style: TextStyle(color: AppColors.error)),
              onTap: () => Navigator.pop(c, null),
            ),
        ]),
      ),
    );
    if (!mounted) return;
    if (source == null) {
      if (widget.user.avatarUrl != null) {
        await SettingsScreen._save(context, () => ref.read(profileRepositoryProvider).removeAvatar(widget.user.uid), success: 'Photo removed.');
      }
      return;
    }
    final file = await ImagePicker().pickImage(source: source, maxWidth: 1024, imageQuality: 90);
    if (file == null || !mounted) return;
    setState(() => _uploading = true);
    await SettingsScreen._save(
      context,
      () async => ref.read(profileRepositoryProvider).setAvatar(widget.user.uid, await file.readAsBytes()),
      success: 'Profile picture updated.',
    );
    if (mounted) setState(() => _uploading = false);
  }

  @override
  Widget build(BuildContext context) {
    return KqCard(
      padding: EdgeInsets.zero,
      child: Column(children: [
        ListTile(
          leading: _uploading
              ? const SizedBox(width: 40, height: 40, child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator(strokeWidth: 2)))
              : UserAvatar(name: widget.user.displayName, url: widget.user.avatarUrl, radius: 20),
          title: const Text('Change profile picture'),
          trailing: const Icon(Icons.chevron_right),
          onTap: _uploading ? null : _changePhoto,
        ),
        ListTile(
          leading: const Icon(Icons.badge_outlined),
          title: const Text('Display name'),
          subtitle: Text(widget.user.displayName),
          trailing: const Icon(Icons.edit_outlined),
          onTap: _editName,
        ),
      ]),
    );
  }
}

class _NotificationsCard extends ConsumerStatefulWidget {
  const _NotificationsCard({required this.user});
  final AppUser user;

  @override
  ConsumerState<_NotificationsCard> createState() => _NotificationsCardState();
}

class _NotificationsCardState extends ConsumerState<_NotificationsCard> {
  bool? _systemOn;

  @override
  void initState() {
    super.initState();
    ref.read(notificationServiceProvider).isEnabled().then((v) => mounted ? setState(() => _systemOn = v) : null);
  }

  @override
  Widget build(BuildContext context) {
    final svc = ref.watch(notificationServiceProvider);
    return KqCard(
      padding: EdgeInsets.zero,
      child: Column(children: [
        if (!svc.pushAvailable)
          const Padding(
            padding: EdgeInsets.all(Space.md),
            child: InlineNotice.info(
              message: 'Push notifications need a real Firebase project (not the emulator). Your in-app inbox still works.',
            ),
          )
        else if (_systemOn == false)
          ListTile(
            leading: Icon(Icons.notifications_off_outlined, color: AppColors.error),
            title: const Text('Push notifications are off'),
            subtitle: const Text('Turn them on to get the categories below on your phone.'),
            trailing: TextButton(
              onPressed: () async {
                final ok = await svc.requestPermission();
                if (!mounted) return;
                setState(() => _systemOn = ok);
                if (!ok && context.mounted) {
                  showSnack(context, 'Notifications are blocked. Enable them for KapeQuest in your phone’s Settings.', error: true);
                }
              },
              child: const Text('Turn on'),
            ),
          ),
        for (final p in NotifPref.values)
          SwitchListTile(
            value: widget.user.wants(p),
            activeThumbColor: AppColors.roast,
            title: Text(p.label),
            subtitle: Text(p.description),
            onChanged: (v) => SettingsScreen._save(context, () => ref.read(profileRepositoryProvider).setNotifPref(widget.user.uid, p, v)),
          ),
      ]),
    );
  }
}

class _AccountCard extends ConsumerWidget {
  const _AccountCard({required this.user});
  final AppUser user;

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final ok = await confirm(
      context,
      title: 'Delete your account?',
      message: 'This permanently erases your profile, check-ins, stamps, badges, favorites, quest photos and submissions. '
          'Past votes stay in weekly totals without your name. This can’t be undone.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !context.mounted) return;

    // The server requires a sign-in within the last five minutes.
    final auth = ref.read(authRepositoryProvider);
    String? password;
    if (auth.providerIds.contains('password')) {
      password = await _askPassword(context);
      if (password == null) return;
    }
    if (!context.mounted) return;
    showDialog<void>(context: context, barrierDismissible: false, builder: (_) => const Center(child: CircularProgressIndicator()));
    try {
      await auth.reauthenticate(password: password);
      await ref.read(notificationServiceProvider).detach();
      await ref.read(profileRepositoryProvider).deleteAccount();
      await auth.signOut();
    } catch (e) {
      if (context.mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        final msg = e is AuthFailure ? e.message : friendlyError(e);
        if (msg.isNotEmpty) showSnack(context, msg, error: true);
      }
    }
  }

  Future<String?> _askPassword(BuildContext context) async {
    final pw = await showDialog<String>(
      context: context,
      builder: (d) => DialogTextControllers(
        initialTexts: const [''],
        builder: (d, ctrl) => AlertDialog(
          title: Text('Confirm your password', style: AppTypography.title),
          content: TextField(controller: ctrl[0], obscureText: true, autofocus: true, decoration: const InputDecoration(labelText: 'Password')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
            TextButton(onPressed: () => Navigator.pop(d, ctrl[0].text), child: const Text('Continue')),
          ],
        ),
      ),
    );
    return pw == null || pw.isEmpty ? null : pw;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authRepositoryProvider);
    final hasPassword = auth.providerIds.contains('password');
    return KqCard(
      padding: EdgeInsets.zero,
      child: Column(children: [
        ListTile(
          leading: const Icon(Icons.alternate_email_rounded),
          title: const Text('Email'),
          subtitle: Text(user.email ?? 'Not shared by your sign-in provider'),
        ),
        ListTile(
          leading: const Icon(Icons.login_rounded),
          title: const Text('Signed in with'),
          subtitle: Text(auth.providerIds.map((p) => switch (p) {
                'password' => 'Email and password',
                'google.com' => 'Google',
                'apple.com' => 'Apple',
                _ => p,
              }).join(', ')),
        ),
        if (hasPassword && user.email != null)
          ListTile(
            leading: const Icon(Icons.lock_reset_rounded),
            title: const Text('Reset password'),
            subtitle: const Text('We’ll email you a reset link'),
            onTap: () => SettingsScreen._save(context, () => auth.sendPasswordReset(user.email!), success: 'Reset link sent to ${user.email}.'),
          ),
        ListTile(
          leading: const Icon(Icons.logout_rounded),
          title: const Text('Log out'),
          onTap: () async {
            if (!await confirm(context, title: 'Log out?', message: 'You can sign back in anytime.', confirmLabel: 'Log out')) return;
            await ref.read(notificationServiceProvider).detach();
            await auth.signOut();
          },
        ),
        ListTile(
          leading: Icon(Icons.delete_forever_outlined, color: AppColors.error),
          title: Text('Delete account', style: TextStyle(color: AppColors.error)),
          subtitle: const Text('Erase your account and personal data'),
          onTap: () => _delete(context, ref),
        ),
      ]),
    );
  }
}

/// Light, dark, or follow the phone. Applies straight away and is saved on
/// this device.
class _AppearanceCard extends ConsumerWidget {
  const _AppearanceCard();

  static const _options = [
    (ThemeMode.system, Icons.brightness_auto_outlined, 'System', 'Match your phone’s setting'),
    (ThemeMode.light, Icons.light_mode_outlined, 'Light', null),
    (ThemeMode.dark, Icons.dark_mode_outlined, 'Dark', null),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(themeModeProvider);
    return KqCard(
      padding: EdgeInsets.zero,
      child: Column(children: [
        for (final (value, icon, label, subtitle) in _options)
          ListTile(
            leading: Icon(icon, color: value == mode ? AppColors.roast : null),
            title: Text(label),
            subtitle: subtitle == null ? null : Text(subtitle),
            selected: value == mode,
            selectedColor: AppColors.ink,
            trailing: value == mode ? Icon(Icons.check_rounded, color: AppColors.roast) : null,
            onTap: () => ref.read(themeModeProvider.notifier).set(value),
          ),
      ]),
    );
  }
}
