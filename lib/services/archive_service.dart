import 'dart:convert';

import 'package:http/http.dart' as http;

import 'trigram_index.dart';

/// One film on the Internet Archive.
class ArchiveFilm {
  final String identifier;
  final String title;
  final String? year;
  final String description;

  const ArchiveFilm({
    required this.identifier,
    required this.title,
    required this.year,
    required this.description,
  });

  /// Artwork with no extra call — the services/img endpoint resolves straight
  /// from the identifier, so a browse grid costs exactly one search request.
  String get thumbnail => 'https://archive.org/services/img/$identifier';

  /// Archive is maddeningly inconsistent about field shapes: `title` comes back
  /// as a String, `year` as an int, and either can arrive wrapped in a
  /// single-element List depending on the item. Coerce all three rather than
  /// type-checking for one and silently dropping the rest — `year` was null on
  /// every single result until this handled num.
  static String _firstString(Object? v) {
    if (v == null) return '';
    if (v is String) return v;
    if (v is num) return '${v.toInt()}';
    if (v is List) return v.isEmpty ? '' : _firstString(v.first);
    return '$v';
  }

  static ArchiveFilm? tryParse(Map<String, dynamic> j) {
    final id = j['identifier'];
    if (id is! String || id.isEmpty) return null;
    final year = _firstString(j['year']);
    return ArchiveFilm(
      identifier: id,
      title: _firstString(j['title']).isEmpty ? id : _firstString(j['title']),
      year: year.isEmpty ? null : year,
      description: _firstString(j['description']),
    );
  }
}

/// Internet Archive — public domain feature films.
///
/// Chosen over a self-hosted media server for one practical reason: a server on
/// your laptop is only up when your laptop is up, which is not how a TV should
/// behave. This is always on, needs no key, no account, and no infrastructure.
///
/// The trade is catalogue: genuinely public-domain films, so classics and
/// B-movies rather than new releases. Everything here is legal to stream.
class ArchiveService {
  ArchiveService._();
  static final ArchiveService instance = ArchiveService._();

  static const _host = 'archive.org';

  final Map<String, List<ArchiveFilm>> _cache = {};
  final Map<String, String?> _streamCache = {};
  final Map<String, Future<List<ArchiveFilm>>> _inFlight = {};

  /// Filled from every shelf browsed, so typing in the archive search box
  /// returns local matches before the network call resolves.
  final TrigramIndex<ArchiveFilm> index = TrigramIndex<ArchiveFilm>();

  int get cachedEntries => _cache.length + _streamCache.length;

  void clearCache() {
    _cache.clear();
    index.clear();
    _streamCache.clear();
  }

  Uri _searchUri(String query, int rows) => Uri.https(
        _host,
        '/advancedsearch.php',
        {
          'q': query,
          // fl[] repeats in the real API; Uri encodes a list value as repeats.
          'fl[]': 'identifier,title,year,description',
          'rows': '$rows',
          'page': '1',
          'output': 'json',
          'sort[]': 'downloads desc',
        },
      );

  Future<List<ArchiveFilm>> _get(String key, Uri uri) {
    final cached = _cache[key];
    if (cached != null) return Future.value(cached);

    final existing = _inFlight[key];
    if (existing != null) return existing;

    // The braces are load-bearing. `whenComplete(() => _inFlight.remove(key))`
    // deadlocks: Map.remove RETURNS the removed value — this very future — and
    // whenComplete waits on any future its callback returns, so the future ends
    // up awaiting itself and never completes. A block body returns null instead.
    final future = _fetch(uri).whenComplete(() {
      _inFlight.remove(key);
    });
    _inFlight[key] = future;
    return future.then((v) {
      index.addAll(v,
          key: (f) => f.identifier,
          text: (f) => f.year == null ? f.title : '${f.title} ${f.year}');
      return _cache[key] = v;
    });
  }

  Future<List<ArchiveFilm>> _fetch(Uri uri) async {
    final res = await http.get(uri).timeout(const Duration(seconds: 25));
    if (res.statusCode != 200) {
      throw const ArchiveException('The Internet Archive is not answering '
          'right now. Try again in a moment.');
    }
    final json = jsonDecode(res.body) as Map<String, dynamic>;
    final docs = ((json['response']?['docs'] ?? const []) as List)
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .map(ArchiveFilm.tryParse)
        .whereType<ArchiveFilm>()
        .toList();
    return docs;
  }

  /// Curated shelves. Each is one search call, cached for the session.
  Future<List<ArchiveFilm>> shelf(ArchiveShelf shelf) =>
      _get('shelf:${shelf.name}', _searchUri(shelf.query, 40));

  Future<List<ArchiveFilm>> search(String query) {
    final q = query.trim();
    if (q.isEmpty) return Future.value(const []);
    // Scope to films so a search does not return audio and texts.
    final scoped = '($q) AND mediatype:(movies) AND collection:(feature_films '
        'OR SciFi_Horror OR Film_Noir OR silent_films OR Comedy_Films)';
    return _get('search:${q.toLowerCase()}', _searchUri(scoped, 40));
  }

  /// Resolves an item to a directly playable MP4 URL.
  ///
  /// One /metadata call per film, cached. Archive items carry many derivatives
  /// (ogv, mpeg, 512kb mp4, thumbnails); we want an h264 MP4 that ExoPlayer can
  /// hardware-decode on a weak SoC, and we prefer the smaller derivative over
  /// the original for exactly that reason.
  Future<String?> streamUrl(String identifier) async {
    if (_streamCache.containsKey(identifier)) return _streamCache[identifier];

    final res = await http
        .get(Uri.https(_host, '/metadata/$identifier'))
        .timeout(const Duration(seconds: 25));
    if (res.statusCode != 200) {
      throw const ArchiveException('This film could not be opened. Try another.');
    }

    final json = jsonDecode(res.body) as Map<String, dynamic>;

    // Darkened items still appear in search results but carry no files at all —
    // the metadata response is ~400 bytes of nothing. Without this check the
    // user just gets a silent "no playable MP4" and no idea why.
    if (json['is_dark'] == true) {
      throw const ArchiveException(
        'This title has been removed from the Internet Archive.',
      );
    }

    final files = ((json['files'] ?? const []) as List)
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .toList();

    final mp4s = files.where((f) {
      final name = (f['name'] ?? '') as String;
      return name.toLowerCase().endsWith('.mp4');
    }).toList();
    if (mp4s.isEmpty) return _streamCache[identifier] = null;

    // Prefer a derivative (usually "512kb MPEG4" — smaller, reliably h264)
    // over the original upload, which can be a huge or exotic encode.
    Map<String, dynamic>? pick;
    for (final f in mp4s) {
      final format = ((f['format'] ?? '') as String).toLowerCase();
      if (format.contains('512kb')) {
        pick = f;
        break;
      }
      if (f['source'] == 'derivative') pick ??= f;
    }
    pick ??= mp4s.first;

    final name = pick['name'] as String;
    final server = (json['server'] ?? _host) as String;
    final dir = (json['dir'] ?? '') as String;
    final url = 'https://$server$dir/${Uri.encodeComponent(name)}';
    return _streamCache[identifier] = url;
  }
}

/// Query strings live here so each shelf's cache key is a stable constant, the
/// same discipline the TMDB RowSpecs use.
///
/// Collection ids are CASE SENSITIVE and were verified against the live API —
/// `film_noir` returns 0 results, `Film_Noir` returns 1663. Every query also
/// carries `mediatype:(movies)`, without which the search returns sub-collection
/// folders (SciFi_Horror, silent_films) instead of films.
enum ArchiveShelf {
  noir('Film Noir', 'collection:(Film_Noir)'),
  sciFiHorror('Sci-Fi & Horror', 'collection:(SciFi_Horror)'),
  silent('Silent Era', 'collection:(silent_films)'),
  comedy('Comedy', 'collection:(Comedy_Films)'),
  cartoons('Cartoons', 'collection:(animationandcartoons)'),

  // Language shelves, not collection shelves. Archive.org indexes a `language`
  // field, and it is the only place in this whole app where Hindi and Urdu
  // audio is a QUERYABLE fact rather than a guess — TMDB does not record which
  // dubs exist for a title, and no public source does.
  //
  // Counts verified against the live API on 2026-09-01 rather than assumed:
  //   language:(hindi) AND mediatype:(movies)  ->  1876
  //   language:(urdu)  AND mediatype:(movies)  ->   378
  //
  // Deliberately NOT narrowed with collection:(feature_films): that is the
  // filter the other shelves use, and adding it here cuts Hindi from 1876 to
  // 179. Also note collection:(bollywood) returns zero — it does not exist.
  hindi('Hindi', 'language:(hindi)'),
  urdu('Urdu', 'language:(urdu)'),

  all('Everything', 'collection:(feature_films)');

  final String label;
  final String _collection;
  const ArchiveShelf(this.label, this._collection);

  /// mediatype is appended here rather than written into each entry so it can
  /// never be forgotten on a new shelf.
  String get query => '$_collection AND mediatype:(movies)';
}

class ArchiveException implements Exception {
  final String message;
  const ArchiveException(this.message);

  @override
  String toString() => message;
}
