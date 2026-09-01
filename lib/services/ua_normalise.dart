/// Pure string work, deliberately in its own file with no Flutter imports so
/// `tool/ua_check.dart` can run it under plain `dart` without a device.
///
/// Strips the three tokens that make sites serve a cut-down or legacy page,
/// and nothing else — the Chrome version must survive untouched. See
/// [BrowserUa] in browser_ua.dart for why lying about that version is worse
/// than reporting it honestly.
///
///   `; wv`        marks an embedded WebView rather than a browser
///   `Version/4.0` is the old Android stock-browser marker
///   `Build/...`   leaks the firmware fingerprint; no real Chrome sends it
String normaliseUserAgent(String ua) => ua
    .replaceAll(RegExp(r';\s*wv\b'), '')
    .replaceAll(RegExp(r'\s*Build/[^)\s;]+'), '')
    .replaceAll(RegExp(r'\bVersion/[\d.]+\s*'), '')
    .replaceAll(RegExp(r'\s{2,}'), ' ')
    .replaceAll(' )', ')')
    .trim();
