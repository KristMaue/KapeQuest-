import 'package:flutter/material.dart';

/// KapeQuest palette, taken from the Figma design (file MsyKP05pWMwSljdUA9OMfZ).
///
/// Token names are kept from the original palette so every screen picks up
/// the Figma values; the comments give the Figma role of each one.
///
/// Every token has a light value (the Figma design) and a dark value. The
/// app reads them through these getters, and [KapeQuestApp] switches the
/// palette with [applyBrightness] and rebuilds the tree when the theme mode
/// changes, so screens never need to know which mode is active. Colours that
/// must look the same in both modes (photo overlays, map pins, camera UI)
/// use the `*Fixed` tokens.
abstract final class AppColors {
  static bool _dark = false;

  /// Whether the dark palette is active.
  static bool get isDark => _dark;

  /// Selects the palette. Returns true when it changed.
  static bool applyBrightness(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    if (dark == _dark) return false;
    _dark = dark;
    return true;
  }

  static Color _pick(Color light, Color dark) => _dark ? dark : light;

  // Brand
  /// Primary — espresso brown (buttons, active tab). Dark mode uses a toasted
  /// caramel that keeps white labels readable on fills and still reads as an
  /// accent on the dark page.
  static Color get roast => _pick(const Color(0xFF3D210E), const Color(0xFFA86C42));
  static Color get caramel => _pick(const Color(0xFFDA9E74), const Color(0xFFE2AD84)); // Accent — arrow on primary buttons, highlights
  static Color get terracotta => _pick(const Color(0xFFC45B3E), const Color(0xFFD16A4D)); // Secondary — closed / favourite accents
  static Color get sage => _pick(const Color(0xFF708A44), const Color(0xFF8DA65C)); // Tertiary — open status
  static Color get cream => _pick(const Color(0xFFFAF6F2), const Color(0xFF15100D)); // Page background

  // Roast tints and shades
  static const espresso = Color(0xFF240D01); // deepest brown, dark overlays (same in both modes)

  /// Deep brown for highlight panels that carry caramel or peach text, such
  /// as the first-place podium. Stays dark in dark mode, where [roast] lightens.
  static Color get hero => _pick(const Color(0xFF3D210E), const Color(0xFF3B2415));
  static Color get roastDark => _pick(const Color(0xFF2A1609), const Color(0xFF8E5A36)); // pressed primary
  static Color get latte => _pick(const Color(0xFFCDC5BE), const Color(0xFF45382F)); // borders, dividers
  static Color get foam => _pick(const Color(0xFFF1EDE9), const Color(0xFF2A211C)); // input fills, soft cards
  static const peach = Color(0xFFFFDBC8); // light text on dark brown (same in both modes)
  static Color get parchment => _pick(const Color(0xFFEFE7DF), const Color(0xFF33281F)); // secondary round/pill buttons
  static const charcoal = Color(0xFF31302E); // "not visited" map pins, camera chrome
  static const onCharcoal = Color(0xFFF4F0EC);

  // Text
  static Color get ink => _pick(const Color(0xFF1C1C19), const Color(0xFFF3ECE5));
  static Color get inkMuted => _pick(const Color(0xFF4A4640), const Color(0xFFCDBFB3));
  static Color get inkFaint => _pick(const Color(0xFF7D766F), const Color(0xFF9A8D82));
  static const onDark = Colors.white;

  /// Cream that stays light in dark mode: text and icons on photos, the camera
  /// and other surfaces that are dark in both modes.
  static const creamFixed = Color(0xFFFAF6F2);

  /// Ink that stays dark in dark mode: text on gold and caramel fills.
  static const inkFixed = Color(0xFF1C1C19);

  // Status chips
  static Color get sageSoft => _pick(const Color(0xF2E6ECD8), const Color(0xF2263019));
  static Color get sageBorder => _pick(const Color(0xFFC9D6B0), const Color(0xFF41502B));
  static Color get sageInk => _pick(const Color(0xFF3B4A23), const Color(0xFFC8D9A6));
  static Color get terracottaSoft => _pick(const Color(0xF2F4DDD4), const Color(0xF23A221A));
  static Color get terracottaBorder => _pick(const Color(0xFFE2B9AA), const Color(0xFF6E3C2C));
  static Color get terracottaInk => _pick(const Color(0xFF7A301D), const Color(0xFFF2B8A5));

  // Gamification metals
  static const gold = Color(0xFFC9A04E); // metallic, for icons on light surfaces
  static Color get goldDeep => _pick(const Color(0xFF9C7A33), const Color(0xFFD6B266));
  static Color get goldLight => _pick(const Color(0xFFF3DC8A), const Color(0xFF6E5B26)); // Figma: hero card border
  static Color get goldSoft => _pick(const Color(0xFFFAF0CA), const Color(0xFF3A3018)); // Figma: "Cafe of the Week" chip fill
  static Color get goldBorder => _pick(const Color(0xFFEED98B), const Color(0xFF5E4E22));
  static Color get goldInk => _pick(const Color(0xFF4A3B12), const Color(0xFFF1DC9A)); // text on goldSoft
  static const silver = Color(0xFFA9A9A6);
  static const bronze = Color(0xFFB07446);

  // Feedback
  static Color get success => _pick(const Color(0xFF4F6B2A), const Color(0xFF93B062));
  static Color get error => _pick(const Color(0xFFB3452C), const Color(0xFFE5806A));
  static Color get warning => _pick(const Color(0xFFC98A2B), const Color(0xFFDDA04A));

  /// Cards and raised surfaces (white in light mode).
  static Color get surface => _pick(Colors.white, const Color(0xFF201915));
  static const scrim = Color(0x66000000);

  /// Placeholder fill for café covers that have no photo yet.
  static List<Color> get coverPlaceholder =>
      _dark ? const [Color(0xFF3A2D24), Color(0xFF2C221B)] : const [Color(0xFFEADBC8), Color(0xFFD9C2A7)];

  /// Soft shadow tint. Shadows barely show on a dark page, so dark mode
  /// deepens them a little.
  static Color shadow(int lightAlpha) => _dark
      ? Color.fromARGB((lightAlpha * 2.2).clamp(0, 255).round(), 0, 0, 0)
      : Color.fromARGB(lightAlpha, 0x2E, 0x1B, 0x12);
}
