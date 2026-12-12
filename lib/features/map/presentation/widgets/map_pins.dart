import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../shared/models/passport.dart';

/// Pin style per stamp state (Figma "Cafe Marker" pills).
({Color bg, Color fg, String icon}) pinStyle(StampState? s) => switch (s) {
      StampState.gold => (bg: AppColors.caramel, fg: AppColors.ink, icon: 'assets/figma/pin_gold.svg'),
      StampState.visit => (bg: AppColors.roast, fg: Colors.white, icon: 'assets/figma/pin_visited.svg'),
      null => (bg: AppColors.charcoal, fg: AppColors.onCharcoal, icon: 'assets/figma/pin_new.svg'),
    };

/// Short pin label: "Tightrope Coffee" -> "Tightrope", max ~14 chars.
String pinLabel(String name) {
  final words = name.replaceAll(RegExp(r'\(.*?\)'), '').trim().split(RegExp(r'\s+'));
  var label = words.first;
  if (label.length < 5 && words.length > 1) label = '$label ${words[1]}';
  return label.length > 14 ? '${label.substring(0, 13)}…' : label;
}

/// Room each pin's marker reserves on the map. The pill is centred inside
/// and only the pill itself takes taps.
const mapPinBoxWidth = 190.0;
const mapPinBoxHeight = 60.0;

/// Figma "Cafe Marker" pill: stamp icon and short café name, white border,
/// soft shadow, and a roast ring when selected.
class MapPin extends StatelessWidget {
  const MapPin({super.key, required this.name, required this.state, this.selected = false, required this.onTap});
  final String name;
  final StampState? state;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = pinStyle(state);
    final label = pinLabel(name);
    return Center(
      child: Semantics(
        button: true,
        selected: selected,
        label: name,
        excludeSemantics: true,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedScale(
            scale: selected ? 1.05 : 1,
            duration: const Duration(milliseconds: 150),
            child: Container(
              // Selected ring: rgba(61,33,14,0.3).
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: selected ? AppColors.roast.withValues(alpha: 0.3) : Colors.transparent,
                borderRadius: BorderRadius.circular(26),
              ),
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: style.bg,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 6, offset: Offset(0, 2))],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SvgPicture.asset(style.icon, width: 16, height: 16),
                    const SizedBox(width: 4),
                    Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w500, letterSpacing: 0.1, color: style.fg),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The user's position: a blue dot with a white ring and a soft halo.
class MyLocationDot extends StatelessWidget {
  const MyLocationDot({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Your location',
      child: Center(
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: const Color(0xFF1A73E8).withValues(alpha: 0.18), shape: BoxShape.circle),
          alignment: Alignment.center,
          child: Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(
              color: const Color(0xFF1A73E8),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 3, offset: Offset(0, 1))],
            ),
          ),
        ),
      ),
    );
  }
}
