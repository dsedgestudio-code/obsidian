import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../services/browser_ua.dart';

import '../../constants/yt_theme.dart';
import '../../models/yt_video.dart';
import '../../services/youtube_data_service.dart';
import '../../widgets/youtube/yt_chrome.dart';

/// Playback via YouTube's own embed, in a full-screen WebView.
///
/// The route here was settled by testing rather than preference: direct stream
/// extraction is no longer available from any public source. Piped's /streams
/// answers for roughly one video in three, YouTube's own player endpoint returns
/// no streamingData for WEB and TVHTML5 and 400s for ANDROID and IOS, and all
/// eleven Invidious instances probed refused — one literally replying
/// "Endpoint disabled". The embed is the supported path, needs no extraction,
/// and cannot be gated the same way.
///
/// Piped still supplies every piece of browse and search data; it is only
/// playback that comes from here.
class YoutubePlayerScreen extends StatefulWidget {
  final YtVideo video;

  const YoutubePlayerScreen({super.key, required this.video});

  @override
  State<YoutubePlayerScreen> createState() => _YoutubePlayerScreenState();
}

class _YoutubePlayerScreenState extends State<YoutubePlayerScreen> {
  WebViewController? _controller;
  String? _error;
  bool _loading = true;
  bool _chromeVisible = true;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _start();
  }

  Future<void> _start() async {
    setState(() {
      _error = null;
      _loading = true;
    });

    try {
      // Pre-flight: catches private, deleted, region-blocked and
      // embedding-disabled videos with a real message instead of a black frame.
      final info = await YoutubeDataService.instance.embed(widget.video.videoId);
      if (!mounted) return;

      if (kIsWeb) {
        // webview_flutter has no web implementation at all, so the browser can
        // never play this. Say so plainly rather than showing an empty player.
        setState(() {
          _loading = false;
          _error = 'Playback needs the Android build — there is no WebView in '
              'the browser.\n\nRun the APK on the TV to watch.';
        });
        return;
      }

      // The UA is now the platform's own, minus the tokens that get an embed
      // downgraded. It used to claim Chrome 120 while the TV runs Chrome 66 —
      // see [BrowserUa]; YouTube's modern bundle will not parse on 66.
      final ua = await BrowserUa.get();
      if (!mounted) return;

      final c = WebViewController()
        ..setJavaScriptMode(JavaScriptMode.unrestricted)
        ..setBackgroundColor(Colors.black)
        ..setNavigationDelegate(
          NavigationDelegate(
            onPageFinished: (_) {
              if (mounted) setState(() => _loading = false);
              _scheduleHide();
            },
            onWebResourceError: (e) {
              // Only a failed PAGE is fatal. The host page claims the origin
              // https://localhost, so the WebView asks it for a favicon,
              // nothing is listening, and that refused sub-request used to
              // replace a working player with "Couldn't load videos".
              if (e.isForMainFrame != true) return;
              if (mounted) {
                setState(() {
                  _loading = false;
                  _error = 'The embed failed to load.\n${e.description}';
                });
              }
            },
            // Keep the user inside the player: the embed links out to
            // youtube.com on the title and the watermark, and following one
            // would strand them in the full site inside our WebView.
            //
            // The allowlist must include the HOST PAGE's own base origin
            // (https://www.youtube.com, with no /embed/ in it) or this blocks
            // the very document it is trying to render.
            // Subframes carry the player itself and must load freely. Only a
            // MAIN-frame navigation means the page is being replaced, and the
            // only main-frame load we ever want is our own host document.
            onNavigationRequest: (req) {
              if (!req.isMainFrame) return NavigationDecision.navigate;
              final url = req.url;
              if (url.startsWith(_origin) || url == 'about:blank') {
                return NavigationDecision.navigate;
              }
              return NavigationDecision.prevent;
            },
          ),
        );
      if (ua != null) c.setUserAgent(ua);

      // NOT loadRequest(embedUrl).
      //
      // Navigating a WebView straight to /embed/{id} is a TOP-LEVEL load, so
      // there is no host page and no Referer — and YouTube tightened embed
      // referrer enforcement in late 2025, answering that with
      // "Error 153: Video player configuration error".
      //
      // Serving a tiny host page with baseUrl set to a real https origin
      // gives the iframe the referrer YouTube requires, and referrerpolicy
      // makes it explicit. This is what an embed on a normal website looks
      // like, which is the only shape YouTube accepts.
      c.loadHtmlString(_hostPage(info.playerUrl), baseUrl: _origin);

      setState(() => _controller = c);
    } catch (e) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = '$e';
        });
      }
    }
  }

  /// The origin the host page claims, and the origin the iframe declares.
  ///
  /// These MUST match, and must not be youtube.com. Using youtube.com as the
  /// baseUrl told YouTube the embed was hosted on YouTube itself — nonsense,
  /// and it answered "Error 152". A neutral third-party origin, declared
  /// identically in both places, is the shape a real embed has.
  static const String _origin = 'https://localhost';

  /// The host page the embed lives in.
  ///
  /// Black, zero chrome, iframe filling the viewport exactly — letterboxing is
  /// left to YouTube, which knows the video's real aspect ratio. The meta
  /// referrer and referrerpolicy attribute are the load-bearing parts: they are
  /// what stop Error 153.
  static String _hostPage(String embedUrl) => '''
<!DOCTYPE html>
<html>
<head>
<meta name="viewport" content="width=device-width, initial-scale=1, user-scalable=no">
<meta name="referrer" content="strict-origin-when-cross-origin">
<style>
  html,body{margin:0;padding:0;height:100%;background:#000;overflow:hidden}
  iframe{border:0;width:100%;height:100%;display:block}
</style>
</head>
<body>
<iframe src="$embedUrl&enablejsapi=1&origin=$_origin&widget_referrer=$_origin"
        referrerpolicy="strict-origin-when-cross-origin"
        allow="autoplay; encrypted-media; picture-in-picture"
        allowfullscreen></iframe>
</body>
</html>
''';

  @override
  void dispose() {
    _hideTimer?.cancel();
    // Same rule as everywhere else on this hardware: a WebView holding a video
    // page is the fastest way to get the whole app killed for memory.
    _controller?.loadRequest(Uri.parse('about:blank'));
    _controller = null;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    super.dispose();
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _chromeVisible = false);
    });
  }

  void _wake() {
    if (!_chromeVisible) setState(() => _chromeVisible = true);
    _scheduleHide();
  }

  /// Transport keys belong to the embed's own player, so this handles only what
  /// the embed cannot: revealing our chrome and leaving the screen. Forwarding
  /// arrows into the iframe would fight YouTube's own key handling.
  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowUp:
        _wake();
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowDown:
        _hideTimer?.cancel();
        setState(() => _chromeVisible = false);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.escape:
      case LogicalKeyboardKey.goBack:
        Navigator.of(context).maybePop();
        return KeyEventResult.handled;
      default:
        _wake();
        return KeyEventResult.ignored;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ytScale(MediaQuery.sizeOf(context).width);

    return Scaffold(
      backgroundColor: Colors.black,
      body: Focus(
        autofocus: true,
        onKeyEvent: _onKey,
        child: GestureDetector(
          onTap: _wake,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (_controller != null && _error == null)
                WebViewWidget(controller: _controller!),
              if (_error != null)
                YtErrorState(message: _error!, onRetry: _start),
              // Shimmer, not a spinner — the wait reads as the video arriving.
              if (_loading && _error == null) const _PlayerLoading(),
              // The back button never hides. A tap lands on the WebView, not
              // on this GestureDetector, so on a touch screen nothing could
              // bring a hidden bar back and there was no way out.
              if (_error == null) _chrome(s),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chrome(double s) {
    return IgnorePointer(
      // Only the top strip should intercept taps; the rest must reach the
      // embed's own controls underneath.
      ignoring: false,
      child: Column(
        children: [
          DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xCC000000), Color(0x00000000)],
              ),
            ),
            child: SafeArea(
              bottom: false,
              child: Row(
                children: [
                  YtIconButton(
                    icon: Icons.arrow_back,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  // Only the title fades: it sits on top of the embed's own.
                  Expanded(
                    child: _chromeVisible
                        ? Text(
                            widget.video.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: YtText.title(s).copyWith(fontSize: 15 * s),
                          )
                        : const SizedBox(),
                  ),
                  SizedBox(width: 12 * s),
                ],
              ),
            ),
          ),
          const Spacer(),
        ],
      ),
    );
  }
}

class _PlayerLoading extends StatelessWidget {
  const _PlayerLoading();

  @override
  Widget build(BuildContext context) {
    final s = ytScale(MediaQuery.sizeOf(context).width);
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 260 * s,
              height: 146 * s,
              child: const YtCardSkeleton(count: 1),
            ),
            SizedBox(height: 18 * s),
            Text('Loading player…', style: YtText.meta(s)),
          ],
        ),
      ),
    );
  }
}
