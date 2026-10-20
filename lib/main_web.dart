import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import 'main.dart' as app;
import 'services/web_hooks.dart';
import 'web/account.dart';
import 'web/account_screen.dart';
import 'web/browser_webview.dart';

/// The Obsidian app, in a browser. Build with:
///   flutter build web -t lib/main_web.dart
///
/// This is not a separate site: it runs the app's own main() and screens.
/// What differs is plugged in underneath: the WebView, which Android provides
/// and a browser does not (BrowserWebViewPlatform), and the website-only
/// account (WebHooks, which the Android app leaves empty).
Future<void> main() async {
  WebViewPlatform.instance = BrowserWebViewPlatform();
  warmUpFilmSources();
  WebHooks.accountScreen = () => const AccountScreen();
  WebHooks.myMediaPlayed = AccountService.instance.recordMyMedia;

  // The app loads My List before its first frame; the account starts after,
  // so merging an account's list into this browser's cannot be overwritten.
  await app.main();
  await AccountService.instance.init();
}
