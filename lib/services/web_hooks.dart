import 'package:flutter/widgets.dart';

/// Where the browser build plugs into the app's own screens.
///
/// lib/main_web.dart fills these in; the Android app leaves every one null,
/// so its screens behave exactly as before and never import browser code.
class WebHooks {
  const WebHooks._();

  /// The account screen. When set, the launcher shows an Account button.
  static Widget Function()? accountScreen;

  /// A file from this device started playing in My Media (name only).
  static void Function(String name)? myMediaPlayed;
}
