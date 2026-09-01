# Obsidian — Full Build Spec for Claude Code

## What You Are Building

A premium OTT media launcher app called **Obsidian**, built in Flutter. It runs as:
- A **web app** in Chrome (for development and testing)
- An **Android APK** (for sideloading onto an old Android TV via USB)

One codebase. Two build targets. Same experience on both.

The app has two main sections:
1. **YouTube** — hands off to the TV's installed YouTube app via an Android intent; a WebView wrapper around `m.youtube.com` is the fallback if no YouTube app exists
2. **Movies** — a Netflix-style OTT frontend with cinematic UI, content rows, search, and a bottom navigation bar

The developer (Merlin) will plug in his own playback URLs himself. You build everything except the actual stream source URLs. Leave a clearly marked placeholder where those go.

---

## Tech Stack

- **Framework:** Flutter (latest stable)
- **Language:** Dart
- **State Management:** Provider or Riverpod — whichever is cleaner for this scope
- **API:** TMDB (The Movie Database) — free, no auth required for public endpoints
- **WebView:** `webview_flutter` package
- **HTTP:** `dio` or `http` package
- **Target platforms:** Web (Chrome) + Android (APK)
- **Minimum Android SDK:** 24 (Android 7.0) — not 21. Current `webview_flutter_android`
  removed sub-API-24 support at 4.10.2, and the target device is API 28, so there is
  nothing to gain by going lower and a pinned-old-plugin dead-end to lose.
- **Target Android SDK:** 28 — matches the device exactly. Sideloading, so there is no
  Play Store target-level requirement forcing this higher.

### Confirmed Target Device

| | |
|---|---|
| Android version | **9 (API 28)** — Flutter's floor is 24, so this is supported |
| Firmware build | `20200826_114915` → **26 Aug 2020**, not 2017 |
| Model string | `SMART_TV` — generic whitelabel AOSP, Samsung is bezel branding only |
| CPU | 4 core |
| Storage | 8GB total, 2.96GB free |
| RAM | **UNKNOWN — assume 1GB, not 2GB** (see Performance Requirements) |
| Renderer | Skia. Impeller only defaults at API 29+, so this device gets the mature path |

API 28 also means the **WebView implementation** developer option exists (Android 7.0+),
so a bad stock WebView can be swapped for a sideloaded one. That escape hatch would not
have existed on Android 6.

---

## TMDB API Integration

- Base URL: `https://api.themoviedb.org/3`
- API Key: Leave as a clearly marked constant `const String tmdbApiKey = 'YOUR_TMDB_API_KEY_HERE';`
- Image sizes: `w342` posters, `w780` backdrops. Deliberately NOT `original` — see api_constants.dart for why (bitmap RAM, not download size).

### Core Rule: One Call Per Thing The User Actually Looked At

Nothing is fetched until the user can see it. No prefetching rows below the fold, no
warming caches on splash, no "load everything, then render". This app runs on 1GB-RAM
TV hardware over a home connection — every call not made is a call that cannot be slow.

### The Complete Call Map

| Moment | Call | Returns |
|---|---|---|
| Movies section opens | `GET /trending/all/week` | Hero carousel (top 5) **and** Row 1 — one call, two jobs |
| Row 2 approaches viewport | `GET /movie/popular` | Popular Movies row |
| Row 3 approaches viewport | `GET /tv/popular` | Popular Series row |
| Originals row approaches | `GET /discover/tv?with_networks=213` | Netflix Originals row |
| A genre row approaches | `GET /discover/movie` or `/discover/tv` with `with_genres={id}` | That one row |
| User taps a provider chip | `GET /discover/{movie\|tv}?with_watch_providers={id}&watch_region={XX}` | Once per chip per session, then cached |
| User types in search | `GET /search/multi?query={q}` | Search results |
| User taps a title | `GET /{movie\|tv}/{id}?append_to_response=credits,similar` | Detail page + cast row + Similar Titles — **one call, not three** |

That is the entire network surface. Any call not on this table is a bug.

### The Six Rules That Make The Map Hold

**1. `/trending/all/week` does double duty.**
Not `/trending/movie/week`. The `all` variant returns mixed movies and TV in one
response, each item carrying `media_type: "movie" | "tv"`. Take the top 5 for the hero
carousel and render the full list as Row 1. The hero and the first row are the same
fetch — never call twice for them.

**2. Rows fetch one row *ahead* of the viewport — never on the row the user is staring at.**

This is the Netflix rule. Netflix never shows you a loading state while you scroll;
the next row is already there because it was fetched while you were looking at the
previous one. Fetch-on-visible would guarantee the opposite — a shimmer flash on
every single row, every time. That is the one thing that would make this feel cheap.

Flutter does the lookahead natively. `ListView.builder` already builds items outside
the viewport up to `cacheExtent` pixels; set it to roughly two row-heights and the
builder constructs the next rows before they are on screen, which fires their fetch
early. "Row got built" stays the trigger — `cacheExtent` just moves the trigger line
above the fold.

```dart
ListView.builder(
  // ~2 rows of lookahead (card 195px + label/padding ≈ 260px per row).
  // This is the entire prefetch mechanism. No visibility_detector,
  // no scroll listener, no manual index math.
  cacheExtent: 520,
  itemBuilder: (context, i) => ContentRow(spec: rows[i]),  // fetches on first build
)
```

Shimmer stays in the spec as the fallback for a slow connection that loses the race —
but on a working connection the user should never see it after the first paint. If
shimmer is visible during normal scrolling, `cacheExtent` is too low.

A row fires once. Ever. A row that has data never refetches, including after the user
navigates away and comes back.

**3. `append_to_response` collapses the detail page from 3 calls to 1.**
The detail screen needs the title, its cast, and its similar titles. That is three
endpoints and one request:

```
GET /movie/{id}?api_key={key}&append_to_response=credits,similar
```

The response carries `credits.cast[]` and `similar.results[]` inline. Same shape for
`/tv/{id}`. Never call `/movie/{id}/credits` or `/movie/{id}/similar` separately.

**4. Every ID is hardcoded, never fetched.**
Genre IDs, network IDs, provider IDs — all stable public constants. Look each up once
at dev time in a browser, paste the number into `constants/`, never spend a runtime
round trip on it. Remove `/genre/movie/list` from the app entirely.

Put genre IDs in `constants/catalog.dart`:

```dart
// TMDB genre IDs — stable public constants. Do not fetch /genre/*/list.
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
```

And streaming IDs in the same file:

```dart
// Set once for your market. Provider availability is region-specific;
// watch_region changes what /discover returns.
const String watchRegion = 'IN';   // <-- set to your region code

// NETWORK ids — who PRODUCED it. TV only. This is what "Originals" means.
const int netflixNetwork = 213;

// PROVIDER ids — where you can WATCH it. Movies + TV. Originals AND licensed.
const int netflixProvider = 8;

// Verify the rest once, in a browser, then paste them in here:
//   https://api.themoviedb.org/3/watch/providers/movie?api_key=KEY&watch_region=IN
// Provider ids differ by region (Prime Video especially), so confirm rather
// than trusting a number from a blog post. Netflix is 8 in every region.
const Map<String, int> providers = {
  'Netflix': netflixProvider,
  // 'Prime':    ...,
  // 'Disney+':  ...,
  // 'Apple TV+': ...,
};
```

**Originals vs. available-on** — these are different queries and the distinction is
the whole point of an "Originals" row:

| Want | Query |
|---|---|
| Netflix **Originals** (Netflix produced it) | `/discover/tv?with_networks=213` |
| **On** Netflix (originals + licensed) | `/discover/movie?with_watch_providers=8&watch_region=IN` |

`with_networks` is TV-only — TMDB has no movie equivalent, since films have studios
rather than networks. So the "Netflix Originals" row is a series row. For movies, the
Netflix chip filters by provider (what is *on* Netflix), which is the honest label
anyway.

This is public catalog metadata from TMDB — it tells you what exists and where it
streams. It has nothing to do with playback; that stays behind your own source
placeholder in `player_screen.dart`.

**5. One session cache, keyed by request path, living in `tmdb_service.dart`.**

```dart
// ponytail: plain in-memory map, cleared on app kill. Swap for a disk cache
// with a TTL only if cold starts measurably hurt on the TV.
final Map<String, List<MediaItem>> _cache = {};

Future<List<MediaItem>> _get(String path) async {
  if (_cache.containsKey(path)) return _cache[path]!;      // cache hit = zero calls
  final res = await http.get(Uri.parse('$baseUrl$path&api_key=$tmdbApiKey'));
  return _cache[path] = parseResults(res.body);
}
```

Every fetch in the app goes through `_get`. That one guard is what makes tab reuse
free: the Series tab asking for `/tv/popular` after Home already loaded it is a map
lookup, not a request. `clearCache()` empties this map — that is what the Settings
screen's "Clear cache" button is wired to.

**6. Search caches per query string.**
Keep the 500ms debounce. Also cache by query text, so backspacing `"inter"` → `"inte"`
and retyping `"inter"` does not refetch. The debounce stops the typing burst; the cache
stops the backtrack.

### What This Costs

| Journey | Calls |
|---|---|
| Open Movies, watch the hero, never scroll | **1** (+1 prefetching the row below) |
| Open Movies, scroll all of Home | **5** |
| ...then open Series tab and scroll it | **+3** (`/tv/popular` and Originals already cached) |
| ...then tap the Netflix chip | **+1**, and free every time after |
| ...then open a title's detail page | **+1** |
| ...then open a Similar title from there | **+1** |

Against the original spec: 3 calls on Home build regardless of scrolling, `/tv/popular`
refetched on every Series tab visit, `/genre/movie/list` on cold start, and 3 calls per
detail page.

### The Netflix Bar — Testable, Not Vibes

The app should feel like Netflix. That is a north star, so here it is as things that
either pass or fail on the actual TV:

1. **No visible loading after first paint.** Scroll Home top to bottom at normal speed
   on the target hardware. If shimmer appears on any row, `cacheExtent` is too low.
   This is the one that matters most — it is the difference between "app" and "cheap app".
2. **Cards never resize or reflow when images land.** Give every `MediaCard` a fixed
   130×195 box and pass `cached_network_image` a placeholder of exactly that size. A
   grid that jumps as posters load reads as broken no matter how good the animation is.
3. **Focus responds before data does.** Arrow-key focus movement must animate instantly
   even if the row underneath is still fetching. Never gate focus on a network call.
4. **Rows never reorder after load.** Fetch order is not render order — a row that
   returns second still renders in its declared slot.
5. **The hero is populated on the first frame the user sees.** It shares the
   `/trending/all/week` call that opening the section already made, so it has no excuse
   to be empty.

---

## App Structure

```
lib/
├── main.dart                     # immersive mode, theme, remote SELECT key mapping
├── constants/
│   ├── api_constants.dart        # TMDB key + image sizes (w342/w780, NOT original)
│   ├── app_colors.dart           # palette from assets/color_scheme/preview.webp
│   ├── app_theme.dart            # variable-font weight helpers, dark ThemeData
│   └── catalog.dart              # hardcoded genre/network/provider IDs, package names
├── models/
│   └── media_item.dart           # MediaItem + CastMember + MediaDetail
├── services/
│   ├── tmdb_service.dart         # every TMDB call, the cache, in-flight dedupe
│   └── app_launcher.dart         # launches installed apps by package (YouTube)
├── screens/
│   ├── splash_screen.dart        # staged text animation, no image asset
│   ├── launcher_screen.dart      # YouTube tile (intent) vs Movies tile
│   ├── youtube_screen.dart       # WebView FALLBACK only
│   └── movies/
│       ├── movies_shell.dart     # tab host + top bar
│       ├── row_specs.dart        # the row definitions for all three tabs
│       ├── row_list_screen.dart  # Home / Series / Movies (one screen, three lists)
│       ├── search_screen.dart
│       ├── detail_screen.dart
│       ├── player_screen.dart    # <-- YOUR SOURCE URL GOES HERE
│       └── settings_screen.dart
└── widgets/
    ├── media_card.dart           # poster card, fixed 130x195, capped decode
    ├── content_row.dart          # RowSpec + self-fetching row + row shimmer
    ├── hero_banner.dart          # carousel, fetches nothing
    └── top_bar.dart              # wordmark, provider chips, nav bar
```

### Four Deliberate Collapses

The spec above listed more files than got built. Each merge was a judgement call,
and each is reversible:

1. **`home_screen` + `series_screen` + `movies_screen` → `row_list_screen.dart`.**
   All three are "a list of rows, one of them with a hero". Three files would have
   been the same file three times. The three screens are now the three `RowSpec`
   lists in `row_specs.dart`, which is also where the cache-key discipline lives.
2. **`movie.dart` + `tv_show.dart` → `media_item.dart`.** TMDB returns identical
   shapes with two field names swapped. Two classes would be one class twice.
3. **`providers/` deleted — no Provider or Riverpod.** Nothing here has
   cross-screen state: tab index, chip selection and search query are local
   `StatefulWidget` state, and row data lives in the service cache. Add a state
   package when My List needs to persist or sync, not before.
4. **`bottom_nav_bar` + `provider_chip` + `search_bar` → `top_bar.dart`.** Three
   small chrome widgets used only by the shell, in one file next to each other.

Also dropped: **`google_fonts`**. It downloads faces at runtime, which on this TV
means a network round trip before first text paint and a fallback face if the
network is slow. Both families are bundled as variable fonts in `assets/fonts/`
instead — one file each, full weight axis, selected via `FontVariation`.

---

## Screen 1: Splash Screen

- Pure black background
- App logo centered — the word "OBSIDIAN" in pure white, sharp geometric sans-serif, with a subtle deep red (`#df2531`) glow behind it
- Fade in animation on launch, 1.5 seconds
- Auto-navigates to Launcher Screen after animation completes

---

## Screen 2: Launcher Screen

- Pure black background
- Two large tiles, side by side, vertically centered
- **Tile 1:** YouTube — red background (`#FF0000`), YouTube play icon, label "YouTube".
  Selecting it launches the TV's installed YouTube app via intent (Screen 3), and only
  opens the WebView if no YouTube package exists on the device.
- **Tile 2:** Movies — dark red background (`#df2531`), film reel icon, label "Movies"
- Tiles have rounded corners (12px radius)
- On hover/focus: tile scales up slightly (1.05x) with a white glow border
- On click/select: navigates to respective screen
- D-pad navigable — left/right arrow keys move focus between tiles
- Works with mouse on web, remote on TV

---

## Screen 3: YouTube — Launch The Installed App, Do Not Embed A Browser

**Primary path: hand off to the TV's real YouTube app via an Android intent.**
The WebView is the fallback, not the plan.

This is the highest-value decision in the whole build on 1GB hardware:

| | WebView (old plan) | App intent (new plan) |
|---|---|---|
| Memory | 200-400MB while open | **0** — different process, ours can be backgrounded |
| Video decode | Software in a browser on a weak SoC | Hardware MediaCodec, native surface |
| D-pad | Mobile touch UI driven by a remote — bad | Built for remotes |
| WebView version risk | Fatal if stock WebView is stale | **Eliminated for YouTube entirely** |
| Code | UA spoof + JS + DOM storage config | One channel call |

### Implementation

`android/app/src/main/kotlin/.../MainActivity.kt` — no plugin, no dependency.
`getLaunchIntentForPackage` is the exact right API: it resolves the correct launch
activity itself and returns `null` when the app is absent, so it doubles as the
installed-check.

```kotlin
private val CHANNEL = "obsidian/apps"

override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        .setMethodCallHandler { call, result ->
            when (call.method) {
                "launchFirstAvailable" -> {
                    val pkgs = call.argument<List<String>>("packages") ?: emptyList()
                    val intent = pkgs.firstNotNullOfOrNull {
                        packageManager.getLaunchIntentForPackage(it)
                    }
                    if (intent != null) { startActivity(intent); result.success(true) }
                    else result.success(false)
                }
                else -> result.notImplemented()
            }
        }
}
```

`lib/services/app_launcher.dart`:

```dart
const _apps = MethodChannel('obsidian/apps');

// Ordered most-preferred first. The TV build has proper D-pad; the phone build
// is the usable fallback; Fire TV's costs nothing to try.
const youtubePackages = [
  'com.google.android.youtube.tv',
  'com.google.android.youtube',
  'com.amazon.firetv.youtube',
];

Future<bool> launchYouTubeApp() async {
  if (!Platform.isAndroid) return false;      // on web dev this always falls back
  return await _apps.invokeMethod<bool>(
    'launchFirstAvailable', {'packages': youtubePackages},
  ) ?? false;
}
```

Launcher tile:

```dart
onSelect: () async {
  if (await launchYouTubeApp()) return;                  // real app won
  Navigator.push(context, route(const YouTubeScreen())); // WebView fallback
}
```

### The WebView fallback (`youtube_screen.dart`) — build it, expect not to use it

Only reached when no YouTube package is installed. Keeps the original behaviour:
loads `https://m.youtube.com` full screen, JavaScript and DOM storage enabled,
hardware accelerated, back returns to Launcher, user agent spoofed to:
`Mozilla/5.0 (Linux; Android 9; Mobile) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36`

Dispose its controller on back-navigation. See the 1GB rules in Performance.

### Two things to know

1. **No `<queries>` manifest block needed** — package-visibility restrictions start at
   **targetSdk 30**, and we target 28. If anyone later raises targetSdk to 30+, package
   lookups start returning `null` silently and YouTube will appear "not installed". Add
   a `<queries>` block at that point, not before.
2. **Back from YouTube goes to the TV launcher, not to Obsidian.** That is Android's
   task behaviour for a handed-off app and we do not fight it.

The same channel makes the "More OTT Apps Coming Soon" row real whenever you want —
Netflix is `com.netflix.ninja` on TV — but that is not in scope now.

---

## Screen 4: Movies Home Screen (Main OTT UI)

### Visual Design
- Background: `#000000` pure black
- Surface/Cards overlay: `#df2531` at 45% opacity
- Primary accent: `#df2531` — buttons, highlights, active states, selected chips
- Primary text: `#ffffff`
- Secondary text: `#ffffff` at 65% opacity
- Font: Google Fonts — `Montserrat` for headings, `Open Sans` for body
- No light theme. Dark only.
- Overall feel: cinematic, cold, aggressive — premium TV experience

### Layout — Top to Bottom

**1. Top Bar**
- App logo left
- Search icon right
- Provider filter chips center: "All", "Netflix", "Prime", "Disney+", "Apple TV+"
- Chips are horizontally scrollable
- Selected chip highlighted in red
- Chips are real filters, backed by TMDB `with_watch_providers` (see API rule 4):
  - **"All"** — shows the cached rows. Zero calls.
  - **Any provider** — one `/discover` call the first time that chip is tapped, cached
    for the session. Tapping back and forth between chips after that is free.
  - Selecting a chip swaps the row content in place, keeping the hero. Do not rebuild
    the screen or reset scroll position.
- A chip with no configured ID in `constants/catalog.dart` renders disabled rather
  than firing a broken query.

**2. Hero Banner**
- Full width, 40% of screen height
- Shows backdrop image of trending movie/show
- Gradient overlay bottom-to-top so text is readable
- Shows: title, genre tags, rating, short description (2 lines max)
- Two buttons: "▶ Play" (white filled) and "+ My List" (dark outlined)
- Auto-scrolls through top 5 trending items every 5 seconds
- Smooth crossfade transition between items

**3. Content Rows — each row has:**
- Section label left-aligned (e.g. "Trending This Week", "Popular Movies", "Top Series")
- Horizontally scrollable poster cards
- Each card: poster image, title below, rating badge top-right
- Cards are 130px wide, 195px tall on mobile/web
- On hover/focus: scale up 1.08x, show a subtle white border

**4. Row Order** (each row fetches one row ahead of the viewport — see API rule 2):
- Trending This Week — free, shares the hero's `/trending/all/week` response
- **Netflix Originals** — `/discover/tv?with_networks=213`
- Popular Movies — `/movie/popular`
- Popular Series — `/tv/popular`
- Action & Adventure — `/discover/tv?with_genres=10759`
- More OTT Apps Coming Soon (static row with provider logos — decorative, no call)

Originals sits at position 2 deliberately: it is the row that makes the app look like
it has a real catalog, and it is above the fold on most screens.

**5. Bottom Navigation Bar**
- Icons + labels: Home, Series, Movies, Search, Settings
- Active tab highlighted in `#df2531`
- Custom designed — not the default Flutter BottomNavigationBar styling
- Slightly translucent dark background with blur effect

---

## Screen 5: Series Screen

- Same layout as Home but filtered to TV shows only
- Rows, each prefetched one ahead of the viewport like Home's:
  - Popular Series — `/tv/popular` → **already cached from Home, costs 0 calls**
  - Netflix Originals — `/discover/tv?with_networks=213` → **cached from Home, 0 calls**
  - Top Rated — `/tv/top_rated`
  - Drama — `/discover/tv?with_genres=18`
  - Comedy — `/discover/tv?with_genres=35`
  - Thriller — `/discover/tv?with_genres=9648` (Mystery — TV has no Thriller genre)
- Opening this tab and not scrolling costs **0 calls**

---

## Screen 6: Movies Screen

- Same layout as Home but filtered to movies only
- Rows, each lazy-loaded on scroll:
  - Popular Movies — `/movie/popular` → **already cached from Home, costs 0 calls**
  - Top Rated — `/movie/top_rated`
  - Action — `/discover/movie?with_genres=28`
  - Horror — `/discover/movie?with_genres=27`
  - Sci-Fi — `/discover/movie?with_genres=878`
- Opening this tab and not scrolling costs **0 calls**

---

## Screen 7: Search Screen

- Full screen search
- Search bar at top, autofocused on open
- Results appear as a grid (3 columns on wide, 2 on narrow)
- Each result card shows poster, title, year, type (Movie/TV)
- Empty state: show popular searches as static chips — hardcoded strings, no API call
- Debounced search — calls API 500ms after the user stops typing
- Results cached per query string, so retyping a query the user already searched this
  session costs nothing

---

## Screen 8: Detail Screen

- Hero backdrop image full width top half
- Gradient overlay
- Below: title, year, rating, runtime, genres
- Description paragraph
- Cast row (horizontal scroll) — read from `credits.cast[]` in the response you
  already have. Do **not** call `/movie/{id}/credits`.
- "▶ Play" button — this is where Merlin plugs in his source URL
- "Similar Titles" row at bottom — read from `similar.results[]` in the same response.
  Do **not** call `/movie/{id}/similar`.

The whole screen is one request:
`GET /{movie|tv}/{id}?append_to_response=credits,similar`. Tapping a Similar title
pushes a new Detail screen, which is one more request. Nothing else.

### PLAYBACK PLACEHOLDER — CLEARLY MARKED

In `player_screen.dart`, add this exact comment block so Merlin can find it immediately:

```dart
// ============================================================
// MERLIN: PLUG YOUR SOURCE URL IN HERE
// This WebView loads the playback source for the selected media.
// Replace the URL below with your stream embed source.
// The movieId and showTitle variables are available for you
// to construct dynamic URLs if your source supports it.
// Example: 'https://your-source.com/embed/$movieId'
// ============================================================
final String playbackUrl = 'about:blank'; // <-- REPLACE THIS
```

The player screen itself is a full-screen WebView that loads `playbackUrl`. Same user agent spoof as YouTube screen. Back button returns to Detail Screen.

---

## Screen 9: Settings Screen

- Dark card-based layout
- Options:
  - App version (static: "v1.0.0")
  - Clear cache button — calls `TmdbService.clearCache()`, which empties the session
    map from API rule 5. Next row that builds refetches.
  - About section
  - Placeholder for "Manage Sources" — Merlin will build this out later

---

## Animation Spec (Native Flutter Only — No Lottie)

All animations use Flutter's built-in animation controllers. No external animation packages.

**Splash Screen:**
- App name slides up from 30px below center — `SlideTransition`, 600ms, `Curves.easeOutCubic`
- Simultaneously fades in — `FadeTransition`, 600ms
- Red divider line expands from center outward — `AnimatedContainer` width 0 → 170px, 400ms delay, 300ms duration
- Tagline fades in last — `FadeTransition`, 300ms, after divider completes
- Total splash duration: 2.2 seconds then auto-navigate

**Launcher Screen (YouTube / Movies tiles):**
- Tiles slide in from bottom on screen enter — staggered, Tile 1 first then Tile 2, 80ms apart
- On focus: tile pulses once — scale 1.0 → 1.05 → 1.03, `AnimatedScale`, 200ms
- On press: tile compresses — scale 1.03 → 0.97, 100ms, then navigates

**Content Cards (Movie/Series posters):**
- On focus/hover: scale 1.0 → 1.08, `AnimatedScale`, 150ms, `Curves.easeOut`
- Unfocus: scale back 150ms
- Keep it snappy — TV remote moves fast, animations must not lag behind input

**Hero Banner:**
- Crossfade between items — `AnimatedSwitcher`, 500ms, `Curves.easeInOut`
- Auto-scroll every 5 seconds

**Screen Transitions:**
- All screen pushes use a custom `PageRouteBuilder`
- New screen slides in from right, 300ms, `Curves.easeOutCubic`
- Back navigation slides out to right

**Loading States:**
- Shimmer effect on all cards while TMDB data fetches
- Never show blank white or empty space

---



Flutter web and Android handle focus differently. Implement the following:

- Wrap all interactive elements in `Focus` widgets
- Use `FocusTraversalGroup` to define navigation zones
- Arrow keys must move focus between cards in content rows
- Enter/OK key must trigger the focused element's action
- Escape / Back must go to previous screen
- Use `RawKeyboardListener` or `HardwareKeyboard` (Flutter 3.x) to catch remote key events
- Test this carefully — it is the most TV-specific requirement

---

## Performance Requirements

Target is the confirmed device above: **Android 9 (API 28), 4 core, 8GB storage, RAM
unverified.**

**Budget for 1GB RAM, not 2GB.** The About screen shows 8GB internal storage, and 8GB
boards are near-universally paired with 1GB — 2GB configs ship with 16GB. Treat 1GB as
the number until `/proc/meminfo` says otherwise.

That budget has one hard consequence: **never hold a WebView and the Flutter UI in
memory at the same time.** A WebView on `m.youtube.com` alone can take 200-400MB. So:

- Dispose the YouTube `WebViewController` on back-navigation. Do not keep it warm.
- Dispose the player `WebViewController` when leaving Detail. Do not keep it warm.
- Never stack Movies UI *behind* a live WebView — pop the route, don't push over it.

Remaining rules:

- Lazy load all images — use `cached_network_image` package
- Lazy load all rows — a row that has not scrolled into view has not been fetched
- Never refetch — every call goes through the session cache in `tmdb_service.dart`
- One TMDB page (20 items) per row is enough for a horizontal row. Do not paginate
  rows; a row nobody scrolls to the end of does not need page 2. Grid search results
  paginate on scroll.
- Dispose WebView controllers properly when navigating away
- No heavy animations on list items — keep scroll at 60fps
- Use `const` constructors everywhere possible in Flutter

---

## pubspec.yaml Dependencies

```yaml
dependencies:
  flutter:
    sdk: flutter
  webview_flutter: ^4.4.0
  http: ^1.1.0
  cached_network_image: ^3.3.0
  google_fonts: ^6.1.0
  provider: ^6.1.0
  shimmer: ^3.0.0        # loading skeleton effect

dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: ^3.0.0
```

---

## Build Commands

**Run on web (development):**
```bash
flutter run -d chrome
```

**Build Android APK (for TV sideload):**
```bash
flutter build apk --release --target-platform android-arm,android-arm64
```
APK output location: `build/app/outputs/flutter-apk/app-release.apk`

**Install via ADB (optional, if ADB available):**
```bash
adb install build/app/outputs/flutter-apk/app-release.apk
```

---

## AndroidManifest.xml Requirements

- Internet permission: `<uses-permission android:name="android.permission.INTERNET"/>`
- Full screen, no title bar, no status bar
- Landscape orientation locked
- Include both launcher categories:
  ```xml
  <category android:name="android.intent.category.LEANBACK_LAUNCHER"/>
  <category android:name="android.intent.category.LAUNCHER"/>
  ```
- Hardware acceleration enabled: `android:hardwareAccelerated="true"`

---

## What Merlin Does Himself (Do Not Build These)

1. Replace `about:blank` in `player_screen.dart` with his own stream source URL
2. Replace `YOUR_TMDB_API_KEY_HERE` with his actual free TMDB API key (obtained from themoviedb.org)
3. Optionally add more provider filter chips as he finds more sources

---

## Final Notes for Claude Code

- Build every file completely. No placeholders except the two explicitly marked above.
- Every screen must be navigable and visually complete.
- The app should feel premium on first launch — cinematic, smooth, dark.
- Prioritize web compatibility first since that is the development environment.
- Android TV compatibility is the final deployment target.
- If any package version conflicts arise, resolve them — do not leave unresolved dependency errors.
- The shimmer loading effect must appear while TMDB data is fetching — never show a blank white screen.
