import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/haptics.dart';
import '../../../../shared/models/cafe.dart';
import '../../../discovery/application/cafe_service.dart';

/// "Favorites" tab on Explore: show only the user's saved cafés.
class FavoritesOnly extends Notifier<bool> {
  @override
  bool build() => false;
  void toggle() => state = !state;
  void clear() => state = false;
}

final exploreFavoritesOnlyProvider = NotifierProvider<FavoritesOnly, bool>(FavoritesOnly.new);

/// Figma "Tablist - Cafe filters": underlined text tabs. Filters still
/// combine (e.g. Wi-Fi + Quiet); "All" clears them.
class ExploreFilterTabs extends ConsumerWidget {
  const ExploreFilterTabs({super.key});

  static const _order = [
    AmenityFilter.openNow,
    AmenityFilter.topRated,
    AmenityFilter.wifi,
    AmenityFilter.outlets,
    AmenityFilter.quiet,
    AmenityFilter.open24,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(amenityFiltersProvider);
    final favOnly = ref.watch(exploreFavoritesOnlyProvider);
    final none = selected.isEmpty && !favOnly;

    return DecoratedBox(
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.latte))),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            _Tab(
              label: 'All',
              active: none,
              onTap: () {
                ref.read(amenityFiltersProvider.notifier).clear();
                ref.read(exploreFavoritesOnlyProvider.notifier).clear();
              },
            ),
            _Tab(label: 'Favorites', active: favOnly, onTap: () => ref.read(exploreFavoritesOnlyProvider.notifier).toggle()),
            for (final f in _order)
              _Tab(label: f.label, active: selected.contains(f), onTap: () => ref.read(amenityFiltersProvider.notifier).toggle(f)),
          ],
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.label, required this.active, required this.onTap});
  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: active,
      label: '$label filter',
      excludeSemantics: true,
      child: InkWell(
        onTap: () {
          Haptics.toggle();
          onTap();
        },
        child: Padding(
          padding: const EdgeInsets.only(right: 14),
          child: AnimatedContainer(
            duration: Motion.fast,
            padding: const EdgeInsets.only(top: 6, bottom: 8),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: active ? AppColors.roast : Colors.transparent, width: 2)),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                height: 16 / 12,
                letterSpacing: 0.1,
                fontWeight: FontWeight.w500,
                color: active ? AppColors.ink : AppColors.inkMuted,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
