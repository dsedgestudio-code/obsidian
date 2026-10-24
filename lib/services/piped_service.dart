import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/yt_video.dart';

/// Piped — the primary YouTube backend. No API key, no quota.
///
/// The spec named a single host, `pipedapi.kavin.rocks`. That host is dead
/// (HTTP 525), and of eight instances probed only one served real data —
/// `api.piped.projectsegfau.lt` answers 200 with the literal body
/// "Piped has shutdown". A single hardcoded host would have shipped broken, so
/// this keeps a list, remembers which one last worked, and fails over.
///
/// The public Piped network shrinks and moves constantly. When every instance
/// here is down, callers fall through to Innertube, which is YouTube itself and
/// therefore the more durable of the two.
class PipedService {
  PipedService._();
  static final PipedService instance = PipedService._();

  /// Probed live. Every entry below except the first was returning 301/403/502
  /// or the "Piped has shutdown" body at the time of writing, and they are kept
  /// only because instances come back as often as they go away — the failover
  /// costs one fast timeout each to skip them.
  ///
  /// `pipedapi.kavin.rocks` (the spec's host) is dead and stays last so its
  /// failure never becomes the error the user sees.
  static const List<String> instances = [
    'https://api.piped.private.coffee',
    'https://pipedapi.adminforge.de',
    'https://pipedapi.r4fo.com',
    'https://pipedapi.reallyaweso.me',
    'https://api.piped.projectsegfau.lt',
    'https://pipedapi.kavin.rocks',
  ];

  /// Sticky: once an instance answers, keep using it rather than walking the
  /// list from the top on every call.
  int _current = 0;

  /// Per the spec. Short on purpose — falling through to Innertube quickly
  /// beats waiting on a host that is already gone.
  static const Duration timeout = Duration(seconds: 3);

  String get currentHost => instances[_current];

  /// A body of "Piped has shutdown" arrives with HTTP 200, so status alone is
  /// not enough to decide an instance is healthy.
  static bool _looksDead(String body) {
    if (body.length < 64) {
      final b = body.toLowerCase();
      if (b.contains('shutdown') || b.contains('shut down')) return true;
    }
    return false;
  }

  /// Tries each instance once, starting from the last known good one.
  ///
  /// Error reporting deliberately keeps the FIRST failure, not the last. The
  /// last instance in the list is the deadest one, so reporting its error
  /// produced messages naming `pipedapi.kavin.rocks` — a host that was never
  /// going to work and told the user nothing about why their video failed.
  /// A 500 from the instance that actually serves traffic is the useful signal.
  Future<dynamic> _get(String path) async {
    String? firstError;
    var sawServerError = false;

    for (var attempt = 0; attempt < instances.length; attempt++) {
      final idx = (_current + attempt) % instances.length;
      final host = instances[idx];
      final short = Uri.parse(host).host;
      try {
        final res = await http.get(Uri.parse('$host$path')).timeout(timeout);

        if (res.statusCode == 200 && !_looksDead(res.body)) {
          _current = idx; // stick to whatever answered
          return jsonDecode(res.body);
        }

        // A 5xx from a LIVE instance means the video itself is the problem —
        // that instance simply could not extract it. Worth surfacing above a
        // connection error from a dead host.
        if (res.statusCode >= 500) {
          sawServerError = true;
          firstError ??= '$short could not extract this video '
              '(HTTP ${res.statusCode})';
        } else {
          firstError ??= '$short returned HTTP ${res.statusCode}';
        }
      } catch (e) {
        firstError ??= '$short unreachable';
      }
    }

    // The underlying error is for the log; the viewer gets what it means.
    debugPrint('Piped: $firstError');
    throw PipedException(
      sawServerError
          ? 'This video could not be loaded. Try another, or try again later.'
          : 'YouTube could not be reached right now. Try again in a moment.',
    );
  }

  // ------------------------------------------------------------------ feeds
  Future<List<YtVideo>> trending({String region = 'US'}) async {
    final json = await _get('/trending?region=$region');
    return _parseList(json);
  }

  Future<List<YtVideo>> search(String query) async {
    final json =
        await _get('/search?q=${Uri.encodeQueryComponent(query)}&filter=videos');
    // /search wraps results in {items: [...]}; /trending is a bare array.
    final items = json is Map ? json['items'] : json;
    return _parseList(items);
  }

  Future<YtChannel> channel(String channelId) async {
    final json = await _get('/channel/$channelId') as Map<String, dynamic>;
    return YtChannel(
      channelId: channelId,
      name: (json['name'] ?? '') as String,
      bannerUrl: (json['bannerUrl'] ?? '') as String,
      avatarUrl: (json['avatarUrl'] ?? '') as String,
      subscriberCount: _subs(json['subscriberCount']),
      description: (json['description'] ?? '') as String,
      videos: _parseList(json['relatedStreams']),
    );
  }

  static String _subs(Object? raw) {
    if (raw is! num || raw < 0) return '';
    final n = raw.toInt();
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M subscribers';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K subscribers';
    return '$n subscribers';
  }

  List<YtVideo> _parseList(Object? raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .map(parseVideo)
        .whereType<YtVideo>()
        .toList();
  }

  /// Piped's stream item shape, shared by /trending, /search and relatedStreams.
  static YtVideo? parseVideo(Map<String, dynamic> j) {
    // Playlists and channels appear in the same arrays; only streams have a
    // /watch url. Filtering here keeps every grid video-only.
    final type = j['type'];
    if (type != null && type != 'stream') return null;

    final id = YtVideo.idFromPath(j['url'], prefix: 'v=');
    if (id.isEmpty) return null;

    return YtVideo(
      videoId: id,
      title: (j['title'] ?? '') as String,
      thumbnailUrl: (j['thumbnail'] ?? '') as String,
      channelName: (j['uploaderName'] ?? '') as String,
      channelId:
          YtVideo.idFromPath(j['uploaderUrl'], prefix: '/channel/'),
      viewCount: YtVideo.compactViews(j['views']),
      uploadedDate: (j['uploadedDate'] as String?) ??
          YtVideo.relativeFromMillis(j['uploaded']),
      durationSeconds: ((j['duration'] ?? 0) as num).toInt(),
    );
  }

}

class PipedException implements Exception {
  final String message;
  const PipedException(this.message);
  @override
  String toString() => message;
}

/// Debug helper — prints which instance answered. Never called in release.
void debugPiped(String msg) {
  if (kDebugMode) debugPrint('[piped] $msg');
}
