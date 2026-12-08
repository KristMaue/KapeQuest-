import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/errors.dart';
import '../../../shared/widgets/celebrate.dart';
import '../../../shared/widgets/dialog_text_controllers.dart';
import '../../../shared/widgets/kq_card.dart';
import '../../../shared/widgets/state_views.dart';
import '../../authentication/application/auth_providers.dart';
import '../application/admin_service.dart';

/// Wraps every admin screen: re-checks the admin claim (the router, rules and
/// Cloud Functions check it too).
class AdminGate extends ConsumerWidget {
  const AdminGate({super.key, required this.title, required this.child, this.actions = const [], this.fab});
  final String title;
  final Widget child;
  final List<Widget> actions;
  final Widget? fab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(isAdminProvider);
    return Scaffold(
      appBar: AppBar(title: Text(title), actions: actions),
      floatingActionButton: isAdmin.value == true ? fab : null,
      body: isAdmin.when(
        loading: () => const LoadingView(),
        error: (_, _) => const ErrorView(message: 'Couldn’t verify admin access.'),
        data: (ok) => ok
            ? child
            : const EmptyView(icon: Icons.lock_outline, title: 'Admins only', message: 'You don’t have access to this area.'),
      ),
    );
  }
}

class AdminHomeScreen extends ConsumerWidget {
  const AdminHomeScreen({super.key});

  Future<void> _grant(BuildContext context, WidgetRef ref) async {
    var makeAdmin = true;
    final email = await showDialog<String>(
      context: context,
      builder: (d) => DialogTextControllers(
        initialTexts: const [''],
        builder: (d, ctrl) => StatefulBuilder(
          builder: (d, setState) => AlertDialog(
            title: const Text('Manage administrators', style: AppTypography.title),
            content: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: ctrl[0], keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'User email')),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: makeAdmin,
                onChanged: (v) => setState(() => makeAdmin = v),
                title: Text(makeAdmin ? 'Grant admin' : 'Remove admin'),
              ),
            ]),
            actions: [
              TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancel')),
              TextButton(onPressed: () => Navigator.pop(d, ctrl[0].text.trim()), child: const Text('Apply')),
            ],
          ),
        ),
      ),
    );
    if (email == null || email.isEmpty || !context.mounted) return;
    try {
      await ref.read(adminServiceProvider).setAdmin(email, admin: makeAdmin);
      if (context.mounted) showSnack(context, '$email updated. They must sign out and back in.');
    } catch (e) {
      if (context.mounted) showSnack(context, friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final counts = ref.watch(adminCountsProvider).value ?? const {};
    Widget tile(IconData icon, String title, String subtitle, String route, {int? badge}) => Padding(
          padding: const EdgeInsets.only(bottom: Space.sm),
          child: KqCard(
            onTap: () => context.push(route),
            child: Row(children: [
              Icon(icon, color: AppColors.roast, size: 28),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: Theme.of(context).textTheme.titleMedium),
                  Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
                ]),
              ),
              if (badge != null && badge > 0) Badge(label: Text('$badge'), backgroundColor: AppColors.terracotta),
              const Icon(Icons.chevron_right_rounded),
            ]),
          ),
        );
    return AdminGate(
      title: 'Admin',
      actions: [IconButton(tooltip: 'Manage admins', icon: const Icon(Icons.manage_accounts_outlined), onPressed: () => _grant(context, ref))],
      child: RefreshIndicator(
        onRefresh: () async => ref.invalidate(adminCountsProvider),
        child: ListView(
          padding: const EdgeInsets.all(Space.lg),
          children: [
            Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
              _Metric('${counts['activeCafes'] ?? '–'}', 'Active cafés'),
              _Metric('${counts['unverified'] ?? '–'}', 'Unverified'),
              _Metric('${counts['activeQuests'] ?? '–'}', 'Active quests'),
              _Metric('${counts['flagged'] ?? '–'}', 'Need review'),
              _Metric('${counts['users'] ?? '–'}', 'Users'),
            ]),
            const SizedBox(height: Space.lg),
            tile(Icons.storefront_outlined, 'Café management', 'Add, edit, verify, activate; photos, hours, amenities, location', Routes.adminCafes),
            tile(Icons.flag_outlined, 'Quest management', 'Quest pool, combos, XP, time rules, badges', Routes.adminQuests),
            tile(Icons.military_tech_outlined, 'Badges', 'Badge catalogue and rarity', Routes.adminBadges),
            tile(Icons.shield_outlined, 'Reports & moderation', 'Reported photos, hide or restore, activity log', Routes.adminModeration, badge: counts['flagged']),
            tile(Icons.insert_chart_outlined, 'Data & reports', 'CSV import/export, weekly voting results, scheduled jobs', Routes.adminReports),
          ],
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.value, this.label);
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
        width: 104,
        padding: const EdgeInsets.all(Space.sm),
        decoration: const BoxDecoration(color: AppColors.foam, borderRadius: Radii.card),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: AppTypography.headline.copyWith(fontSize: 22)),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ]),
      );
}
