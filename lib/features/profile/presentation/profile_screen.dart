import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/errors.dart';
import '../../../shared/models/app_user.dart';
import '../../../shared/models/cafe.dart';
import '../../../shared/models/passport.dart';
import '../../../shared/widgets/cafe_widgets.dart';
import '../../../shared/widgets/kq_card.dart';
import '../../../shared/widgets/media.dart';
import '../../../shared/widgets/page_header.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/state_views.dart';
import '../../../shared/widgets/xp_progress.dart';
import '../../authentication/application/auth_providers.dart';
import '../../checkin/check_in_service.dart';
import '../../discovery/application/cafe_service.dart';
import '../../favorites/favorite_service.dart';
import '../../passport/application/passport_services.dart';

/// Tab 5: profile, statistics, favorites and achievements (SDD ProfileScreen).
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userAsync = ref.watch(currentUserProvider);
    final isAdmin = ref.watch(isAdminProvider).value ?? false;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: userAsync.when(
          loading: () => const LoadingView(),
          error: (e, _) => ErrorView(message: friendlyError(e), onRetry: () => ref.invalidate(currentUserProvider)),
          data: (user) {
            if (user == null) return const LoadingView(message: 'Setting up your passport…');
            return RefreshIndicator(
              color: AppColors.roast,
              onRefresh: () async => ref.invalidate(checkinCountProvider),
              child: ListView(
                padding: const EdgeInsets.only(bottom: Space.xxl),
                children: [
                  PageHeader(
                    title: 'Profile',
                    actions: [
                      IconButton(tooltip: 'Settings', icon: const Icon(Icons.settings_outlined), onPressed: () => context.push(Routes.settings)),
                    ],
                  ),
                  Padding(padding: Space.page, child: _IdentityCard(user: user)),
                  const SizedBox(height: Space.lg),
                  Padding(padding: Space.page, child: _Stats(user: user)),
                  const SizedBox(height: Space.xl),
                  const _Favorites(),
                  const SizedBox(height: Space.xl),
                  const _Achievements(),
                  const SizedBox(height: Space.xl),
                  Padding(
                    padding: Space.page,
                    child: KqCard(
                      padding: EdgeInsets.zero,
                      child: Column(children: [
                        if (isAdmin)
                          ListTile(
                            leading: const Icon(Icons.admin_panel_settings_outlined, color: AppColors.roast),
                            title: const Text('Admin dashboard'),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => context.push(Routes.admin),
                          ),
                        ListTile(
                          leading: const Icon(Icons.settings_outlined),
                          title: const Text('Settings'),
                          subtitle: const Text('Profile, privacy, notifications, account'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => context.push(Routes.settings),
                        ),
                      ]),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _IdentityCard extends StatelessWidget {
  const _IdentityCard({required this.user});
  final AppUser user;

  @override
  Widget build(BuildContext context) {
    return KqCard(
      padding: const EdgeInsets.all(Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            UserAvatar(name: user.displayName, url: user.avatarUrl, radius: 32),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(user.displayName, style: AppTypography.title),
                if (user.email != null) Text(user.email!, style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 4),
                Pill(label: 'Level ${user.level.level} · ${user.level.title}', color: AppColors.terracotta, dense: true),
              ]),
            ),
          ]),
          const SizedBox(height: Space.lg),
          XpProgress(xp: user.xp),
        ],
      ),
    );
  }
}

class _Stats extends ConsumerWidget {
  const _Stats({required this.user});
  final AppUser user;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stamps = ref.watch(myStampsProvider).value ?? const <String, Stamp>{};
    final gold = stamps.values.where((s) => s.isGold()).length;
    final badges = ref.watch(myBadgesProvider).value?.length ?? user.badgeCount;
    final checkins = ref.watch(checkinCountProvider).value;
    Widget stat(String value, String label) => Expanded(
          child: Column(children: [
            Text(value, style: AppTypography.headline.copyWith(fontSize: 24)),
            Text(label, textAlign: TextAlign.center, style: AppTypography.overline.copyWith(color: AppColors.inkMuted, fontSize: 9.5)),
          ]),
        );
    return KqCard(
      // Top-aligned so the numbers line up even though some labels wrap to two lines.
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        stat('${stamps.length}', 'CAFÉS\nVISITED'),
        stat('$gold', 'GOLD\nSTAMPS'),
        stat('$badges', 'BADGES'),
        stat(checkins == null ? '–' : '$checkins', 'CHECK-INS'),
        stat('${user.xp}', 'TOTAL XP'),
      ]),
    );
  }
}

class _Favorites extends ConsumerWidget {
  const _Favorites();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favIds = ref.watch(favoritesProvider).value ?? const <String>{};
    final cafes = (ref.watch(activeCafesProvider).value ?? const <Cafe>[]).where((c) => favIds.contains(c.id)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader('Favorite cafés · ${cafes.length}'),
        const SizedBox(height: Space.xs),
        if (cafes.isEmpty)
          const Padding(
            padding: Space.page,
            child: Text('Tap the heart on any café to save it here.', style: TextStyle(color: AppColors.inkMuted)),
          )
        else
          SizedBox(
            height: 150,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: Space.page,
              itemCount: cafes.length,
              separatorBuilder: (_, _) => const SizedBox(width: Space.sm),
              itemBuilder: (context, i) {
                final c = cafes[i];
                return SizedBox(
                  width: 140,
                  child: InkWell(
                    borderRadius: Radii.card,
                    onTap: () => context.push(Routes.cafe(c.id)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      CafeCover(url: c.coverUrl, height: 100, width: 140, radius: Radii.card, iconSize: 28),
                      const SizedBox(height: 6),
                      Text(c.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _Achievements extends ConsumerWidget {
  const _Achievements();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final earned = ref.watch(myBadgesProvider).value ?? const <EarnedBadge>[];
    final catalog = ref.watch(badgeCatalogProvider).value ?? const <String, BadgeDef>{};
    final rare = earned.where((e) => catalog[e.badgeId]?.isRare ?? false).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader('Achievements', actionLabel: 'View passport', onAction: () => context.go(Routes.passport)),
        const SizedBox(height: Space.xs),
        Padding(
          padding: Space.page,
          child: KqCard(
            child: earned.isEmpty
                ? const Text('No badges yet. Complete a café quest to earn your first one.')
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${earned.length} of ${catalog.length} badges · $rare rare', style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: Space.sm),
                    Wrap(spacing: Space.sm, runSpacing: Space.sm, children: [
                      for (final e in earned.take(8)) Tooltip(message: catalog[e.badgeId]?.name ?? e.badgeId, child: BadgeIcon(badge: catalog[e.badgeId], size: 44)),
                    ]),
                  ]),
          ),
        ),
      ],
    );
  }
}
