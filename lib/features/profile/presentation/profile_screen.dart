import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/theme_mode_controller.dart';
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
            if (user == null) return const LoadingView(message: 'Setting up your stash…');
            return RefreshIndicator(
              color: AppColors.roast,
              onRefresh: () async => ref.invalidate(checkinCountProvider),
              child: ListView(
                padding: const EdgeInsets.only(bottom: Space.xxl),
                children: [
                  PageHeader(
                    title: 'Profile',
                    actions: [
                      IconButton(
                        tooltip: AppColors.isDark ? 'Switch to light mode' : 'Switch to dark mode',
                        icon: Icon(AppColors.isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
                        onPressed: () => ref.read(themeModeProvider.notifier).toggle(AppColors.isDark ? Brightness.dark : Brightness.light),
                      ),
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
                            leading: Icon(Icons.admin_panel_settings_outlined, color: AppColors.roast),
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

/// The profile's focal point: a large centred avatar, then name, email and
/// level, then XP progress. Capped in width so it stays balanced on tablets.
class _IdentityCard extends StatelessWidget {
  const _IdentityCard({required this.user});
  final AppUser user;

  static const _avatarRadius = 52.0;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: KqCard(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.xl, Space.lg, Space.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // A thin ring sets the avatar off from the card.
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.caramel.withValues(alpha: 0.6), width: 2),
                ),
                child: UserAvatar(name: user.displayName, url: user.avatarUrl, radius: _avatarRadius),
              ),
              const SizedBox(height: Space.md),
              Text(
                user.displayName,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.headline.copyWith(fontSize: 22),
              ),
              if (user.email != null) ...[
                const SizedBox(height: 2),
                Text(
                  user.email!,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
              const SizedBox(height: Space.sm),
              Pill(label: 'Level ${user.level.level} · ${user.level.title}', color: AppColors.terracotta),
              const SizedBox(height: Space.lg),
              XpProgress(xp: user.xp),
            ],
          ),
        ),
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
            Text(label, textAlign: TextAlign.center, style: AppTypography.overline.copyWith(color: AppColors.inkMuted, fontSize: 10.5, letterSpacing: 0.8)),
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
          Padding(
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
                      CafeCover(url: c.coverUrl, storagePath: c.coverPhotoPath, height: 100, width: 140, radius: Radii.card, iconSize: 28),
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
        SectionHeader('Achievements', actionLabel: 'View stash', onAction: () => context.go(Routes.passport)),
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
