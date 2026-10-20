import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import 'main.dart' as app;
import 'web/browser_webview.dart';

/// The Obsidian app, in a browser. Build with:
///   flutter build web -t lib/main_web.dart
///
/// This is not a separate site: it runs the app's own main() and screens. The
/// only difference is the WebView underneath, which Android provides and a
/// browser does not — see BrowserWebViewPlatform for what it does instead.
void main() {
  WebViewPlatform.instance = BrowserWebViewPlatform();
  warmUpFilmSources();
  app.main();
}
