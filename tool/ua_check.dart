// Run: dart --enable-asserts tool/ua_check.dart
//
// One check for the UA rewrite, using the real string the TV reported in the
// 2026-09-01 device scan. If this regex ever eats the Chrome version, every
// WebView in the app starts lying about the engine again — which is what put
// a black screen on the TV in the first place.
import '../lib/services/ua_normalise.dart';

void main() {
  const tv =
      'Mozilla/5.0 (Linux; Android 9; SMART_TV Build/PPR1.180610.011; wv) '
      'AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 '
      'Chrome/66.0.3359.158 Safari/537.36';

  final out = normaliseUserAgent(tv);
  assert(!out.contains('wv'), 'wv token survived: $out');
  assert(!out.contains('Build/'), 'Build token survived: $out');
  assert(!out.contains('Version/4.0'), 'stock-browser marker survived: $out');
  assert(out.contains('Chrome/66.0.3359.158'), 'real Chrome version lost: $out');
  assert(out.contains('(Linux; Android 9; SMART_TV)'), 'device block mangled: $out');
  assert(!out.contains('  '), 'double space left behind: $out');

  // A modern phone UA carries none of those tokens and must come back as-is.
  const phone = 'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/151.0.0.0 Safari/537.36';
  assert(normaliseUserAgent(phone) == phone, 'clean UA was modified');

  print('ok: $out');
}
