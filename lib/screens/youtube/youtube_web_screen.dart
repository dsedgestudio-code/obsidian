import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../../services/browser_ua.dart';

/// The YouTube section: YouTube's own mobile site, kept inside this app.
///
/// It replaced a hand-built browse UI fed by Piped, a volunteer network that
/// loses instances every month. The site needs no third party, and search,
/// channels and comments come with it.
class YoutubeWebScreen extends StatefulWidget {
  /// Null opens the home feed; Movies passes a search for a missing title.
  final String? searchQuery;

  const YoutubeWebScreen({super.key, this.searchQuery});

  @override
  State<YoutubeWebScreen> createState() => _YoutubeWebScreenState();
}

class _YoutubeWebScreenState extends State<YoutubeWebScreen> {
  static const _home = 'https://m.youtube.com/';

  /// Main-frame hosts the section may show. google.com is the sign-in page.
  /// Anything else — and every intent:// or vnd.youtube: link, which is how
  /// the site hands you to the YouTube app — is refused.
  static const _hosts = ['youtube.com', 'youtu.be', 'google.com'];

  /// Ads on YouTube come from the same servers as the video, so there is no
  /// host to block. This instead watches for the player's own "ad-showing"
  /// state and jumps the ad to its end, and hides the feed's promoted cards.
  /// It removes nothing from the player — the mistake the Movies player made.
  // ponytail: class names are YouTube's and will drift; when ads come back,
  // these selectors are the only thing to update.
  static const _adSkip = '''
(function () {
  if (window.__obsidianAds) return;
  window.__obsidianAds = true;
  setInterval(function () {
    var p = document.querySelector('.html5-video-player');
    if (!p || !p.classList.contains('ad-showing')) return;
    var v = p.querySelector('video');
    if (v && isFinite(v.duration) && v.duration > 0) v.currentTime = v.duration;
    var b = document.querySelector(
      '.ytp-skip-ad-button, .ytp-ad-skip-button, .ytp-ad-skip-button-modern');
    if (b) b.click();
  }, 300);
  var s = document.createElement('style');
  s.textContent =
    'ad-slot-renderer, ytm-promoted-sparkles-web-renderer,' +
    'ytm-promoted-video-renderer, ytm-companion-ad-renderer,' +
    'ytm-statement-banner-renderer { display: none !important; }';
  document.documentElement.appendChild(s);
})();
''';

  WebViewController? _controller;
  bool _loading = true;

  /// The video, when the site's fullscreen button is pressed, and the callback
  /// that tells the WebView we have left fullscreen again.
  Widget? _fullscreen;
  VoidCallback? _exitFullscreen;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final ua = await BrowserUa.get();
    if (!mounted) return;

    final c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (req) {
            if (!req.isMainFrame) return NavigationDecision.navigate;
            final uri = Uri.tryParse(req.url);
            final ok =
                uri != null &&
                uri.scheme == 'https' &&
                _hosts.any((h) => uri.host == h || uri.host.endsWith('.$h'));
            return ok ? NavigationDecision.navigate : NavigationDecision.prevent;
          },
          onPageFinished: (_) {
            _controller?.runJavaScript(_adSkip);
            if (mounted) setState(() => _loading = false);
          },
        ),
      );
    if (ua != null) c.setUserAgent(ua);

    final android = c.platform;
    if (android is AndroidWebViewController) {
      // Without this a tapped video waits for a second tap to start.
      android.setMediaPlaybackRequiresUserGesture(false);
      // The site's fullscreen button does nothing unless the app shows the
      // view it hands over.
      android.setCustomWidgetCallbacks(
        onShowCustomWidget: (widget, onHidden) => setState(() {
          _fullscreen = widget;
          _exitFullscreen = onHidden;
        }),
        onHideCustomWidget: () => setState(() {
          _fullscreen = null;
          _exitFullscreen = null;
        }),
      );
    }

    final q = widget.searchQuery;
    c.loadRequest(
      q == null
          ? Uri.parse(_home)
          : Uri.https('m.youtube.com', '/results', {'search_query': q}),
    );
    setState(() => _controller = c);
  }

  /// Back leaves fullscreen, then walks the site's history, then the section.
  Future<void> _back() async {
    if (_fullscreen != null) {
      _exitFullscreen?.call();
      return;
    }
    final c = _controller;
    if (c != null && await c.canGoBack()) {
      await c.goBack();
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    // A WebView left holding a video page keeps playing its audio.
    _controller?.loadRequest(Uri.parse('about:blank'));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            if (_controller != null)
              SafeArea(child: WebViewWidget(controller: _controller!)),
            if (_loading)
              const Center(
                child: CircularProgressIndicator(color: Colors.white54),
              ),
            if (_fullscreen != null) ColoredBox(
              color: Colors.black,
              child: _fullscreen,
            ),
            // Always on screen: the site has no way out of the section, and
            // the system back gesture is hidden in immersive mode. Tap goes
            // back a page, long-press leaves YouTube outright.
            if (_fullscreen == null)
              Positioned(
                left: 10,
                bottom: 10,
                child: SafeArea(
                  child: GestureDetector(
                    onTap: _back,
                    onLongPress: () => Navigator.of(context).pop(),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.arrow_back,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
