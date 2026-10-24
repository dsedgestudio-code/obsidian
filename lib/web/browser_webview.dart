import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:pointer_interceptor/pointer_interceptor.dart';
import 'package:web/web.dart' as web;
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import '../constants/app_colors.dart';
import '../constants/app_theme.dart';
import '../screens/youtube/youtube_home_screen.dart';
import '../screens/youtube/youtube_search_screen.dart';
import '../services/watch_history_service.dart';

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

/// The app's three film sources, by position (Source 1/2/3), and what each
/// becomes in a browser. vidsrc refuses to play sandboxed and VidLink fails
/// silently, so neither can be fenced here; these three play sandboxed with
/// no ad servers contacted and no pop-ups on click (checked 2026-10-19).
///
/// YapGrid is first: the owner's choice on 2026-10-23, for its player's
/// look, knowing it streamed at 480p where VidCore reached 1080p (measured
/// the same day). VidCore is second: it takes a start time (Continue
/// Watching resumes there) and an audio language. Until October 2026 its player also posted
/// VIDEO_PROGRESS every second, which let the app switch source by itself;
/// on 2026-10-23 it posted nothing at all, playing or not (checked with
/// clicks, sandboxed and not). A source that is silent while it plays cannot
/// be told apart from one that is down, so the app now OFFERS the next
/// source after [_offerAfter] instead of switching, and any message VidCore
/// does send counts as playing; the offer goes back to YapGrid. EmbedWave,
/// which never starts without a click, is last.
///
/// Query: autoplay, and on VidCore `lang` — the app's EN/HI chips send
/// ds_lang, which becomes VidCore's audio-language (dub) selector. None of
/// the three takes a quality parameter; VidCore adapts quality itself.
const _filmHosts = ['vidsrc.to', 'vidlink.pro', 'vidfast.pro'];
const _sources = [
  ('YapGrid', 'https://yapgrid.com/embed', 'autoplay=1'),
  ('VidCore', '', 'autoplay=true'), // base resolved at run time, see below
  ('EmbedWave', 'https://embedwave.cc/embed', 'autoplay=1'),
];

/// VidCore's position in [_sources], and where its "Not playing?" offer goes.
const _vidcoreAt = 1;
const _offerTo = 0;

/// How long VidCore gets before the app offers the next source. Measured
/// starts ran 12–43 s, so most films are playing by then and the offer is
/// rarely seen; it hides itself after [_offerFor].
const _offerAfter = Duration(seconds: 30);
const _offerFor = Duration(seconds: 15);

/// VidCore's real player lives on another host behind vidcore.org's wrapper,
/// and only the real one posts messages. website/api/vidcore.js reads the
/// host from the wrapper so a move on their side is followed. Asked once per
/// visit; null means use the wrapper (it still plays, just without the signal).
Future<String?>? _vidcoreBase;
Future<String?> _vidcore() => _vidcoreBase ??= http
    .get(Uri(path: '/api/vidcore'))
    .timeout(const Duration(seconds: 6))
    .then((r) => r.statusCode == 200
        ? (jsonDecode(r.body) as Map)['base'] as String?
        : null)
    .catchError((_) => null);

/// Called at start-up so the lookup is done before anyone presses Play.
void warmUpFilmSources() => _vidcore();

/// A film or episode, independent of which source plays it.
class _Film {
  final String type, id, tail, lang;
  const _Film(this.type, this.id, this.tail, this.lang);

  /// From the tail, "/2/5" for a series. Null for a film.
  int? get season => tail.isEmpty ? null : int.tryParse(tail.split('/')[1]);
  int? get episode => tail.isEmpty ? null : int.tryParse(tail.split('/')[2]);

  /// The same film at the app's own source [i] (Source 1/2/3), as a URL the
  /// player screen recognises.
  String appUrl(int i) => 'https://${_filmHosts[i]}/$type/$id$tail';
}

/// vidsrc.to/embed/tv/1399/1/2, vidlink.pro/movie/27205 and the like: which
/// source position the app meant, and what to play. Null for anything else.
(int, _Film)? _parseFilm(Uri uri) {
  final i = _filmHosts.indexWhere((h) => uri.host == h || uri.host.endsWith('.$h'));
  if (i < 0) return null;
  final p = uri.pathSegments.where((s) => s.isNotEmpty && s != 'embed').toList();
  if (p.length < 2 || (p[0] != 'movie' && p[0] != 'tv')) return null;
  final tail = p[0] == 'tv' && p.length >= 4 ? '/${p[2]}/${p[3]}' : '';
  return (i, _Film(p[0], p[1], tail, uri.queryParameters['ds_lang'] ?? ''));
}

/// [startAt] is VidCore's documented start time, in seconds: Continue
/// Watching resumes where the viewer left off.
String _urlFor(int i, _Film f, {String? vidcoreBase, int? startAt}) {
  final (_, base, query) = _sources[i];
  final b = i == _vidcoreAt ? (vidcoreBase ?? 'https://vidcore.org/embed') : base;
  final lang = i == _vidcoreAt && f.lang.isNotEmpty ? '&lang=${f.lang}' : '';
  final at = i == _vidcoreAt && startAt != null ? '&startAt=$startAt' : '';
  return '$b/${f.type}/${f.id}${f.tail}?$query$lang$at';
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
  UrlChangeCallback? onUrlChange;

  @override
  Future<void> setOnPageFinished(PageEventCallback onPageFinished) async =>
      this.onPageFinished = onPageFinished;

  /// Fired when the app moved to another source by itself, with that
  /// source's URL, so the player screen's Source chip stays true.
  @override
  Future<void> setOnUrlChange(UrlChangeCallback onUrlChange) async =>
      this.onUrlChange = onUrlChange;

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
  Future<void> setOnHttpAuthRequest(HttpAuthRequestCallback onHttpAuthRequest) async {}
  @override
  Future<void> setOnSSlAuthError(SslAuthErrorCallback onSslAuthError) async {}
}

class BrowserWebViewController extends PlatformWebViewController {
  BrowserWebViewController(super.params) : super.implementation() {
    _listenForPlayers();
  }

  final page = ValueNotifier<_Page>(const _Blank());

  /// A line shown over the player, such as which source is now playing.
  final notice = ValueNotifier<String?>(null);

  /// True while the player offers the next source.
  final offer = ValueNotifier<bool>(false);

  BrowserNavigationDelegate? _delegate;
  String? _current;
  int _serial = 0;

  /// The VidCore film on screen and the origin its reports come from; the
  /// deadline runs until the first report.
  _Film? _watching;
  String? _watchOrigin;
  Timer? _deadline;
  Timer? _noticeTimer;

  /// One page-wide listener; messages go to whichever player is watching.
  static BrowserWebViewController? _active;
  static bool _listening = false;
  static void _listenForPlayers() {
    if (_listening) return;
    _listening = true;
    web.window.addEventListener(
      'message',
      (web.MessageEvent e) {
        final c = _active;
        if (c == null || c._watchOrigin == null || e.origin != c._watchOrigin) return;
        final data = e.data.dartify();
        // Any message from the player means it is alive. The type is read
        // from both shapes VidCore has used: {type: ...} and a bare string.
        c._alive();
        final type = data is String
            ? data
            : data is Map
                ? '${data['type'] ?? data['event']}'
                : null;
        if (type == 'VIDEO_PROGRESS' && data is Map) {
          c._progress(data['payload']);
        } else if (type == 'vidcore:ended') {
          c._ended();
        }
      }.toJS,
    );
  }

  void _finished(String url) => _delegate?.onPageFinished?.call(url);

  void _stopWatching() {
    _deadline?.cancel();
    _offerTimer?.cancel();
    offer.value = false;
    _watching = null;
    _watchOrigin = null;
  }

  Timer? _offerTimer;

  void _alive() {
    _deadline?.cancel();
    _offerTimer?.cancel();
    offer.value = false;
  }

  void _offer() {
    offer.value = true;
    _offerTimer?.cancel();
    _offerTimer = Timer(_offerFor, () => offer.value = false);
  }

  /// The film played to the end.
  void _ended() {
    final f = _watching;
    final id = int.tryParse(f?.id ?? '');
    if (f == null || id == null) return;
    WatchHistoryService.instance
        .finished(f.type, id, season: f.season, episode: f.episode);
  }

  /// A report from VidCore: it is playing, so the deadline is off, and where
  /// it is goes to Continue Watching. Season and episode come from the
  /// report, because VidCore's own picker can change them mid-session.
  void _progress(Object? payload) {
    final f = _watching;
    final id = int.tryParse(f?.id ?? '');
    if (f == null || id == null || payload is! Map) return;
    if ('${payload['tmdbId']}' != f.id) return;
    final t = payload['currentTime'], d = payload['duration'];
    if (t is! num || d is! num) return;
    final s = payload['season'], ep = payload['episode'];
    WatchHistoryService.instance.progress(
      f.type,
      id,
      season: s is num ? s.toInt() : f.season,
      episode: ep is num ? ep.toInt() : f.episode,
      seconds: t.toDouble(),
      duration: d.toDouble(),
    );
  }

  /// The viewer took the offer: play the same film on [_offerTo].
  void _switchToNext() {
    final film = _watching;
    _stopWatching();
    if (film == null) return;
    _say('Switched to Source ${_offerTo + 1}');
    _current = film.appUrl(_offerTo);
    page.value = _Frame(_urlFor(_offerTo, film), ++_serial, sandboxed: true);
    _delegate?.onUrlChange?.call(UrlChange(url: _current));
  }

  void _say(String text) {
    notice.value = text;
    _noticeTimer?.cancel();
    _noticeTimer = Timer(const Duration(seconds: 6), () => notice.value = null);
  }

  Future<void> _show(String url) async {
    _current = url;
    _stopWatching();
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
    final film = _parseFilm(uri);
    if (film == null) {
      page.value = _Frame(url, ++_serial);
      return;
    }
    final (i, f) = film;
    final base = i == _vidcoreAt ? await _vidcore() : null;
    if (_current != url) return; // superseded while resolving
    final id = int.tryParse(f.id);
    final target = _urlFor(i, f,
        vidcoreBase: base,
        startAt: id == null
            ? null
            : WatchHistoryService.instance.resumeAt(f.type, id,
                season: f.season, episode: f.episode));
    if (i == _vidcoreAt && base != null) {
      _active = this;
      _watching = f;
      _watchOrigin = Uri.parse(base).origin;
      _deadline = Timer(_offerAfter, _offer);
    }
    page.value = _Frame(target, ++_serial, sandboxed: true);
  }

  @override
  Future<void> loadRequest(LoadRequestParams params) =>
      _show(params.uri.toString());

  /// The YouTube player's host page declares https://localhost as its origin,
  /// which is right inside the Android WebView (baseUrl). In a browser the
  /// frame's real origin is this site, and the embed checks they match.
  @override
  Future<void> loadHtmlString(String html, {String? baseUrl}) async {
    _stopWatching();
    final origin = web.window.location.origin;
    _current = baseUrl ?? origin;
    page.value = _Frame(_current!, ++_serial,
        html: baseUrl == null ? html : html.replaceAll(baseUrl, origin));
  }

  @override
  Future<void> reload() async {
    if (_current != null) await _show(_current!);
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
        _Frame() => Stack(
            fit: StackFit.expand,
            children: [
              _frame(c, page),
              _notice(c),
              _offer(c),
            ],
          ),
      },
    );
  }

  /// Says so when the app switched source by itself, so the change of player
  /// is not a mystery. Display only; it never takes a click.
  Widget _notice(BrowserWebViewController c) => ValueListenableBuilder<String?>(
        valueListenable: c.notice,
        builder: (context, text, _) => text == null
            ? const SizedBox.shrink()
            : Positioned(
                left: 0,
                right: 0,
                // Under the app's top bar: the players keep their own
                // controls along the bottom.
                top: 72,
                child: IgnorePointer(
                  child: Center(
                    child: Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                      decoration: BoxDecoration(
                        color: const Color(0xD9000000),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color: AppColors.red.withValues(alpha: 0.55)),
                      ),
                      child: Text(text,
                          style: AppText.body(
                              size: 12.5, weight: 600, color: AppColors.white)),
                    ),
                  ),
                ),
              ),
      );

  /// "Not playing?" with one tap to the next source. It sits over the
  /// frame, so it needs PointerInterceptor to get the click, not the player.
  Widget _offer(BrowserWebViewController c) => ValueListenableBuilder<bool>(
        valueListenable: c.offer,
        builder: (context, on, _) => !on
            ? const SizedBox.shrink()
            : Positioned(
                left: 0,
                right: 0,
                top: 72,
                child: Center(
                  child: PointerInterceptor(
                    child: GestureDetector(
                      onTap: c._switchToNext,
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 18, vertical: 10),
                          decoration: BoxDecoration(
                            color: const Color(0xD9000000),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: AppColors.red),
                          ),
                          child: Text.rich(
                            TextSpan(children: [
                              const TextSpan(text: 'Not playing?   '),
                              TextSpan(
                                text: 'Switch to Source ${_offerTo + 1}  →',
                                style: AppText.body(
                                    size: 12.5,
                                    weight: 700,
                                    color: AppColors.red),
                              ),
                            ]),
                            style: AppText.body(
                                size: 12.5,
                                weight: 600,
                                color: AppColors.white),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
      );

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
