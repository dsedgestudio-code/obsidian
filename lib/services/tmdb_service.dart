import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import '../constants/api_constants.dart';
import '../models/media_item.dart';
import 'settings_service.dart';
import 'trigram_index.dart';

/// Every TMDB request in the app goes through here, and every one of them is
/// cached by request path for the life of the process. That single guard is what
/// makes the Series and Movies tabs cost zero calls after Home has loaded — the
/// tab asking for /tv/popular a second time is a map lookup, not a request.
class TmdbService {
  TmdbService._();
  static final TmdbService instance = TmdbService._();

  final Map<String, List<MediaItem>> _listCache = {};
  final Map<String, MediaDetail> _detailCache = {};

  /// In-flight requests, so two rows built in the same frame asking for the same
  /// path make one call rather than two. Without this, prefetch racing a visible
  /// row can double-fire before either has populated the cache.
  final Map<String, Future<List<MediaItem>>> _inFlight = {};

  /// Fills itself from every row the user browses, at no extra cost — by the
  /// time they reach the search tab it already holds everything Home loaded,
  /// so the first keystroke returns results with no network round trip.
  final TrigramIndex<MediaItem> index = TrigramIndex<MediaItem>();

  void _index(Iterable<MediaItem> items) => index.addAll(
        items,
        key: (m) => '${m.mediaType}/${m.id}',
        text: (m) => m.year == null ? m.title : '${m.title} ${m.year}',
      );

  /// The key now comes from SettingsService (editable on the TV) and falls back
  /// to the compiled-in constant, so an APK built with the constant set still
  /// works with no setup.
  String get _key {
    // In a browser the key is added by the site's server (/api/tmdb), so it
    // is never part of the code a visitor downloads.
    if (kIsWeb) return 'server';
    final fromSettings = SettingsService.instance.tmdbApiKey;
    if (fromSettings.isNotEmpty) return fromSettings;
    return tmdbApiKey == 'YOUR_TMDB_API_KEY_HERE' ? '' : tmdbApiKey;
  }

  bool get hasApiKey => _key.isNotEmpty;

  void clearCache() {
    _listCache.clear();
    index.clear();
    _detailCache.clear();
  }

  int get cachedEntries => _listCache.length + _detailCache.length;

  Uri _uri(String path, [Map<String, String> extra = const {}]) {
    final parts = path.split('?');
    if (kIsWeb) {
      return Uri(path: '/api/tmdb', queryParameters: {
        'path': parts[0],
        if (parts.length > 1 && parts[1].isNotEmpty)
          ...Uri.splitQueryString(parts[1]),
        ...extra,
      });
    }
    return Uri.https(tmdbHost, '$tmdbBasePath${parts[0]}', {
      if (parts.length > 1 && parts[1].isNotEmpty)
        ...Uri.splitQueryString(parts[1]),
      ...extra,
      'api_key': _key,
    });
  }

  Future<Map<String, dynamic>> _json(Uri uri) async {
    final res = await http.get(uri).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) {
      throw TmdbException(_messageFor(res.statusCode));
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  String _messageFor(int status) => switch (status) {
        401 => 'TMDB rejected the API key. Check it in Settings.',
        404 => 'That title is not on TMDB.',
        429 => 'TMDB rate limit hit. Wait a moment.',
        >= 500 => 'The film catalogue is not answering right now. Try again in a moment.',
        _ => 'TMDB request failed ($status).',
      };

  /// Fetch a list endpoint. [path] is the cache key, so it must be the same
  /// string every time for a given row — the RowSpec constants guarantee that.
  Future<List<MediaItem>> list(String path, {String? fallbackType}) {
    final cached = _listCache[path];
    if (cached != null) return Future.value(cached);

    final existing = _inFlight[path];
    if (existing != null) return existing;

    final future = _fetchList(path, fallbackType).whenComplete(() {
      _inFlight.remove(path);
    });
    _inFlight[path] = future;
    return future;
  }

  Future<List<MediaItem>> _fetchList(String path, String? fallbackType) async {
    if (!hasApiKey) throw const TmdbException.noKey();
    final json = await _json(_uri(path));
    final items = ((json['results'] ?? const []) as List)
        .map((e) =>
            MediaItem.fromJson(e as Map<String, dynamic>, fallbackType: fallbackType))
        // A card with no poster is a grey rectangle. Drop them rather than
        // render holes in the row.
        .where((m) => m.posterPath != null)
        .toList();
    _index(items);
    return _listCache[path] = items;
  }

  /// The entire detail screen — title, cast row, and Similar Titles — in one
  /// request. append_to_response inlines what would otherwise be
  /// /{id}/credits and /{id}/similar.
  Future<MediaDetail> detail(int id, String type) async {
    final key = '$type/$id';
    final cached = _detailCache[key];
    if (cached != null) return cached;

    if (!hasApiKey) throw const TmdbException.noKey();
    final json = await _json(
      _uri('/$type/$id', {'append_to_response': 'credits,similar,videos'}),
    );
    return _detailCache[key] = MediaDetail.fromJson(json, type);
  }

  final Map<String, List<TvEpisode>> _episodeCache = {};

  /// Names and stills for one season. One call per season opened, cached.
  Future<List<TvEpisode>> episodes(int tvId, int season) async {
    final key = '$tvId/$season';
    final cached = _episodeCache[key];
    if (cached != null) return cached;
    final json = await _json(_uri('/tv/$tvId/season/$season'));
    return _episodeCache[key] = ((json['episodes'] ?? const []) as List)
        .map((e) => TvEpisode.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  final Map<String, bool> _vidsrcCache = {};

  /// Whether vidsrc has a copy. Null means "could not tell" — only its own
  /// explicit 404 counts as missing, so a network blip never hides Play.
  Future<bool?> vidsrcHas(
    int id,
    String type, {
    int season = 1,
    int episode = 1,
  }) async {
    final key = type == 'tv' ? 'tv/$id/$season/$episode' : 'movie/$id';
    final cached = _vidsrcCache[key];
    if (cached != null) return cached;
    try {
      final query = {
        'type': type,
        'tmdb': '$id',
        if (type == 'tv') 'season': '$season',
        if (type == 'tv') 'episode': '$episode',
      };
      // The web build asks through its own server (website/api/vidsrc.js):
      // from a browser this host was seen to time out, and a failed check
      // hides the YouTube fallback.
      final res = await http
          .get(kIsWeb
              ? Uri(path: '/api/vidsrc', queryParameters: query)
              : Uri.https(vidsrcDataHost, '/api.php', query))
          .timeout(const Duration(seconds: 8));
      final code = '${(jsonDecode(res.body) as Map)['status_code']}';
      if (code == '200') return _vidsrcCache[key] = true;
      if (code == '404') return _vidsrcCache[key] = false;
    } catch (_) {}
    return null;
  }

  /// Search is cached per query string, so backspacing and retyping a query the
  /// user already ran this session costs nothing. The 500ms debounce upstream
  /// stops the typing burst; this stops the backtrack.
  Future<List<MediaItem>> search(String query) {
    final q = query.trim();
    if (q.isEmpty) return Future.value(const []);
    return list('/search/multi?query=${Uri.encodeQueryComponent(q)}');
  }
}

class TmdbException implements Exception {
  final String message;
  const TmdbException(this.message);

  const TmdbException.noKey()
      : message = 'No TMDB API key set.\n'
            'Add it in Settings → TMDB API key.';

  @override
  String toString() => message;
}

/// One provider as TMDB reports it for a given region.
class WatchProvider {
  final int id;
  final String name;
  final int priority;

  const WatchProvider({
    required this.id,
    required this.name,
    required this.priority,
  });
}

extension TmdbProviderDiscovery on TmdbService {
  /// ONE call, only when the user taps "Detect providers" in Settings.
  ///
  /// This is the exception to "never fetch IDs". The rule exists to stop a
  /// cold-start round trip for constants — this is a deliberate, user-triggered
  /// config action, and it is the only honest way to resolve which id a region
  /// actually uses (India routes Disney through Hotstar, Prime shifts id in some
  /// markets). Guessing those from a blog post is worse than asking TMDB once.
  Future<List<WatchProvider>> providersForRegion(String region) async {
    if (!hasApiKey) throw const TmdbException.noKey();
    final json = await _json(
      _uri('/watch/providers/movie', {'watch_region': region}),
    );
    final list = ((json['results'] ?? const []) as List)
        .map((e) => e as Map<String, dynamic>)
        .map((e) => WatchProvider(
              id: e['provider_id'] as int,
              name: (e['provider_name'] ?? '') as String,
              priority:
                  ((e['display_priority'] ?? 9999) as num).toInt(),
            ))
        .toList()
      ..sort((a, b) => a.priority.compareTo(b.priority));
    return list;
  }
}
