import 'package:flutter/material.dart';

/// Palette from assets/color_scheme/preview.webp. Dark only, no light theme.
class AppColors {
  const AppColors._();

  static const Color black = Color(0xFF000000);
  static const Color white = Color(0xFFFFFFFF);
  static const Color red = Color(0xFFDF2531);

  /// The two surface tints from the palette card.
  static const Color surface45 = Color(0x73DF2531); // #df2531 @ 45%
  static const Color surface65 = Color(0xA6DF2531); // #df2531 @ 65%

  static const Color textPrimary = white;
  static const Color textSecondary = Color(0xA6FFFFFF); // white @ 65%

  /// Placeholder / shimmer greys. Never pure white — this app has no light state.
  static const Color shimmerBase = Color(0xFF161616);
  static const Color shimmerHighlight = Color(0xFF2C2C2C);

  /// Scrim under hero text so the title stays readable over any backdrop.
  static const List<Color> heroScrim = [
    Color(0x00000000),
    Color(0x99000000),
    Color(0xFF000000),
  ];
}
