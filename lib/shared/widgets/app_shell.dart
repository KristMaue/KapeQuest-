import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'kq_svg.dart';
import '../../core/theme/app_colors.dart';
import '../../core/utils/haptics.dart';

/// Bottom navigation (Figma "Nav - Primary navigation"). Café details,
/// quests and galleries open from a café, not from here.
///
/// The Figma nav has four tabs; Stash (formerly Passport) is kept as a fifth because the SDD
/// requires it. It uses a Material icon in the same size and colours.
class AppShell extends StatelessWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  static const _items = [
    (svg: 'assets/figma/nav_explore.svg', activeSvg: 'assets/figma/nav_explore_active.svg', icon: null, label: 'Explore'),
    (svg: 'assets/figma/nav_map.svg', activeSvg: 'assets/figma/nav_map_active.svg', icon: null, label: 'Map'),
    (svg: 'assets/figma/nav_leaderboard.svg', activeSvg: null, icon: null, label: 'Leaderboard'),
    (svg: null, activeSvg: null, icon: Icons.menu_book_outlined, label: 'Stash'),
    (svg: 'assets/figma/nav_profile.svg', activeSvg: null, icon: null, label: 'Profile'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: shell,
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.latte)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 7, 8, 6),
            child: Row(
              children: [
                for (var i = 0; i < _items.length; i++)
                  Expanded(child: _NavItem(item: _items[i], active: shell.currentIndex == i, onTap: () => _go(i))),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _go(int i) {
    if (i != shell.currentIndex) Haptics.tap();
    // Tapping the active tab again: let its screen react (Explore scrolls to
    // the top), and return the tab to its root page.
    if (i == shell.currentIndex) TabReselect._fire(i);
    shell.goBranch(i, initialLocation: i == shell.currentIndex);
  }
}

/// Tells a tab's root screen that its nav item was tapped while that tab was
/// already selected. Listen with [TabReselect.of] and the tab's index.
class TabReselect {
  TabReselect._();

  static const explore = 0;
  static final _pulses = <int, _Pulse>{};

  static Listenable of(int index) => _pulses.putIfAbsent(index, _Pulse.new);

  static void _fire(int index) => _pulses[index]?.fire();
}

class _Pulse extends ChangeNotifier {
  void fire() => notifyListeners();
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.item, required this.active, required this.onTap});
  final ({String? svg, String? activeSvg, IconData? icon, String label}) item;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.roast : AppColors.inkMuted;
    return Semantics(
      selected: active,
      button: true,
      label: item.label,
      excludeSemantics: true,
      child: InkResponse(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(
                  width: 22,
                  height: 22,
                  child: item.svg != null
                      ? KqSvg((active ? item.activeSvg : null) ?? item.svg!, width: 22, height: 22, colorFilter: ColorFilter.mode(color, BlendMode.srcIn))
                      : Icon(item.icon, size: 22, color: color),
                ),
                const SizedBox(height: 2),
                Text(
                  item.label,
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 12,
                    height: 16 / 12,
                    letterSpacing: 0.1,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
