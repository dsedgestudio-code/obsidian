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

/// Home. Originals sits at position 2 deliberately — it is the row that makes
/// the app look like it has a real catalogue, and it is above the fold.
const List<RowSpec> homeRows = [
  trendingAll,
  netflixOriginals,
  popularMovies,
  popularSeries,
  RowSpec('Action & Adventure',
      '/discover/tv?with_genres=10759', fallbackType: 'tv'),
];

/// Series tab. The first two rows are already in the cache from Home, so opening
/// this tab and scrolling it costs 4 calls, not 6.
const List<RowSpec> seriesRows = [
  popularSeries,
  netflixOriginals,
  RowSpec('Top Rated', '/tv/top_rated', fallbackType: 'tv'),
  RowSpec('Drama', '/discover/tv?with_genres=18', fallbackType: 'tv'),
  RowSpec('Comedy', '/discover/tv?with_genres=35', fallbackType: 'tv'),
  // TV has no Thriller genre — 53 is movie-only. Mystery is the analogue.
  RowSpec('Thriller', '/discover/tv?with_genres=9648',
      fallbackType: 'tv'),
];

/// Movies tab. Row 1 is cached from Home.
const List<RowSpec> movieRows = [
  popularMovies,
  RowSpec('Top Rated', '/movie/top_rated', fallbackType: 'movie'),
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
List<RowSpec> providerRows(String provider, int id) => [
      RowSpec('$provider Movies',
          '/discover/movie?with_watch_providers=$id&watch_region=${SettingsService.instance.watchRegion}',
          fallbackType: 'movie'),
      RowSpec('$provider Series',
          '/discover/tv?with_watch_providers=$id&watch_region=${SettingsService.instance.watchRegion}',
          fallbackType: 'tv'),
      if (provider == 'Netflix') netflixOriginals,
    ];
