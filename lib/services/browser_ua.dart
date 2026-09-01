import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'ua_normalise.dart';

/// The user agent we hand to WebViews.
///
/// We used to hardcode `Chrome/120.0.0.0` on both players. The 2026-09-01
/// device scan showed why that was a mistake: the TV's WebView is
/// `com.android.webview` **66.0.3359.158** — Chrome 66, from 2018.
///
/// Sites branch on the UA string. Claiming 120 to an engine that is really 66
/// gets you the modern bundle, written in syntax this engine cannot parse
/// (optional chaining and `??` are Chrome 80+, class fields are 72+). That is
/// a SyntaxError, and a SyntaxError renders as a black screen — which is
/// exactly what the TV showed. Lying upward is strictly worse than telling
/// the truth and being served the compatible bundle.
///
/// So: report the engine's real version, and only drop the tokens that make
/// sites assume "embedded WebView, give it the stripped page".
class BrowserUa {
  BrowserUa._();

  static const MethodChannel _channel = MethodChannel('obsidian/probe');
  static String? _cached;
  static bool _tried = false;

  /// Null means "use the platform default" — never a fabricated string.
  static Future<String?> get() async {
    if (_tried) return _cached;
    _tried = true;
    if (kIsWeb) return null;
    try {
      final raw = await _channel.invokeMethod<String>('userAgent');
      if (raw == null || raw.isEmpty) return null;
      return _cached = normaliseUserAgent(raw);
    } catch (_) {
      // A ROM without WebSettings, or an engine older than this channel
      // method. The platform default is still honest, so fall through to it.
      return null;
    }
  }
}
