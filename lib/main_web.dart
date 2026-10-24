import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:web/web.dart' as web;
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import 'main.dart' as app;
import 'web/browser_webview.dart';
import 'web/title_links.dart';

/// The Obsidian app, in a browser. Build with:
///   flutter build web -t lib/main_web.dart
///
/// This is not a separate site: it runs the app's own main() and screens. The
/// only difference is the WebView underneath, which Android provides and a
/// browser does not — see BrowserWebViewPlatform for what it does instead.
void main() {
  WebViewPlatform.instance = BrowserWebViewPlatform();
  warmUpFilmSources();

  // Real paths (/title/tv/1399), not #/ ones; vercel.json sends every path to
  // the app.
  usePathUrlStrategy();
  TitleLinks.enabled = true;
  TitleLinks.pending = TitleLinks.parse(Uri.base.path);
  // The intro plays once per tab: a refresh, or arriving on a link, goes
  // straight in.
  try {
    final s = web.window.sessionStorage;
    TitleLinks.skipIntro =
        s.getItem('obsidian_intro') != null || TitleLinks.pending != null;
    s.setItem('obsidian_intro', '1');
  } catch (_) {
    TitleLinks.skipIntro = TitleLinks.pending != null;
  }

  app.main();
}
