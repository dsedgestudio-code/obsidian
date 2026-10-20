import 'package:flutter/widgets.dart';

/// An image from a host that sends no CORS headers (YouTube thumbnails,
/// Internet Archive artwork), for the browser build only.
///
/// In a browser, Flutter draws images onto its canvas, and a canvas may only
/// read pixels a host has allowed with CORS. TMDB allows it; YouTube and the
/// Archive do not, so their images came out blank. The fallback strategy shows
/// those as a plain <img> element instead. Android never uses this.
Widget webImage(
  String url, {
  BoxFit fit = BoxFit.cover,
  double? width,
  double? height,
  required Widget error,
}) =>
    Image.network(
      url,
      fit: fit,
      width: width,
      height: height,
      webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
      errorBuilder: (_, __, ___) => error,
    );
