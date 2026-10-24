import '../../services/settings_service.dart';
import '../../widgets/content_row.dart';

/// Row definitions live here as shared constants for one reason: the `path`
/// string IS the cache key. Home's "Popular Series" and the Series tab's
/// "Popular Series" must be the identical string, or the second one is a cache
/// miss and costs a call that should have been free.
///
/// Reuse these constants. Do not retype the paths at call sites.

const trendingAll = RowSpec('Trending This Week', '/trending/all/week');
const netflixOriginals =
    RowSpec('Netflix Originals', '/discover/tv?with_networks=213',
        fallbackType: 'tv');
const popularMovies =
    RowSpec('Popular Movies', '/movie/popular', fallbackType: 'movie');
const popularSeries =
    RowSpec('Popular Series', '/tv/popular', fallbackType: 'tv');

/// Anime = genre 16 + Japan. There is no "Trending Anime": /trending ignores
/// with_genres and with_origin_country, so that row returned American Horror
/// Story (checked live). Top Rated takes its slot.
const popularAnime = RowSpec('Popular Anime',
    '/discover/tv?with_genres=16&with_origin_country=JP&sort_by=popularity.desc',
    fallbackType: 'tv');
const topRatedAnime = RowSpec('Top Rated Anime',
    '/discover/tv?with_genres=16&with_origin_country=JP&sort_by=vote_average.desc&vote_count.gte=200',
    fallbackType: 'tv');
const animeMovies = RowSpec('Anime Movies',
    '/discover/movie?with_genres=16&with_origin_country=JP&sort_by=popularity.desc',
    fallbackType: 'movie');

/// World cinema. Sorted by vote count, not popularity: popularity surfaces
/// this month's releases, and these rows are for the films people know.
const russianMovies = RowSpec('Russian Movies',
    '/discover/movie?with_original_language=ru&sort_by=vote_count.desc',
    fallbackType: 'movie');
const frenchMovies = RowSpec('French Movies',
    '/discover/movie?with_original_language=fr&sort_by=vote_count.desc',
    fallbackType: 'movie');

/// Home. Originals sits at position 2 deliberately — it is the row that makes
/// the app look like it has a real catalogue, and it is above the fold.
const List<RowSpec> homeRows = [
  trendingAll,
  netflixOriginals,
  RowSpec('Hindi Movies',
      '/discover/movie?with_original_language=hi&sort_by=popularity.desc',
      fallbackType: 'movie'),
  popularMovies,
  popularSeries,
  RowSpec('Urdu Drama',
      '/discover/tv?with_original_language=ur&sort_by=popularity.desc',
      fallbackType: 'tv'),
  RowSpec('Action & Adventure',
      '/discover/tv?with_genres=10759', fallbackType: 'tv'),
  popularAnime,
  topRatedAnime,
  animeMovies,
  russianMovies,
  frenchMovies,
];

/// Series tab. The first two rows are already in the cache from Home, so opening
/// this tab and scrolling it costs 4 calls, not 6.
const List<RowSpec> seriesRows = [
  popularSeries,
  netflixOriginals,
  RowSpec('Hindi Series',
      '/discover/tv?with_original_language=hi&sort_by=popularity.desc',
      fallbackType: 'tv'),
  RowSpec('Urdu Drama',
      '/discover/tv?with_original_language=ur&sort_by=popularity.desc',
      fallbackType: 'tv'),
  RowSpec('Top Rated', '/tv/top_rated', fallbackType: 'tv'),
  RowSpec('Drama', '/discover/tv?with_genres=18', fallbackType: 'tv'),
  RowSpec('Comedy', '/discover/tv?with_genres=35', fallbackType: 'tv'),
  // TV has no Thriller genre — 53 is movie-only. Mystery is the analogue.
  RowSpec('Thriller', '/discover/tv?with_genres=9648',
      fallbackType: 'tv'),
];

/// Hindi and Urdu.
///
/// A word on what these actually are, because the distinction matters and TMDB
/// cannot paper over it. `with_original_language` selects titles MADE in that
/// language — Bollywood, and Pakistani film and drama. It does not and cannot
/// mean "Hollywood films with a Hindi dub", because TMDB does not track which
/// dubbed audio tracks exist; nobody has that data in a queryable form.
///
/// So these rows are honest: they are Hindi and Urdu ORIGINALS, and there are
/// thousands of them. Getting a dubbed audio track on a foreign title is a
/// property of the playback source, not the catalogue — which is why the source
/// template now takes a {lang} placeholder for providers that support it.
///
/// sort_by=popularity.desc is explicit here. The discover default is fine for
/// broad queries but with a language filter it surfaces a lot of very obscure
/// entries with no poster, which look like a broken row.
const List<RowSpec> hindiUrduRows = [
  RowSpec('Hindi Movies',
      '/discover/movie?with_original_language=hi&sort_by=popularity.desc',
      fallbackType: 'movie'),
  RowSpec('Hindi Series',
      '/discover/tv?with_original_language=hi&sort_by=popularity.desc',
      fallbackType: 'tv'),
  RowSpec('Urdu Drama',
      '/discover/tv?with_original_language=ur&sort_by=popularity.desc',
      fallbackType: 'tv'),
  RowSpec('Urdu Movies',
      '/discover/movie?with_original_language=ur&sort_by=popularity.desc',
      fallbackType: 'movie'),
  RowSpec('Punjabi',
      '/discover/movie?with_original_language=pa&sort_by=popularity.desc',
      fallbackType: 'movie'),
];

/// Movies tab. Row 1 is cached from Home.
const List<RowSpec> movieRows = [
  popularMovies,
  RowSpec('Top Rated', '/movie/top_rated', fallbackType: 'movie'),
  RowSpec('Hindi Movies',
      '/discover/movie?with_original_language=hi&sort_by=popularity.desc',
      fallbackType: 'movie'),
  russianMovies,
  frenchMovies,
  RowSpec('Action', '/discover/movie?with_genres=28', fallbackType: 'movie'),
  RowSpec('Horror', '/discover/movie?with_genres=27', fallbackType: 'movie'),
  RowSpec('Sci-Fi', '/discover/movie?with_genres=878', fallbackType: 'movie'),
];

/// Rows shown when a provider chip is selected.
///
/// `with_networks` is TV-only — TMDB has no movie equivalent, because films have
/// studios rather than networks. So the movie row here filters by where a title
/// can be WATCHED, which is the honest claim, while the series row can genuinely
/// say "Originals".
List<RowSpec> providerRows(String provider, String id) => [
      RowSpec('$provider Movies',
          '/discover/movie?with_watch_providers=$id&watch_region=${SettingsService.instance.watchRegion}',
          fallbackType: 'movie'),
      RowSpec('$provider Series',
          '/discover/tv?with_watch_providers=$id&watch_region=${SettingsService.instance.watchRegion}',
          fallbackType: 'tv'),
      if (provider == 'Netflix') netflixOriginals,
    ];
