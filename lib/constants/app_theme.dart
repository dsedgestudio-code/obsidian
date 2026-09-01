import 'package:flutter/material.dart';
import 'app_colors.dart';

/// Both families are variable fonts shipped as a single file each, so weight is
/// selected on the `wght` axis rather than by swapping font assets. Setting
/// `fontWeight` alone would NOT move a variable axis — it has to be a
/// FontVariation, so always go through [heading] / [body].
class AppText {
  const AppText._();

  static const String _display = 'Playfair'; // matches the OBSIDIAN wordmark
  static const String _body = 'OpenSans';

  static TextStyle heading({
    required double size,
    double weight = 500,
    Color color = AppColors.textPrimary,
    double letterSpacing = 0,
    double? height,
  }) =>
      TextStyle(
        fontFamily: _display,
        fontSize: size,
        color: color,
        letterSpacing: letterSpacing,
        height: height,
        fontVariations: [FontVariation('wght', weight)],
      );

  static TextStyle body({
    required double size,
    double weight = 400,
    Color color = AppColors.textSecondary,
    double letterSpacing = 0,
    double? height,
  }) =>
      TextStyle(
        fontFamily: _body,
        fontSize: size,
        color: color,
        letterSpacing: letterSpacing,
        height: height,
        fontVariations: [FontVariation('wght', weight)],
      );
}

ThemeData buildObsidianTheme() {
  return ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: AppColors.black,
    canvasColor: AppColors.black,
    fontFamily: 'OpenSans',
    colorScheme: const ColorScheme.dark(
      primary: AppColors.red,
      surface: AppColors.black,
      onPrimary: AppColors.white,
    ),
    // A TV is driven by a remote, not a finger. Ripples chase focus around and
    // read as lag on a weak GPU; focus scale is the affordance instead.
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    useMaterial3: true,
  );
}
