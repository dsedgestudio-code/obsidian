import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../services/browser_ua.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_theme.dart';
import '../../services/settings_service.dart';

class PlayerScreen extends StatefulWidget {
  final int mediaId;
  final String title;
  final bool isTv;

  /// Only meaningful for series. Defaults keep movie call sites unchanged.
  final int season;
  final int episode;

  const PlayerScreen({
    super.key,
    required this.mediaId,
    required this.title,
    required this.isTv,
    this.season = 1,
    this.episode = 1,
  });

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  WebViewController? _controller;
  bool _loading = true;


  // ============================================================
  // MERLIN: YOUR SOURCE URL IS NOW SET IN THE APP, NOT IN CODE.
  // Settings → Playback → Source template. No rebuild, no USB cable.
  // Placeholders substituted here: {id}, {type}, {title}
  //   e.g.  https://your-source.com/embed/{type}/{id}
  // ============================================================
  String? get playbackUrl => SettingsService.instance.playbackUrlFor(
        id: widget.mediaId,
        type: widget.isTv ? 'tv' : 'movie',
        title: widget.title,
        season: widget.season,
        episode: widget.episode,
      );

  bool get _isPlaceholder => playbackUrl == null;

  /// Ad and pop-under networks blocked at the navigation layer.
  ///
  /// Most of these are not ordinary ad networks — popads, popcash, exoclick,
  /// juicyads, adsterra, clickadu, propellerads, yllix, hilltopads and
  /// popunder.ru are pop-under and malvertising networks whose whole product is
  /// hijacking a click into a redirect. Blocking them before the request leaves
  /// the device is what stops a tap on the player becoming a trip to somewhere
  /// unpleasant.
  static const List<String> _blockedHosts = [
    'doubleclick.net',
    'googlesyndication.com',
    'adservice.google.com',
    'advertising.com',
    'outbrain.com',
    'taboola.com',
    'popads.net',
    'popcash.net',
    'trafficjunky.net',
    'exoclick.com',
    'juicyads.com',
    'hilltopads.net',
    'adnxs.com',
    'adsrvr.org',
    'pubmatic.com',
    'rubiconproject.com',
    'openx.net',
    'casalemedia.com',
    'popunder.ru',
    'adsterra.com',
    'yllix.com',
    'clickadu.com',
    'propellerads.com',
  ];

  /// Second layer: strip overlay and pop-up elements served inline, which the
  /// navigation blocklist above never gets to see.
  ///
  /// The first version of this removed the player. Two reasons, both worth
  /// keeping in mind before loosening these selectors again:
  ///
  /// 1. `iframe:not([src*="vidsrc"])` deleted the video itself. Embed hosts
  ///    nest the actual player in an iframe pointing at a SEPARATE CDN domain,
  ///    so the one iframe that mattered was the one that got removed. Iframes
  ///    are no longer touched at all here — ad iframes load from blocked hosts
  ///    and are already dead on arrival.
  ///
  /// 2. `[class*="ad"]` is a substring match, and "ad" appears inside header,
  ///    loading, shadow, padding, download, loaded and thread. It removed
  ///    ordinary page furniture, sometimes including the player's own wrapper.
  ///    The matches below are anchored to real ad-naming conventions instead.
  static const String _adStripJs = '''
(function () {
  var sel = [
    '[class^="ad-"]','[class*=" ad-"]','[class\$="-ad"]','[class*="-ads-"]',
    '[id^="ad-"]','[id\$="-ad"]','[id^="ads"]',
    '.ad','.ads','.advert','.advertisement',
    '[class*="popup"]','[id*="popup"]','[class*="popunder"]',
    '[class*="overlay-ad"]','[id*="banner-ad"]'
  ].join(',');
  document.querySelectorAll(sel).forEach(function (e) { e.remove(); });

  // Full-viewport transparent click-catchers are the pop-under trick: an
  // invisible layer over the player that turns any tap into a redirect.
  // Matched by BEHAVIOUR — covers the screen, very high z-index — rather than
  // by name, and never applied to anything containing the video.
  document.querySelectorAll('div,a,span').forEach(function (e) {
    var s = window.getComputedStyle(e);
    var z = parseInt(s.zIndex, 10);
    if (!z || z < 9999) return;
    var r = e.getBoundingClientRect();
    var big = r.width >= window.innerWidth * 0.8 &&
              r.height >= window.innerHeight * 0.8;
    if (big && !e.querySelector('iframe,video')) e.remove();
  });

  // Neutralise the redirect itself, so anything that survives cannot navigate.
  window.open = function () { return null; };
  document.querySelectorAll('a[target="_blank"]').forEach(function (a) {
    a.removeAttribute('target');
  });
})();
''';

  @override
  void initState() {
    super.initState();
    if (kIsWeb || _isPlaceholder) return;
    _start();
  }

  /// Async only because the user agent comes from the platform now instead of
  /// being invented here. See [BrowserUa]: this WebView is Chrome 66 on the
  /// TV, and claiming to be Chrome 120 got us a bundle it could not parse.
  Future<void> _start() async {
    final ua = await BrowserUa.get();
    if (!mounted) return;

    final c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(AppColors.black)
      ..setNavigationDelegate(
        NavigationDelegate(
          // A blocklist of ad domains cannot win this: the redirect that took
          // you somewhere unknown came from a host that was not on the list of
          // 23, and there will always be another one. The reliable
          // discriminator is not WHICH host, it is WHICH FRAME.
          //
          //   Subframe  → the player, its CDN, its assets. Always allowed.
          //   Main frame → the whole page being replaced. That is the redirect.
          //
          // So the player iframe (on a different CDN domain) still loads, while
          // a pop-under swapping the document out cannot, whatever it is called.
          // The blocklist stays underneath as a second layer for ad subframes.
          onNavigationRequest: (request) {
            final url = request.url.toLowerCase();

            for (final host in _blockedHosts) {
              if (url.contains(host)) return NavigationDecision.prevent;
            }

            if (!request.isMainFrame) return NavigationDecision.navigate;

            // The only main-frame document allowed is the one we asked for.
            final target = Uri.tryParse(playbackUrl ?? '');
            final here = Uri.tryParse(request.url);
            final sameHost = target != null &&
                here != null &&
                here.host.isNotEmpty &&
                (here.host == target.host ||
                    here.host.endsWith('.${target.host}'));

            if (sameHost || url == 'about:blank') {
              return NavigationDecision.navigate;
            }
            return NavigationDecision.prevent;
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
            _strip();
          },
        ),
      );
    if (ua != null) c.setUserAgent(ua);
    c.loadRequest(Uri.parse(playbackUrl!));
    setState(() => _controller = c);
  }

  /// Ads inject after the page settles, so stripping once at onPageFinished
  /// misses whatever arrives a second later. Three passes covers the usual
  /// window without leaving a timer running for the whole session.
  void _strip() {
    _controller?.runJavaScript(_adStripJs);
    for (final ms in const [1200, 3000]) {
      Future.delayed(Duration(milliseconds: ms), () {
        if (mounted) _controller?.runJavaScript(_adStripJs);
      });
    }
  }

  /// Recovery. If the page ends up in a state the strip cannot fix, reloading
  /// beats backing out and re-entering — which is the loop you were stuck in.
  void _reload() {
    final url = playbackUrl;
    if (url == null) return;
    setState(() => _loading = true);
    _controller?.loadRequest(Uri.parse(url));
  }

  @override
  void dispose() {
    // Tear the WebView down on the way out. Leaving a video page warm behind the
    // UI is the fastest way to get killed by the low-memory killer on this TV.
    _controller?.loadRequest(Uri.parse('about:blank'));
    _controller = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.black,
      body: Stack(
        children: [
          if (_controller != null)
            WebViewWidget(controller: _controller!)
          else
            _placeholderNotice(),
          if (_controller != null && _loading)
            const Center(child: CircularProgressIndicator(color: AppColors.red)),
          Positioned(
            top: 8,
            left: 8,
            right: 8,
            child: SafeArea(
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back, color: AppColors.white),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const Spacer(),
                  if (_controller != null)
                    IconButton(
                      tooltip: 'Reload',
                      icon: const Icon(Icons.refresh_rounded,
                          color: AppColors.white),
                      onPressed: _reload,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Two different failures used to print the same sentence, which made a
  /// configured source look unconfigured.
  ///
  /// `webview_flutter` has NO web implementation — there is no WebViewController
  /// in a browser at all — so `flutter run -d chrome` can never play this,
  /// source or not. Saying "no source configured" there was simply wrong. Now
  /// each case says what is actually true, and both show the resolved URL so a
  /// bad template is visible rather than guessed at.
  Widget _placeholderNotice() {
    final url = playbackUrl;
    final configured = url != null;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(30),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              configured ? Icons.desktop_access_disabled_rounded
                  : Icons.play_circle_outline,
              size: 48,
              color: AppColors.red,
            ),
            const SizedBox(height: 16),
            Text(widget.title,
                textAlign: TextAlign.center,
                style: AppText.heading(size: 19, weight: 600)),
            const SizedBox(height: 12),
            Text(
              configured
                  ? 'Your source IS set — this is the browser.\n'
                      'webview_flutter has no web implementation, so playback '
                      'only works in the Android build.\n'
                      'Install the APK on the TV to test it.'
                  : 'No playback source configured.\n'
                      'Settings → Playback → Source template.',
              textAlign: TextAlign.center,
              style: AppText.body(size: 12, height: 1.7),
            ),

            // If you set a template and it is gone, this is almost always why.
            // On web, shared_preferences is localStorage, which is scoped per
            // ORIGIN — and `flutter run -d chrome` picks a new random port each
            // run, so every restart is a different origin with empty storage.
            if (!configured && kIsWeb) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surface45.withValues(alpha: 0.20),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Did you already set one?\n'
                  'Settings are stored in localStorage, which is scoped to the '
                  'port. flutter run picks a new port every launch, so each '
                  'restart starts empty.\n\n'
                  'Fix: run with --web-port=8080, or set '
                  'defaultSourceTemplate in api_constants.dart so it survives '
                  'regardless.',
                  textAlign: TextAlign.center,
                  style: AppText.body(size: 11, height: 1.6),
                ),
              ),
            ],
            const SizedBox(height: 18),

            // The resolved URL, so a template that substituted wrong is
            // obvious on sight instead of failing silently later.
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(8),
                border:
                    Border.all(color: AppColors.white.withValues(alpha: 0.08)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('RESOLVED URL',
                      style: AppText.body(
                          size: 9,
                          weight: 700,
                          letterSpacing: 1.5,
                          color: AppColors.red)),
                  const SizedBox(height: 6),
                  SelectableText(
                    url ?? '— template is empty —',
                    style: AppText.body(
                        size: 11, height: 1.5, color: AppColors.white),
                  ),
                  const SizedBox(height: 10),
                  Text('TEMPLATE',
                      style: AppText.body(
                          size: 9,
                          weight: 700,
                          letterSpacing: 1.5,
                          color: AppColors.red)),
                  const SizedBox(height: 6),
                  SelectableText(
                    SettingsService.instance.sourceTemplate.isEmpty
                        ? '— not set —'
                        : SettingsService.instance.sourceTemplate,
                    style: AppText.body(size: 11, height: 1.5),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '${widget.isTv ? 'tv' : 'movie'} · id ${widget.mediaId}',
              style: AppText.body(size: 10, color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
