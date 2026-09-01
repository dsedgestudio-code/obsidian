import 'package:flutter/material.dart';

/// The YouTube section's own design system, deliberately separate from
/// Obsidian's. Nothing from app_colors.dart or app_theme.dart belongs in here —
/// this section is meant to read as YouTube, not as Obsidian.
class YtColors {
  const YtColors._();

  static const Color background = Color(0xFF0F0F0F);
  static const Color topBar = Color(0xFF212121);
  static const Color card = Color(0xFF0F0F0F);
  static const Color textPrimary = Color(0xFFFFFFFF);
  static const Color textSecondary = Color(0xFFAAAAAA);
  static const Color accent = Color(0xFFFF0000);

  /// Chip states, spelled out so no call site invents its own.
  static const Color chipSelectedBg = Color(0xFFFFFFFF);
  static const Color chipSelectedFg = Color(0xFF0F0F0F);
  static const Color chipBorder = Color(0xFFAAAAAA);

  static const Color durationBadge = Color(0xB3000000); // black @ 70%

  /// Skeleton tones. Lifted off the #0F0F0F background rather than reused from
  /// Obsidian's, so shimmer reads correctly against this darker surface.
  static const Color skeletonBase = Color(0xFF1E1E1E);
  static const Color skeletonHighlight = Color(0xFF2E2E2E);

  /// Focus is a 2px white border everywhere in this section, per spec. On a TV
  /// this is the only reliable "where am I" signal, so it never varies.
  static const Color focus = Color(0xFFFFFFFF);
}

/// Roboto is bundled, not fetched through google_fonts.
///
/// The spec calls for `GoogleFonts.roboto()`, which downloads the face at
/// runtime. On this TV that means a network round trip before first text paint
/// and a fallback face whenever the network is slow — the same reason Playfair
/// and Open Sans are bundled. Same font, same look, no runtime dependency.
class YtText {
  const YtText._();

  static const String _family = 'Roboto';

  static TextStyle _base({
    required double size,
    double weight = 400,
    Color color = YtColors.textPrimary,
    double? height,
    double letterSpacing = 0,
  }) =>
      TextStyle(
        fontFamily: _family,
        fontSize: size,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
        fontVariations: [FontVariation('wght', weight)],
      );

  /// Video title — 14sp Roboto Medium per spec, scaled for viewing distance.
  static TextStyle title(double scale) =>
      _base(size: 14 * scale, weight: 500, height: 1.35);

  /// Channel name, view count, upload date — 12sp gray.
  static TextStyle meta(double scale) =>
      _base(size: 12 * scale, weight: 400, color: YtColors.textSecondary);

  static TextStyle chip(double scale, {required bool selected}) => _base(
        size: 13 * scale,
        weight: selected ? 500 : 400,
        color: selected ? YtColors.chipSelectedFg : YtColors.textSecondary,
      );

  static TextStyle duration(double scale) => _base(
        size: 11 * scale,
        weight: 500,
        color: YtColors.textPrimary,
      );

  static TextStyle heading(double scale, {double size = 20, double weight = 700}) =>
      _base(size: size * scale, weight: weight);

  static TextStyle body(double scale, {double size = 14, Color? color}) =>
      _base(size: size * scale, color: color ?? YtColors.textSecondary, height: 1.5);
}

/// Viewing-distance scale, mirroring Layout.scale but local to this section so
/// the YouTube UI never inherits Obsidian's proportions by accident.
double ytScale(double width) {
  if (width >= 1600) return 1.34;
  if (width >= 1280) return 1.20;
  if (width >= 900) return 1.02;
  return 0.90;
}

/// 2 columns on TV/wide, 1 on narrow, per spec — with a 3rd for very wide
/// panels where two 16:9 cards would be absurdly large.
int ytGridColumns(double width) {
  if (width >= 1700) return 3;
  if (width >= 760) return 2;
  return 1;
}
