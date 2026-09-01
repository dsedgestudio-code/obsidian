// Hardcoded TMDB IDs. None of this is ever fetched — see API rule 4 in the spec.
// Genre and network IDs are stable public constants; spending a cold-start round
// trip on /genre/movie/list to learn numbers that have not changed in years is
// the kind of call this app exists to not make.

// ---------------------------------------------------------------- genres
const Map<String, int> movieGenres = {
  'Action': 28, 'Adventure': 12, 'Animation': 16, 'Comedy': 35,
  'Crime': 80, 'Documentary': 99, 'Drama': 18, 'Family': 10751,
  'Fantasy': 14, 'History': 36, 'Horror': 27, 'Music': 10402,
  'Mystery': 9648, 'Romance': 10749, 'Sci-Fi': 878, 'Thriller': 53,
  'War': 10752, 'Western': 37,
};

const Map<String, int> tvGenres = {
  'Action & Adventure': 10759, 'Animation': 16, 'Comedy': 35, 'Crime': 80,
  'Documentary': 99, 'Drama': 18, 'Family': 10751, 'Kids': 10762,
  'Mystery': 9648, 'Sci-Fi & Fantasy': 10765, 'Soap': 10766,
  'War & Politics': 10768, 'Western': 37,
};

/// TV has no Thriller genre — 53 is movie-only. Mystery is the closest TV analogue.
const int tvThrillerish = 9648;

// ------------------------------------------------------------- providers
/// Provider availability is region-specific: watch_region changes what
/// /discover returns, so this has to match where you actually are.
// Compiled-in default only. The live value is SettingsService.watchRegion,
// editable from the Settings screen.
const String defaultWatchRegion = 'IN';

/// NETWORK id — who PRODUCED it. TV only. This is what "Originals" means.
const int netflixNetwork = 213;

/// PROVIDER ids — where you can WATCH it. Movies and TV. Originals + licensed.
///
/// These four are TMDB's global ids and work in most regions. They are no longer
/// placeholders.
///
/// The catch is regional: India in particular routes Disney content through
/// Hotstar rather than Disney+ (337), and Prime Video appears under a different
/// id in some markets. Rather than guess, Settings → "Detect providers for
/// region" makes ONE call to /watch/providers/movie and shows what your region
/// actually returns, so you can correct these from the TV instead of from code.
const Map<String, int?> providerIds = {
  'All': null, // sentinel: "no filter", always enabled
  'Netflix': 8,
  'Prime': 9,
  'Disney+': 337,
  'Apple TV+': 350,
};


/// Shown as chips on the empty search screen. Static strings, no API call.
const List<String> popularSearches = [
  'Breaking Bad', 'Interstellar', 'Stranger Things', 'Dune',
  'The Office', 'Oppenheimer', 'Wednesday', 'Inception',
];
