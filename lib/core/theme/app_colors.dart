import 'package:flutter/material.dart';

/// KapeQuest palette, taken from the Figma design (file MsyKP05pWMwSljdUA9OMfZ).
///
/// Token names are kept from the original palette so every screen picks up
/// the Figma values; the comments give the Figma role of each one.
abstract final class AppColors {
  // Brand
  static const roast = Color(0xFF3D210E); // Primary — espresso brown (buttons, active tab)
  static const caramel = Color(0xFFDA9E74); // Accent — arrow on primary buttons, highlights
  static const terracotta = Color(0xFFC45B3E); // Secondary — closed / favourite accents
  static const sage = Color(0xFF708A44); // Tertiary — open status
  static const cream = Color(0xFFFAF6F2); // Page background

  // Roast tints and shades
  static const espresso = Color(0xFF240D01); // deepest brown, dark overlays
  static const roastDark = Color(0xFF2A1609);
  static const latte = Color(0xFFCDC5BE); // borders, dividers
  static const foam = Color(0xFFF1EDE9); // input fills, soft cards
  static const peach = Color(0xFFFFDBC8); // light text on dark brown
  static const parchment = Color(0xFFEFE7DF); // secondary round/pill buttons
  static const charcoal = Color(0xFF31302E); // "not visited" map pins
  static const onCharcoal = Color(0xFFF4F0EC);

  // Text
  static const ink = Color(0xFF1C1C19);
  static const inkMuted = Color(0xFF4A4640);
  static const inkFaint = Color(0xFF7D766F);
  static const onDark = Colors.white;

  // Status chips
  static const sageSoft = Color(0xF2E6ECD8);
  static const sageBorder = Color(0xFFC9D6B0);
  static const sageInk = Color(0xFF3B4A23);
  static const terracottaSoft = Color(0xF2F4DDD4);
  static const terracottaBorder = Color(0xFFE2B9AA);
  static const terracottaInk = Color(0xFF7A301D);

  // Gamification metals
  static const gold = Color(0xFFC9A04E); // metallic, for icons on light surfaces
  static const goldDeep = Color(0xFF9C7A33);
  static const goldLight = Color(0xFFF3DC8A); // Figma: hero card border
  static const goldSoft = Color(0xFFFAF0CA); // Figma: "Cafe of the Week" chip fill
  static const goldBorder = Color(0xFFEED98B);
  static const goldInk = Color(0xFF4A3B12); // text on goldSoft
  static const silver = Color(0xFFA9A9A6);
  static const bronze = Color(0xFFB07446);

  // Feedback
  static const success = Color(0xFF4F6B2A);
  static const error = Color(0xFFB3452C);
  static const warning = Color(0xFFC98A2B);

  static const surface = Colors.white;
  static const scrim = Color(0x66000000);
}
