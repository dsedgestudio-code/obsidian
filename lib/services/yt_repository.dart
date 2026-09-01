import 'dart:async';


import 'package:flutter/foundation.dart';

import '../models/yt_video.dart';
import 'innertube_service.dart';
import 'piped_service.dart';

/// The single door every YouTube screen goes through.
///
/// Piped first with a 3s timeout, Innertube on any failure — the spec's
/// contract, with the failover generalised because testing showed Piped's
/// public network is unreliable enough that a single host would ship broken.
class YtRepository {
  YtRepository._();
  static final YtRepository instance = YtRepository._();

  final Map<String, List<YtVideo>> _feedCache = {};
  final Map<String, Future<List<YtVideo>>> _inFlight = {};

  /// Which backend answered last, surfaced so the UI can be honest about a
  /// degraded state instead of silently pretending everything is fine.
  String? lastSource;

  void clearCache() {
    _feedCache.clear();

  }

  Future<List<YtVideo>> _dedup(
    String key,
    Future<List<YtVideo>> Function() run,
  ) {
    final cached = _feedCache[key];
    if (cached != null) return Future.value(cached);

    final existing = _inFlight[key];
    if (existing != null) return existing;

    // Block body, not an arrow: `() => _inFlight.remove(key)` returns the
    // removed value — this future — and whenComplete awaits whatever its
    // callback returns, so it would wait on itself forever.
    final future = run().whenComplete(() {
      _inFlight.remove(key);
    });
    _inFlight[key] = future;
    return future.then((v) => _feedCache[key] = v);
  }

  Future<List<YtVideo>> _withFallback(
    Future<List<YtVideo>> Function() piped,
    Future<List<YtVideo>> Function() innertube,
  ) async {
    try {
      final r = await piped();
      if (r.isNotEmpty) {
        lastSource = 'piped';
        return r;
      }
      // An empty success is a failure in disguise — fall through rather than
      // showing an empty grid when the other backend would have answered.
    } catch (e) {
      if (kDebugMode) debugPrint('[yt] piped failed: $e');
    }
    final r = await innertube();
    lastSource = 'innertube';
    return r;
  }

  Future<List<YtVideo>> trending({String region = 'US'}) => _dedup(
        'trending:$region',
        () => _withFallback(
          () => PipedService.instance.trending(region: region),
          () => InnertubeService.instance.trending(),
        ),
      );

  Future<List<YtVideo>> search(String query) {
    final q = query.trim();
    if (q.isEmpty) return Future.value(const []);
    return _dedup(
      'search:${q.toLowerCase()}',
      () => _withFallback(
        () => PipedService.instance.search(q),
        () => InnertubeService.instance.search(q),
      ),
    );
  }

  /// Channel pages exist only on Piped. Innertube's browse tree for a channel
  /// is a different shape again, and the spec does not require it, so a failure
  /// here is reported rather than silently degraded.
  Future<YtChannel> channel(String channelId) =>
      PipedService.instance.channel(channelId);
}

/// Stream URL caching and focus-prefetch used to live here. Both are gone with
/// the native playback path: there is no stream URL to cache when playback is
/// an embed, so the 30s TTL, the 3-entry cap and the prefetch-on-focus warmup
/// all had nothing left to do. Piped still serves every browse and search
/// request above.
