import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/haptics.dart';
import '../../features/discovery/application/cafe_service.dart';
import '../models/cafe.dart';

/// SDD FilterChipBar: Wi-Fi, Quiet, Open Now, 24/7, Outlets. Shared by
/// Explore and Map so both refresh in place from the same selection.
class FilterChipBar extends ConsumerWidget {
  const FilterChipBar({super.key, this.padding = Space.page, this.onSurface = false});
  final EdgeInsets padding;

  /// Draws chips with a solid background for use over the map.
  final bool onSurface;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(amenityFiltersProvider);
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: padding,
        children: [
          for (final f in AmenityFilter.values) ...[
            FilterChip(
              avatar: Icon(f.icon, size: 16, color: selected.contains(f) ? AppColors.creamFixed : AppColors.roast),
              label: Text(f.label),
              selected: selected.contains(f),
              showCheckmark: false,
              backgroundColor: onSurface ? AppColors.surface : null,
              elevation: onSurface ? 2 : 0,
              labelStyle: TextStyle(
                color: selected.contains(f) ? AppColors.creamFixed : AppColors.ink,
                fontWeight: FontWeight.w600,
                fontSize: 12.5,
              ),
              onSelected: (_) {
                Haptics.toggle();
                ref.read(amenityFiltersProvider.notifier).toggle(f);
              },
            ),
            const SizedBox(width: Space.xs),
          ],
          if (selected.isNotEmpty)
            ActionChip(
              label: const Text('Clear'),
              avatar: const Icon(Icons.close_rounded, size: 16),
              backgroundColor: onSurface ? AppColors.surface : null,
              onPressed: () {
                Haptics.tap();
                ref.read(amenityFiltersProvider.notifier).clear();
              },
            ),
        ],
      ),
    );
  }
}
