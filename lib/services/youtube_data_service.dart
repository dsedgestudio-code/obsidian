import 'dart:convert';

import 'package:http/http.dart' as http;

import 'settings_service.dart';

/// What the Data API tells us about a video's embed.
class YtEmbed {
  final String videoId;

  /// The `<iframe>` snippet YouTube returns. Kept because it is the API's
  /// actual payload, though the player loads the URL below rather than
  /// injecting raw HTML into a WebView.
  final String embedHtml;

  /// Whether the check actually ran. False means no API key was configured and
  /// we went straight to the embed — which works, just without the
  /// pre-flight.
  final bool verified;

  const YtEmbed({
    required this.videoId,
    required this.embedHtml,
    required this.verified,
  });

  /// The URL loaded in the WebView.
  String get playerUrl =>
      'https://www.youtube.com/embed/$videoId?autoplay=1&playsinline=1&rel=0';
}

/// YouTube Data API v3 — used for exactly one thing: confirming a video is
/// playable and embeddable before the WebView opens.
///
/// Worth being precise about what this buys, because the embed URL is built
/// from the videoId we already hold. The call is not what produces the URL —
/// it is a pre-flight. `videos?part=player` returns an empty `items` array when
/// a video is private, deleted, region-blocked, or has embedding disabled by
/// its owner. Without it those cases all render as a silent black iframe with
/// no explanation; with it they produce a real message.
///
/// It costs 1 quota unit — the cheap tier, same as videos.list. Search, the
/// 100-unit call, is not used at all: Piped does browse and search.
class YoutubeDataService {
  YoutubeDataService._();
  static final YoutubeDataService instance = YoutubeDataService._();

  static const String _host = 'www.googleapis.com';
  static const String _path = '/youtube/v3/videos';

  /// Small cache — reopening the same video should not re-spend quota.
  final Map<String, YtEmbed> _cache = {};

  void clearCache() => _cache.clear();

  Future<YtEmbed> embed(String videoId) async {
    final cached = _cache[videoId];
    if (cached != null) return cached;

    final key = SettingsService.instance.youtubeApiKey;

    // No key configured: proceed unverified rather than blocking playback.
    // The embed itself needs no key, so refusing to play here would break a
    // working path over a missing pre-flight.
    if (key.trim().isEmpty) {
      return _cache[videoId] = YtEmbed(
        videoId: videoId,
        embedHtml: '',
        verified: false,
      );
    }

    final uri = Uri.https(_host, _path, {
      'part': 'player',
      'id': videoId,
      'key': key,
    });

    final res =
        await http.get(uri).timeout(const Duration(seconds: 12));

    if (res.statusCode == 403) {
      final quota = res.body.contains('quota');
      throw YoutubeDataException(quota
          ? 'YouTube daily quota exhausted. Resets at midnight Pacific.'
          : 'YouTube rejected the API key.\n'
              'Check it in Settings, and that YouTube Data API v3 is enabled.');
    }
    if (res.statusCode != 200) {
      throw YoutubeDataException('YouTube returned ${res.statusCode}.');
    }

    final json = jsonDecode(res.body) as Map<String, dynamic>;
    final items = json['items'];

    // An empty items array is the whole point of this call: the id resolved to
    // nothing playable.
    if (items is! List || items.isEmpty) {
      throw YoutubeDataException(
        'This video cannot be played here.\n'
        'It may be private, deleted, region-blocked, or the owner disabled '
        'embedding.',
      );
    }

    final player = (items.first as Map)['player'];
    final html = player is Map ? (player['embedHtml'] ?? '') as String : '';

    return _cache[videoId] = YtEmbed(
      videoId: videoId,
      embedHtml: html,
      verified: true,
    );
  }
}

class YoutubeDataException implements Exception {
  final String message;
  const YoutubeDataException(this.message);
  @override
  String toString() => message;
}
