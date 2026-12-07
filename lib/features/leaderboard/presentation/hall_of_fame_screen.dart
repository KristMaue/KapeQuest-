import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/routing/routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/errors.dart';
import '../../../core/utils/week.dart';
import '../../../shared/widgets/cafe_widgets.dart';
import '../../../shared/widgets/state_views.dart';
import '../application/vote_service.dart';

/// Past Cafés of the Week (SDD getHallOfFame).
class HallOfFameScreen extends ConsumerWidget {
  const HallOfFameScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final results = ref.watch(hallOfFameProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Hall of Fame')),
      body: results.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorView(message: friendlyError(e), onRetry: () => ref.invalidate(hallOfFameProvider)),
        data: (list) => list.isEmpty
            ? const EmptyView(
                icon: Icons.military_tech_outlined,
                title: 'No winners yet',
                message: 'The first Café of the Week will be announced on a Monday at 8:00 AM.',
              )
            : ListView.separated(
                padding: const EdgeInsets.all(Space.lg),
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(height: Space.sm),
                itemBuilder: (context, i) {
                  final r = list[i];
                  return Material(
                    color: i == 0 ? AppColors.gold.withValues(alpha: 0.12) : AppColors.surface,
                    borderRadius: Radii.card,
                    child: ListTile(
                      shape: const RoundedRectangleBorder(borderRadius: Radii.card),
                      contentPadding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.xs),
                      onTap: () => context.push(Routes.cafe(r.winnerCafeId!)),
                      leading: CafeCover(url: r.winnerPhoto, width: 52, height: 52, radius: const BorderRadius.all(Radii.sm), iconSize: 22),
                      title: Text(r.winnerName ?? 'Café', style: AppTypography.title.copyWith(fontSize: 17)),
                      subtitle: Text('${PhWeek.rangeLabel(r.weekId)} · ${r.winnerPoints} pts · ${r.winnerVoters} voters'),
                      trailing: const Icon(Icons.emoji_events_rounded, color: AppColors.gold),
                    ),
                  );
                },
              ),
      ),
    );
  }
}
