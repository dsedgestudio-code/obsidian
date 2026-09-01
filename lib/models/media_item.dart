/// One model for movies and TV. TMDB returns near-identical shapes with two
/// field names swapped (title/name, release_date/first_air_date), so two classes
/// would be the same class twice.
class MediaItem {
  final int id;
  final String title;
  final String? posterPath;
  final String? backdropPath;
  final String overview;
  final double rating;
  final String mediaType; // 'movie' | 'tv'
  final String? year;
  final List<int> genreIds;

  const MediaItem({
    required this.id,
    required this.title,
    required this.posterPath,
    required this.backdropPath,
    required this.overview,
    required this.rating,
    required this.mediaType,
    required this.year,
    required this.genreIds,
  });

  /// [fallbackType] is used when the endpoint is single-type (/movie/popular has
  /// no media_type field). /trending/all/week does carry it, which is what lets
  /// one call feed a mixed row.
  factory MediaItem.fromJson(Map<String, dynamic> j, {String? fallbackType}) {
    final type = (j['media_type'] as String?) ?? fallbackType ?? 'movie';
    final date = (j['release_date'] ?? j['first_air_date']) as String?;
    return MediaItem(
      id: j['id'] as int,
      title: (j['title'] ?? j['name'] ?? 'Untitled') as String,
      posterPath: j['poster_path'] as String?,
      backdropPath: j['backdrop_path'] as String?,
      overview: (j['overview'] ?? '') as String,
      rating: ((j['vote_average'] ?? 0) as num).toDouble(),
      mediaType: type,
      year: (date != null && date.length >= 4) ? date.substring(0, 4) : null,
      genreIds: ((j['genre_ids'] ?? const []) as List).cast<int>(),
    );
  }

  bool get isTv => mediaType == 'tv';
}

class CastMember {
  final String name;
  final String? profilePath;
  final String? character;

  const CastMember({required this.name, this.profilePath, this.character});

  factory CastMember.fromJson(Map<String, dynamic> j) => CastMember(
        name: (j['name'] ?? '') as String,
        profilePath: j['profile_path'] as String?,
        character: j['character'] as String?,
      );
}

/// Everything the detail screen needs, from ONE request. The cast and similar
/// lists arrive inline via append_to_response=credits,similar rather than from
/// two extra round trips.
class MediaDetail {
  final MediaItem item;
  final int? runtimeMinutes;
  final List<String> genreNames;
  final List<CastMember> cast;
  final List<MediaItem> similar;

  /// Seasons, for TV only. Comes free on the same detail response — TMDB
  /// includes a seasons array on /tv/{id}, so the picker costs no extra call.
  final List<TvSeason> seasons;

  /// YouTube video key for the trailer, when TMDB has one.
  ///
  /// This rides along on the SAME append_to_response call as cast and similar,
  /// so it costs nothing. It is what makes Play do something real before any
  /// stream source is configured.
  final String? trailerKey;

  const MediaDetail({
    required this.item,
    required this.runtimeMinutes,
    required this.genreNames,
    required this.cast,
    required this.similar,
    required this.trailerKey,
    this.seasons = const [],
  });

  /// Prefer an official Trailer, then any Trailer, then a Teaser. YouTube only —
  /// TMDB also lists Vimeo entries, which our IFrame player cannot play.
  static String? _pickTrailer(Map<String, dynamic>? videos) {
    final results = ((videos?['results'] ?? const []) as List)
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .where((v) => v['site'] == 'YouTube' && v['key'] is String)
        .toList();
    if (results.isEmpty) return null;

    Map<String, dynamic>? best;
    for (final v in results) {
      final type = v['type'];
      final official = v['official'] == true;
      if (type == 'Trailer' && official) return v['key'] as String;
      best ??= v;
      if (type == 'Trailer') best = v;
    }
    return best?['key'] as String?;
  }

  factory MediaDetail.fromJson(Map<String, dynamic> j, String type) {
    // Movies give runtime directly; TV gives a list of per-episode runtimes.
    int? runtime = j['runtime'] as int?;
    final epRuntimes = j['episode_run_time'] as List?;
    if (runtime == null && epRuntimes != null && epRuntimes.isNotEmpty) {
      runtime = (epRuntimes.first as num).toInt();
    }

    final credits = j['credits'] as Map<String, dynamic>?;
    final similar = j['similar'] as Map<String, dynamic>?;

    return MediaDetail(
      item: MediaItem.fromJson(j, fallbackType: type),
      runtimeMinutes: (runtime != null && runtime > 0) ? runtime : null,
      genreNames: ((j['genres'] ?? const []) as List)
          .map((g) => (g['name'] ?? '') as String)
          .where((s) => s.isNotEmpty)
          .toList(),
      cast: ((credits?['cast'] ?? const []) as List)
          .take(20)
          .map((c) => CastMember.fromJson(c as Map<String, dynamic>))
          .toList(),
      similar: ((similar?['results'] ?? const []) as List)
          .map((s) => MediaItem.fromJson(s as Map<String, dynamic>,
              fallbackType: type))
          .where((m) => m.posterPath != null)
          .toList(),
      trailerKey: _pickTrailer(j['videos'] as Map<String, dynamic>?),
      seasons: TvSeason.parseList(j['seasons']),
    );
  }
}

/// One season of a series.
class TvSeason {
  final int seasonNumber;
  final String name;
  final int episodeCount;

  const TvSeason({
    required this.seasonNumber,
    required this.name,
    required this.episodeCount,
  });

  static List<TvSeason> parseList(Object? raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => e.cast<String, dynamic>())
        .map((j) {
          final n = j['season_number'];
          final count = j['episode_count'];
          if (n is! num || count is! num) return null;
          return TvSeason(
            seasonNumber: n.toInt(),
            name: (j['name'] ?? 'Season ${n.toInt()}') as String,
            episodeCount: count.toInt(),
          );
        })
        .whereType<TvSeason>()
        // Season 0 is TMDB's "Specials" bucket, and an empty season is not
        // playable — neither belongs in a picker.
        .where((s) => s.seasonNumber > 0 && s.episodeCount > 0)
        .toList()
      ..sort((a, b) => a.seasonNumber.compareTo(b.seasonNumber));
  }
}
