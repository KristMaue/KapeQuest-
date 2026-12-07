import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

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

/// Renders the pill markers to bitmaps for Google Maps, cached by
/// label/state/selection so each is drawn once.
class MapPinFactory {
  MapPinFactory(this.devicePixelRatio);
  final double devicePixelRatio;
  final _cache = <String, BitmapDescriptor>{};
  final _icons = <String, PictureInfo>{};

  Future<BitmapDescriptor> pin(String name, StampState? state, {bool selected = false}) async {
    final label = pinLabel(name);
    final key = '$label|$state|$selected';
    final hit = _cache[key];
    if (hit != null) return hit;

    final style = pinStyle(state);
    final icon = _icons[style.icon] ??= await vg.loadPicture(SvgAssetLoader(style.icon), null);
    final dpr = devicePixelRatio;
    final scale = selected ? 1.05 : 1.0;

    final text = TextPainter(
      text: TextSpan(
        text: label,
        style: TextStyle(fontFamily: 'DMSans', fontSize: 12, height: 16 / 12, fontWeight: FontWeight.w500, letterSpacing: 0.1, color: style.fg),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    // Layout in logical px: 14 padding, 16 icon, 4 gap, text, 14 padding, 2px white border.
    const pad = 14.0, iconSize = 16.0, gap = 4.0, border = 2.0, ring = 4.0;
    final halo = selected ? ring : 0.0;
    final pillW = pad + iconSize + gap + text.width + pad;
    const pillH = 44.0;
    final w = (pillW + halo * 2 + 4) * scale, h = (pillH + halo * 2 + 6) * scale;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(dpr * scale);
    final origin = Offset(halo + 2, halo + 1);
    final rect = RRect.fromRectAndRadius(origin & Size(pillW, pillH), const Radius.circular(pillH / 2));

    // Selected ring (rgba(61,33,14,0.3)) and soft drop shadow.
    if (selected) canvas.drawRRect(rect.inflate(ring), Paint()..color = AppColors.roast.withValues(alpha: 0.3));
    canvas.drawRRect(rect.shift(const Offset(0, 2)), Paint()
      ..color = const Color(0x22000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
    canvas.drawRRect(rect, Paint()..color = Colors.white);
    canvas.drawRRect(rect.deflate(border), Paint()..color = style.bg);

    // Icon (exact Figma SVG) scaled to 16x16.
    canvas.save();
    canvas.translate(origin.dx + pad, origin.dy + (pillH - iconSize) / 2);
    final s = icon.size;
    if (s.width > 0 && s.height > 0) canvas.scale(iconSize / s.width, iconSize / s.height);
    canvas.drawPicture(icon.picture);
    canvas.restore();

    text.paint(canvas, Offset(origin.dx + pad + iconSize + gap, origin.dy + (pillH - text.height) / 2));

    final image = await recorder.endRecording().toImage((w * dpr).ceil(), (h * dpr).ceil());
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    final descriptor = BitmapDescriptor.bytes(bytes!.buffer.asUint8List(), imagePixelRatio: dpr);
    _cache[key] = descriptor;
    return descriptor;
  }
}
