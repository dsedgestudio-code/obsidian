import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import '../models/yt_video.dart';

/// Innertube — YouTube's own internal API, used as the fallback.
///
/// In testing this was the more reliable of the two backends: Piped's public
/// network is shrinking and its /streams endpoint succeeded for roughly one
/// video in three, while Innertube answered every search in ~1.6s. It is the
/// fallback per spec, but treat it as the durable half.
///
/// Responses are deeply nested renderer trees with no schema guarantees, so
/// every read below goes through a null-safe walker rather than a chain of
/// casts. A shape change should yield fewer results, never a crash.
class InnertubeService {
  InnertubeService._();
  static final InnertubeService instance = InnertubeService._();

  static const String _base = 'https://www.youtube.com/youtubei/v1';

  /// The long-published public web key. Not a secret and not rate-limited per
  /// user — it identifies the client, not the caller.
  static const String _key = 'AIzaSyAO_FJ2SlqU8Q4STEHLGCilw_Y9_11qcW8';

  static const Map<String, dynamic> _context = {
    'context': {
      'client': {
        'clientName': 'WEB',
        'clientVersion': '2.20240101.00.00',
      },
    },
  };

  Future<Map<String, dynamic>> _post(
    String endpoint,
    Map<String, dynamic> body,
  ) async {
    // A browser may not call youtube.com directly (CORS), so the web build
    // goes through website/api/innertube.js, which forwards the same request.
    final res = await http
        .post(
          Uri.parse(kIsWeb
              ? '/api/innertube?endpoint=$endpoint'
              : '$_base/$endpoint?key=$_key'),
          headers: const {'Content-Type': 'application/json'},
          body: jsonEncode({..._context, ...body}),
        )
        .timeout(const Duration(seconds: 12));
    if (res.statusCode != 200) {
      throw const InnertubeException(
          'YouTube is not answering right now. Try again in a moment.');
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<List<YtVideo>> search(String query) async {
    final data = await _post('search', {'query': query});
    final sections = _walk(data, const [
      'contents',
      'twoColumnSearchResultsRenderer',
      'primaryContents',
      'sectionListRenderer',
      'contents',
    ]);
    return _collectVideos(sections);
  }

  /// Innertube's "trending" lives on the browse endpoint under a feed id.
  Future<List<YtVideo>> trending() async {
    final data = await _post('browse', {'browseId': 'FEwhat_to_watch'});
    return _collectVideos(data);
  }

  // ------------------------------------------------------------- traversal
  /// Null-safe path walk. Any missing or wrongly-typed link returns null
  /// instead of throwing, which is the only sane way to read a renderer tree.
  static Object? _walk(Object? node, List<String> path) {
    Object? cur = node;
    for (final key in path) {
      if (cur is Map && cur.containsKey(key)) {
        cur = cur[key];
      } else {
        return null;
      }
    }
    return cur;
  }

  /// Recursively finds every videoRenderer anywhere in the tree.
  ///
  /// Walking the documented path exactly is brittle — YouTube moves renderers
  /// between shelf types constantly, and one reshuffle would empty the screen.
  /// Collecting by key survives that.
  static List<YtVideo> _collectVideos(Object? node) {
    final out = <YtVideo>[];
    final seen = <String>{};

    void visit(Object? n, int depth) {
      if (depth > 24) return; // renderer trees are deep but not unbounded
      if (n is List) {
        for (final e in n) {
          visit(e, depth + 1);
        }
        return;
      }
      if (n is! Map) return;

      final vr = n['videoRenderer'];
      if (vr is Map) {
        final v = _parseVideoRenderer(vr.cast<String, dynamic>());
        if (v != null && seen.add(v.videoId)) out.add(v);
      }

      for (final value in n.values) {
        visit(value, depth + 1);
      }
    }

    visit(node, 0);
    return out;
  }

  /// Text in Innertube is either {simpleText} or {runs:[{text}]}.
  static String _text(Object? node) {
    if (node is! Map) return '';
    final simple = node['simpleText'];
    if (simple is String) return simple;
    final runs = node['runs'];
    if (runs is List) {
      return runs
          .whereType<Map>()
          .map((r) => (r['text'] ?? '').toString())
          .join();
    }
    return '';
  }

  /// Picks the largest thumbnail offered.
  static String _thumb(Object? node) {
    final list = _walk(node, const ['thumbnails']);
    if (list is! List || list.isEmpty) return '';
    Map? best;
    var bestW = -1;
    for (final t in list.whereType<Map>()) {
      final w = (t['width'] ?? 0) as num;
      if (w > bestW) {
        bestW = w.toInt();
        best = t;
      }
    }
    return (best?['url'] ?? '') as String;
  }

  /// "12:34" / "1:02:03" -> seconds. Live videos have no timestamp.
  static int _durationSeconds(String label) {
    if (label.isEmpty) return 0;
    final parts = label.split(':').reversed.toList();
    var total = 0;
    var mult = 1;
    for (final p in parts) {
      final n = int.tryParse(p.trim());
      if (n == null) return 0;
      total += n * mult;
      mult *= 60;
    }
    return total;
  }

  static YtVideo? _parseVideoRenderer(Map<String, dynamic> r) {
    final id = r['videoId'];
    if (id is! String || id.isEmpty) return null;

    final duration = _text(r['lengthText']);
    final ownerRuns = _walk(r, const ['ownerText', 'runs']);
    String channelId = '';
    if (ownerRuns is List && ownerRuns.isNotEmpty) {
      channelId = (_walk(ownerRuns.first, const [
                'navigationEndpoint',
                'browseEndpoint',
                'browseId',
              ]) ??
              '')
          .toString();
    }

    return YtVideo(
      videoId: id,
      title: _text(r['title']),
      thumbnailUrl: _thumb(r['thumbnail']),
      channelName: _text(r['ownerText']),
      channelId: channelId,
      viewCount: _text(r['shortViewCountText']),
      uploadedDate: _text(r['publishedTimeText']),
      durationSeconds: _durationSeconds(duration),
    );
  }
}

class InnertubeException implements Exception {
  final String message;
  const InnertubeException(this.message);
  @override
  String toString() => message;
}
