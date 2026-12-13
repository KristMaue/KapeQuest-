import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/theme/app_colors.dart';

/// An SVG icon from assets/figma.
///
/// The Figma exports have their colours baked in (ink, muted ink, roast).
/// In light mode they are drawn as exported. In dark mode, icons drawn in one
/// of those dark colours are tinted with its dark-palette counterpart so they
/// stay visible on dark surfaces. Icons that sit on fixed-colour fills (white
/// glyphs, the gold pin, brand logos) are left alone. An explicit
/// [colorFilter] always wins.
class KqSvg extends StatelessWidget {
  const KqSvg(this.asset, {super.key, this.width, this.height, this.colorFilter, this.semanticsLabel});

  final String asset;
  final double? width;
  final double? height;
  final ColorFilter? colorFilter;
  final String? semanticsLabel;

  // Exported colour of each tintable icon, by file name.
  static const _ink = {'apple', 'back', 'back_small', 'camera', 'directions', 'expand', 'heart_outline_dark', 'route'};
  static const _inkMuted = {'chevron_right', 'eye_toggle', 'flag', 'heart_outline', 'nav_explore', 'nav_leaderboard', 'nav_map', 'nav_profile', 'search'};
  static const _roast = {'amenity_outlets', 'amenity_quiet', 'amenity_wifi', 'locate', 'nav_explore_active', 'nav_map_active'};
  static const _goldInk = {'crown'};

  ColorFilter? _darkTint() {
    final name = asset.split('/').last.replaceAll('.svg', '');
    final Color? c = _ink.contains(name)
        ? AppColors.ink
        : _inkMuted.contains(name)
            ? AppColors.inkMuted
            : _roast.contains(name)
                ? AppColors.caramel
                : _goldInk.contains(name)
                    ? AppColors.goldInk
                    : null;
    return c == null ? null : ColorFilter.mode(c, BlendMode.srcIn);
  }

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      asset,
      width: width,
      height: height,
      semanticsLabel: semanticsLabel,
      colorFilter: colorFilter ?? (AppColors.isDark ? _darkTint() : null),
    );
  }
}
