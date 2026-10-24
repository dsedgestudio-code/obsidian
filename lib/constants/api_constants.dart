/// ============================================================
/// MERLIN: PUT YOUR TMDB API KEY HERE
/// Free, no billing, takes two minutes: themoviedb.org → Settings → API.
/// Everything else in the app is wired; this is the only value it needs.
/// ============================================================
const String tmdbApiKey = 'a456ee9e4b266e7b118312fdc2549a3d';

/// ============================================================
/// MERLIN: YOUR YOUTUBE DATA API v3 KEY (OPTIONAL)
///
/// Settings → Keys still overrides this at runtime. Paste it here and it
/// survives a fresh install and a wiped dev origin, exactly like the TMDB key
/// above.
///
/// Optional on purpose: browsing, search and playback all work without it.
/// Piped supplies the data and the embed needs no key. What a key buys is a
/// 1-unit pre-flight before playback that names WHY a video will not play —
/// private, deleted, region-blocked, embedding disabled — instead of leaving
/// you with a blank player and no reason.
/// ============================================================
const String defaultYoutubeApiKey = 'AIzaSyAWrBh0SXT5qE14aX5lrrCWKR_osDLUrZw';

const String tmdbHost = 'api.themoviedb.org';
const String tmdbBasePath = '/3';

/// ============================================================
/// MERLIN: DEFAULT PLAYBACK SOURCE TEMPLATE
///
/// Settings → Playback still overrides this at runtime. This constant is the
/// fallback when nothing is stored, and it exists because stored settings are
/// less durable than they look in development:
///
///   `flutter run -d chrome` assigns a RANDOM PORT every run, and
///   shared_preferences on web is localStorage, which is scoped per origin —
///   and the port is part of the origin. So every Chrome restart is a fresh
///   origin with empty storage, and anything you typed into Settings is gone.
///   (Run with `--web-port=8080` to keep one origin and stop losing it.)
///
/// On the APK, stored settings persist properly. This constant means a fresh
/// install — or a fresh dev origin — still plays without setup.
///
/// Placeholders: {id}  {type}  {title}  {season}  {episode}
///   e.g.  https://your-source.com/embed/{type}/{id}
/// ============================================================
/// {lang} rides in ds_lang, which on vidsrc is the default SUBTITLE language
/// (their API docs) — vidsrc has no parameter for a dubbed audio track. The
/// old `lang=` was ignored outright, which is why the picker did nothing.
///
/// Movies carry NO query string: vidsrc.to drops the id from a movie link
/// that has one (the inner frame becomes /embed/movie//, "This media is
/// unavailable"). Series links keep theirs. Checked live 2026-10-05.
const String defaultSourceTemplate = 'https://vidsrc.to/embed/{type}/{id}';

/// ============================================================
/// MERLIN: SEPARATE TV TEMPLATE
///
/// Movies and series do not share a URL shape. A movie needs only an id, while
/// a series needs season and episode as extra path segments — so one template
/// cannot express both, and the season/episode picker has nothing to write into
/// unless the TV form is its own string.
///
/// Leave this empty to reuse the movie template for everything (fine if your
/// source really does use one shape). Set it and series playback uses it
/// instead, with {season} and {episode} filled from the detail screen picker.
///
/// Placeholders: {id}  {type}  {title}  {season}  {episode}
/// ============================================================
const String defaultTvSourceTemplate = 'https://vidsrc.to/embed/{type}/{id}/{season}/{episode}?ds_lang={lang}';

/// Anime plays on Miruro, not the source template. Its watch URLs use AniList
/// ids rather than TMDB ids, so the way in is its search page by title.
/// Checked live: www. serves the results directly, the bare domain 302s to it.
///
/// dubLanguage=English is Miruro's own search filter (read from the URL in its
/// bundle, matched against each title's dubLanguages): results are only titles
/// WITH an English dub. Playing dubbed still needs Miruro's Settings → Default
/// Language → Dubbing, set once; the WebView keeps it.
const String animeSearchTemplate =
    'https://www.miruro.to/search?query={title}&dubLanguage=English';

/// Miruro's own mirror list (its hreflang alternates). Allowed as main-frame
/// hosts so a redirect to a mirror is not mistaken for an ad by the fence.
const List<String> animeHosts = [
  'miruro.to', 'miruro.tv', 'miruro.bz', 'miruro.ru', 'miruro.cx',
  'miruro.com', // named in its footer
];

/// Image sizes are deliberately NOT 'original'.
///
/// A TMDB "original" backdrop is commonly 1920x1080 or larger. Decoded to a
/// bitmap that is ~8MB of RAM for one hero image on a device we are budgeting
/// at 1GB. w780 is already more pixels than a hero at 40% of a 1080p screen can
/// show. Every image widget also passes memCacheWidth so the decode is capped,
/// not just the download.
const String imgPoster = 'https://image.tmdb.org/t/p/w342';
const String imgBackdrop = 'https://image.tmdb.org/t/p/w780';
const String imgProfile = 'https://image.tmdb.org/t/p/w185';

String? posterUrl(String? path) => path == null ? null : '$imgPoster$path';
String? backdropUrl(String? path) => path == null ? null : '$imgBackdrop$path';

/// The poster at backdrop resolution, for a hero on a phone held upright. A
/// 16:9 backdrop made to cover a tall box shows only its middle third, blown
/// up; the poster is already the right shape. w342 would be soft at that size.
String? tallHeroUrl(String? path) => path == null ? null : '$imgBackdrop$path';
String? profileUrl(String? path) => path == null ? null : '$imgProfile$path';

/// Episode stills are 16:9, so the backdrop size fits them.
String? stillUrl(String? path) => path == null ? null : '$imgBackdrop$path';

/// Backup embed sources, offered by the player's Source switch after vidsrc
/// and used automatically when vidsrc does not have a title.
/// (label, movie template, series template, extra main-frame hosts — a
/// source that redirects to a sister domain needs it allowed past the fence).
/// All three answered on 2026-10-05.
const List<(String, String, String, List<String>)> backupSources = [
  (
    'VidLink',
    'https://vidlink.pro/movie/{id}',
    'https://vidlink.pro/tv/{id}/{season}/{episode}',
    [],
  ),
  (
    'VidFast',
    'https://vidfast.pro/movie/{id}',
    'https://vidfast.pro/tv/{id}/{season}/{episode}',
    ['vidfast.vc'],
  ),
];

/// How many film sources the browser build has (lib/web/browser_webview.dart
/// maps the app's sources onto its own). The player's Source chip counts
/// these in a browser instead of the TV's three.
const int browserSourceCount = 2;

/// vidsrc's own catalogue lookup: {"status_code":404} when it has no copy.
const String vidsrcDataHost = 'data.vidsrc.sh';
