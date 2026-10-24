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

/// Chips on Home, each opening that genre's full catalogue.
/// (label, movie genre id, tv genre id). TV numbers several genres differently
/// and has no Horror or Romance at all — null there hides the TV toggle.
const List<(String, int, int?)> browseGenres = [
  ('Action', 28, 10759), ('Adventure', 12, 10759), ('Animation', 16, 16),
  ('Comedy', 35, 35), ('Crime', 80, 80), ('Documentary', 99, 99),
  ('Drama', 18, 18), ('Fantasy', 14, 10765), ('Horror', 27, null),
  ('Mystery', 9648, 9648), ('Romance', 10749, null), ('Sci-Fi', 878, 10765),
  ('Thriller', 53, 9648),
];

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
/// Each is TMDB's "any of" list (a|b): the global id plus the ids the same
/// service has in other markets. One id alone left chips empty — checked for
/// India on 2026-10-23: Prime Video is 119 there, not 9 (0 titles), and
/// Disney's catalogue is JioHotstar, 2336 (Disney+ 337 had 0). Settings →
/// "Detect providers for region" lists what a region really uses.
const Map<String, String?> providerIds = {
  'All': null, // sentinel: "no filter", always enabled
  'Netflix': '8',
  'Prime': '9|119',
  'Disney+': '337|2336|122',
  'Apple TV+': '350',
};


/// Shown as chips on the empty search screen. Static strings, no API call.
const List<String> popularSearches = [
  'Breaking Bad', 'Interstellar', 'Stranger Things', 'Dune',
  'The Office', 'Oppenheimer', 'Wednesday', 'Inception',
];
