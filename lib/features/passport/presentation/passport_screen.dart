import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/routing/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/errors.dart';
import '../../../shared/models/passport.dart';
import '../../../shared/models/quest.dart';
import '../../../shared/widgets/cafe_widgets.dart';
import '../../../shared/widgets/kq_card.dart';
import '../../../shared/widgets/media.dart';
import '../../../shared/widgets/page_header.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/skeleton.dart';
import '../../../shared/widgets/state_views.dart';
import '../../../shared/widgets/xp_progress.dart';
import '../../authentication/application/auth_providers.dart';
import '../../gallery/gallery_service.dart';
import '../../gallery/presentation/photo_viewer.dart';
import '../../quests/application/quest_service.dart';
import '../application/passport_services.dart';

/// Tab 4: the Cebu Coffee Passport (SDD PassportShelf, BadgeGrid).
class PassportScreen extends ConsumerWidget {
  const PassportScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider).value;
    final stamps = ref.watch(myStampsProvider);
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: AppColors.roast,
          onRefresh: () async {
            ref.invalidate(myStampsProvider);
            ref.invalidate(myBadgesProvider);
            ref.invalidate(myPhotosProvider);
          },
          child: ListView(
            padding: const EdgeInsets.only(bottom: Space.xxl),
            children: [
              const PageHeader(title: 'Your Stash', subtitle: 'Your Cebu café rewards'),
              Padding(
                padding: Space.page,
                child: KqCard(
                  padding: const EdgeInsets.all(Space.lg),
                  child: user == null
                      ? const Column(children: [Skeleton(width: double.infinity, height: 56), SizedBox(height: Space.md), Skeleton(width: double.infinity)])
                      : Column(
                          children: [
                            Row(children: [
                              UserAvatar(name: user.displayName, url: user.avatarUrl, radius: 28),
                              const SizedBox(width: Space.md),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(user.displayName, style: AppTypography.title),
                                  Text('Level ${user.level.level} · ${user.level.title}', style: Theme.of(context).textTheme.bodySmall),
                                ]),
                              ),
                            ]),
                            const SizedBox(height: Space.lg),
                            XpProgress(xp: user.xp),
                          ],
                        ),
                ),
              ),
              const SizedBox(height: Space.xl),
              stamps.when(
                loading: () => const SkeletonList(count: 1),
                error: (e, _) => ErrorView(message: friendlyError(e)),
                data: (map) => _StampShelf(stamps: map.values.toList()),
              ),
              const _CombosSection(),
              const SizedBox(height: Space.xl),
              const _BadgeSection(),
              const SizedBox(height: Space.xl),
              const _MyPhotosSection(),
            ],
          ),
        ),
      ),
    );
  }
}

class _StampShelf extends StatelessWidget {
  const _StampShelf({required this.stamps});
  final List<Stamp> stamps;

  @override
  Widget build(BuildContext context) {
    final sorted = [...stamps]..sort((a, b) {
        if (a.isGold() != b.isGold()) return a.isGold() ? -1 : 1;
        return (b.goldAt ?? b.firstVisitAt ?? DateTime(0)).compareTo(a.goldAt ?? a.firstVisitAt ?? DateTime(0));
      });
    final gold = stamps.where((s) => s.isGold()).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader('Café stamps'),
        Padding(
          padding: Space.page,
          child: Row(children: [
            _Count(value: stamps.length, label: 'Cafés visited', color: AppColors.roast),
            const SizedBox(width: Space.sm),
            _Count(value: gold, label: 'Quests completed', color: AppColors.goldDeep),
          ]),
        ),
        const SizedBox(height: Space.md),
        if (stamps.isEmpty)
          EmptyView(
            icon: Icons.local_cafe_outlined,
            title: 'Your stash is empty',
            message: 'Check in at a café to collect your first visit stamp.',
            actionLabel: 'Find a café',
            onAction: () => context.go(Routes.explore),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: Space.page,
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 120,
              mainAxisExtent: 140,
              crossAxisSpacing: Space.sm,
              mainAxisSpacing: Space.sm,
            ),
            itemCount: sorted.length,
            itemBuilder: (context, i) {
              final s = sorted[i];
              return Semantics(
                button: true,
                label: '${s.cafeName}, ${s.isGold() ? 'gold stamp' : 'visit stamp'}',
                excludeSemantics: true,
                child: InkWell(
                  borderRadius: Radii.card,
                  onTap: () => context.push(Routes.cafe(s.cafeId)),
                  child: Container(
                    padding: const EdgeInsets.all(Space.sm),
                    decoration: BoxDecoration(
                      color: s.isGold() ? AppColors.gold.withValues(alpha: 0.10) : AppColors.surface,
                      borderRadius: Radii.card,
                      border: Border.all(color: s.isGold() ? AppColors.gold : AppColors.latte),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text('${(i + 1).toString().padLeft(2, '0')}.', style: AppTypography.index.copyWith(fontSize: 10)),
                        const SizedBox(height: 4),
                        StampSeal(state: s.state, size: 48),
                        const SizedBox(height: 6),
                        Text(s.cafeName, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.value, required this.label, required this.color});
  final int value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          padding: const EdgeInsets.all(Space.md),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.08), borderRadius: Radii.card),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$value', style: AppTypography.headline.copyWith(color: color)),
            Text(label, style: Theme.of(context).textTheme.bodySmall),
          ]),
        ),
      );
}

class _CombosSection extends ConsumerWidget {
  const _CombosSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final combos = ref.watch(combosProvider).value ?? const <Quest>[];
    if (combos.isEmpty) return const SizedBox.shrink();
    final done = ref.watch(weekCompletedQuestsProvider).value ?? const <String>{};
    return Padding(
      padding: const EdgeInsets.only(top: Space.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader('Combo quests this week'),
          const SizedBox(height: Space.xs),
          SizedBox(
            height: 118,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: Space.page,
              itemCount: combos.length,
              separatorBuilder: (_, _) => const SizedBox(width: Space.sm),
              itemBuilder: (context, i) {
                final c = combos[i];
                final n = c.parts.where(done.contains).length;
                final complete = done.contains(c.id) || n == c.parts.length;
                return Container(
                  width: 220,
                  padding: const EdgeInsets.all(Space.md),
                  decoration: BoxDecoration(
                    color: complete ? AppColors.gold.withValues(alpha: 0.12) : AppColors.surface,
                    borderRadius: Radii.card,
                    border: Border.all(color: complete ? AppColors.gold : AppColors.latte),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Icon(complete ? Icons.check_circle_rounded : Icons.auto_awesome_outlined,
                            size: 18, color: complete ? AppColors.success : AppColors.goldDeep),
                        const SizedBox(width: 6),
                        Expanded(child: Text(c.title, style: Theme.of(context).textTheme.titleSmall, overflow: TextOverflow.ellipsis)),
                      ]),
                      const SizedBox(height: 4),
                      Text(c.instructions, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                      const Spacer(),
                      LinearProgressIndicator(value: c.parts.isEmpty ? 0 : n / c.parts.length, minHeight: 5, color: AppColors.gold),
                      const SizedBox(height: 4),
                      Text('$n/${c.parts.length} parts · +${c.xpReward} XP', style: const TextStyle(fontSize: 11)),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _BadgeSection extends ConsumerWidget {
  const _BadgeSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(badgeCatalogProvider);
    final earned = {for (final b in ref.watch(myBadgesProvider).value ?? const <EarnedBadge>[]) b.badgeId: b};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader('Badges · ${earned.length}'),
        const SizedBox(height: Space.xs),
        catalog.when(
          loading: () => const SkeletonList(count: 1),
          error: (e, _) => ErrorView(message: friendlyError(e)),
          data: (all) {
            final list = all.values.toList()
              ..sort((a, b) {
                final ea = earned.containsKey(a.id), eb = earned.containsKey(b.id);
                if (ea != eb) return ea ? -1 : 1;
                return a.name.compareTo(b.name);
              });
            if (list.isEmpty) {
              return const EmptyView(icon: Icons.military_tech_outlined, title: 'No badges available yet');
            }
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: Space.page,
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 110,
                mainAxisExtent: 124,
                crossAxisSpacing: Space.sm,
                mainAxisSpacing: Space.sm,
              ),
              itemCount: list.length,
              itemBuilder: (context, i) {
                final b = list[i];
                final e = earned[b.id];
                return Semantics(
                  button: true,
                  label: '${b.name}, ${b.rarity}, ${e == null ? 'unclaimed' : 'earned'}',
                  excludeSemantics: true,
                  child: InkWell(
                    borderRadius: Radii.card,
                    onTap: () => _showBadge(context, b, e),
                    child: Column(children: [
                      const SizedBox(height: 4),
                      BadgeIcon(badge: b, earned: e != null, size: 60),
                      const SizedBox(height: 6),
                      Text(b.name, maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: e == null ? AppColors.inkFaint : AppColors.ink)),
                      // Unclaimed badges are greyed out; say so in words too.
                      if (e == null)
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.lock_outline_rounded, size: 10, color: AppColors.inkFaint),
                          const SizedBox(width: 2),
                          Text('Unclaimed · ${b.isRare ? 'Rare' : 'Common'}', style: TextStyle(fontSize: 10, color: AppColors.inkFaint)),
                        ])
                      else
                        Text(b.isRare ? 'Rare' : 'Common',
                            style: TextStyle(fontSize: 10, color: b.isRare ? AppColors.goldDeep : AppColors.inkMuted)),
                    ]),
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }

  void _showBadge(BuildContext context, BadgeDef b, EarnedBadge? e) {
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              BadgeIcon(badge: b, earned: e != null, size: 96),
              const SizedBox(height: Space.md),
              Text(b.name, style: AppTypography.headline, textAlign: TextAlign.center),
              const SizedBox(height: 4),
              Pill(label: b.isRare ? 'Rare' : 'Common', color: b.isRare ? AppColors.goldDeep : AppColors.success),
              const SizedBox(height: Space.md),
              Text(b.description, textAlign: TextAlign.center, style: Theme.of(c).textTheme.bodyLarge),
              const SizedBox(height: Space.sm),
              Text(
                e == null
                    ? 'Unclaimed. Complete a matching quest to add it to your Stash.'
                    : 'Earned ${e.earnedAt == null ? '' : DateFormat.yMMMMd().format(e.earnedAt!)}',
                style: Theme.of(c).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MyPhotosSection extends ConsumerWidget {
  const _MyPhotosSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photos = ref.watch(myPhotosProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader('My quest photos'),
        Padding(
          padding: Space.page,
          child: Text('Tap a photo to make it public or private, or delete it.', style: TextStyle(fontSize: 12, color: AppColors.inkMuted)),
        ),
        const SizedBox(height: Space.sm),
        photos.when(
          loading: () => const SkeletonList(count: 1),
          error: (e, _) => ErrorView(message: friendlyError(e)),
          data: (list) => list.isEmpty
              ? const EmptyView(icon: Icons.photo_camera_outlined, title: 'No quest photos yet', message: 'Photos from completed quests appear here.')
              : PhotoGrid(photos: list, showVisibility: true),
        ),
      ],
    );
  }
}
