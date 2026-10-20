import 'dart:js_interop';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import '../screens/youtube/youtube_home_screen.dart';
import '../screens/youtube/youtube_search_screen.dart';

/// The app's WebView, in a browser.
///
/// The app's screens keep calling WebViewController and WebViewWidget exactly
/// as on Android; this plugs in underneath them. A browser page cannot do what
/// the Android WebView does for the app — intercept another site's
/// navigations, inject scripts into it, or show youtube.com or Miruro at all
/// (both send X-Frame-Options: SAMEORIGIN). So each kind of page the app asks
/// for is mapped to the closest thing a browser can actually do:
///
///   film sources  -> ad-free sources in a sandboxed frame (the sandbox is
///                    the browser's version of the app's main-frame fence)
///   youtube.com   -> the app's own built-in YouTube screens
///   html string   -> a srcdoc frame (the YouTube embed host page)
///   anything else -> a plain frame
class BrowserWebViewPlatform extends WebViewPlatform {
  @override
  PlatformWebViewController createPlatformWebViewController(
          PlatformWebViewControllerCreationParams params) =>
      BrowserWebViewController(params);

  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
          PlatformNavigationDelegateCreationParams params) =>
      BrowserNavigationDelegate(params);

  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
          PlatformWebViewWidgetCreationParams params) =>
      BrowserWebViewWidget(params);
}

/// The app's three film sources, by position, and the ad-free source each
/// becomes in a browser. vidsrc refuses to play sandboxed and VidLink fails
/// silently, so neither can be fenced here. Checked 2026-10-19, sandboxed:
/// no ad servers contacted and no pop-ups on click for any of the three.
/// VidCore played every title tried but not Link Click; YapGrid played Link
/// Click too but crashed twice in one headless run; EmbedWave films only.
const _filmHosts = ['vidsrc.to', 'vidlink.pro', 'vidfast.pro'];

/// Each source's base, and its query: autoplay (a film starts without a second
/// click), and on VidCore the audio language — the app's EN/HI chips send
/// ds_lang, which becomes VidCore's `lang`, its dub selector. VidCore also
/// scales quality to the connection (adaptive HLS) by itself; none of the
/// three takes a quality parameter. Parameters per each source's docs,
/// 2026-10-19.
///
/// Order is by measured time to the first playing frame, sandboxed, 2026-10-19
/// (Hope / Inception / GoT S1E1 / Jawan): YapGrid 17.1 / 10.3 / 30.4 / 5.0 s,
/// VidCore 13.2 / 11.9 / 43.3 / 13.1 s. EmbedWave never started without a
/// click, so it is last. The wait is the source resolving a stream on its own
/// servers; nothing on this side can shorten it.
const _adFree = [
  ('https://yapgrid.com/embed', 'autoplay=1'),
  ('https://vidcore.org/embed', 'autoplay=true'),
  ('https://embedwave.cc/embed', 'autoplay=1'),
];

/// vidsrc.to/embed/tv/1399/1/2, vidlink.pro/movie/27205 and the like, as the
/// matching ad-free URL. Null for anything that is not a film source.
String? adFreeFilmUrl(Uri uri) {
  final i = _filmHosts.indexWhere((h) => uri.host == h || uri.host.endsWith('.$h'));
  if (i < 0) return null;
  final p = uri.pathSegments.where((s) => s.isNotEmpty && s != 'embed').toList();
  if (p.length < 2 || (p[0] != 'movie' && p[0] != 'tv')) return null;
  final tail = p[0] == 'tv' && p.length >= 4 ? '/${p[2]}/${p[3]}' : '';
  final (base, query) = _adFree[i];
  final lang = uri.queryParameters['ds_lang'];
  final langParam = base.contains('vidcore') && lang != null && lang.isNotEmpty
      ? '&lang=$lang'
      : '';
  return '$base/${p[0]}/${p[1]}$tail?$query$langParam';
}

bool _isYoutubeSite(Uri uri) =>
    (uri.host == 'youtube.com' || uri.host.endsWith('.youtube.com')) &&
    !uri.path.startsWith('/embed');

sealed class _Page {
  const _Page();
}

class _Blank extends _Page {
  const _Blank();
}

class _Frame extends _Page {
  final String url;
  final String? html;
  final bool sandboxed;
  final int serial;
  const _Frame(this.url, this.serial, {this.html, this.sandboxed = false});
}

class _YouTube extends _Page {
  final String? query;
  const _YouTube(this.query);
}

class BrowserNavigationDelegate extends PlatformNavigationDelegate {
  BrowserNavigationDelegate(super.params) : super.implementation();

  PageEventCallback? onPageFinished;

  @override
  Future<void> setOnPageFinished(PageEventCallback onPageFinished) async =>
      this.onPageFinished = onPageFinished;

  // Navigation requests from inside a frame are invisible to the page that
  // hosts it, so these are accepted and never fire.
  @override
  Future<void> setOnNavigationRequest(NavigationRequestCallback onNavigationRequest) async {}
  @override
  Future<void> setOnPageStarted(PageEventCallback onPageStarted) async {}
  @override
  Future<void> setOnHttpError(HttpResponseErrorCallback onHttpError) async {}
  @override
  Future<void> setOnProgress(ProgressCallback onProgress) async {}
  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback onWebResourceError) async {}
  @override
  Future<void> setOnUrlChange(UrlChangeCallback onUrlChange) async {}
  @override
  Future<void> setOnHttpAuthRequest(HttpAuthRequestCallback onHttpAuthRequest) async {}
  @override
  Future<void> setOnSSlAuthError(SslAuthErrorCallback onSslAuthError) async {}
}

class BrowserWebViewController extends PlatformWebViewController {
  BrowserWebViewController(super.params) : super.implementation();

  final page = ValueNotifier<_Page>(const _Blank());
  BrowserNavigationDelegate? _delegate;
  String? _current;
  int _serial = 0;

  void _finished(String url) => _delegate?.onPageFinished?.call(url);

  void _show(String url) {
    _current = url;
    final uri = Uri.tryParse(url);
    if (uri == null || url == 'about:blank') {
      page.value = const _Blank();
      return;
    }
    if (_isYoutubeSite(uri)) {
      page.value = _YouTube(uri.queryParameters['search_query']);
      // There is no page to wait for; let the screen drop its spinner.
      WidgetsBinding.instance.addPostFrameCallback((_) => _finished(url));
      return;
    }
    final film = adFreeFilmUrl(uri);
    page.value = film != null
        ? _Frame(film, ++_serial, sandboxed: true)
        : _Frame(url, ++_serial);
  }

  @override
  Future<void> loadRequest(LoadRequestParams params) async =>
      _show(params.uri.toString());

  /// The YouTube player's host page declares https://localhost as its origin,
  /// which is right inside the Android WebView (baseUrl). In a browser the
  /// frame's real origin is this site, and the embed checks they match.
  @override
  Future<void> loadHtmlString(String html, {String? baseUrl}) async {
    final origin = web.window.location.origin;
    _current = baseUrl ?? origin;
    page.value = _Frame(_current!, ++_serial,
        html: baseUrl == null ? html : html.replaceAll(baseUrl, origin));
  }

  @override
  Future<void> reload() async {
    if (_current != null) _show(_current!);
  }

  @override
  Future<void> setPlatformNavigationDelegate(
          covariant BrowserNavigationDelegate handler) async =>
      _delegate = handler;

  @override
  Future<String?> currentUrl() async => _current;

  @override
  Future<bool> canGoBack() async => false;
  @override
  Future<bool> canGoForward() async => false;
  @override
  Future<void> goBack() async {}
  @override
  Future<void> goForward() async {}

  // Scripts cannot be run inside another site's page from this one.
  @override
  Future<void> runJavaScript(String javaScript) async {}

  /// Diagnostics asks the WebView for its user agent; in a browser that is
  /// simply the browser's.
  @override
  Future<Object> runJavaScriptReturningResult(String javaScript) async =>
      javaScript.contains('navigator.userAgent')
          ? web.window.navigator.userAgent
          : '';

  @override
  Future<void> setJavaScriptMode(JavaScriptMode javaScriptMode) async {}
  @override
  Future<void> setBackgroundColor(Color color) async {}
  @override
  Future<void> setUserAgent(String? userAgent) async {}
  @override
  Future<void> enableZoom(bool enabled) async {}
  @override
  Future<void> clearCache() async {}
  @override
  Future<void> clearLocalStorage() async {}
}

class BrowserWebViewWidget extends PlatformWebViewWidget {
  BrowserWebViewWidget(super.params) : super.implementation();

  @override
  Widget build(BuildContext context) {
    final c = params.controller as BrowserWebViewController;
    return ValueListenableBuilder<_Page>(
      valueListenable: c.page,
      builder: (context, page, _) => switch (page) {
        _Blank() => const SizedBox.expand(),
        _YouTube(:final query) => query == null
            ? const YoutubeHomeScreen()
            : YoutubeSearchScreen(initialQuery: query),
        _Frame() => _frame(c, page),
      },
    );
  }

  Widget _frame(BrowserWebViewController c, _Frame f) =>
      HtmlElementView.fromTagName(
        key: ValueKey(f.serial),
        tagName: 'iframe',
        onElementCreated: (e) {
          final el = e as web.HTMLIFrameElement;
          // Before src: a sandbox added after navigation starts does not
          // apply. Without allow-popups and allow-top-navigation the frame
          // cannot open a pop-up or replace this page — the browser's own
          // version of the app's main-frame rule (D-008).
          if (f.sandboxed) {
            el.setAttribute('sandbox',
                'allow-scripts allow-same-origin allow-forms allow-presentation');
          }
          el.allow = 'autoplay; fullscreen; encrypted-media; picture-in-picture';
          el.allowFullscreen = true;
          el.referrerPolicy = 'strict-origin-when-cross-origin';
          el.style
            ..border = 'none'
            ..width = '100%'
            ..height = '100%'
            ..backgroundColor = '#000';
          el.addEventListener(
              'load', (web.Event _) { c._finished(f.url); }.toJS);
          if (f.html != null) {
            el.srcdoc = f.html!.toJS;
          } else {
            el.src = f.url;
          }
        },
      );
}
