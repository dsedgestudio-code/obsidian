# OBSIDIAN OS — Complete Master Spec for Claude Code

## What This Is

Obsidian is not a streaming app. It is a full smart TV operating system
built on top of Android. It replaces the TV's native launcher entirely.
When the TV boots, Obsidian is what the user sees. It controls content,
system health, privacy, and the entire user experience from boot to sleep.

It has five pillars:
1. SENTINEL — System Intelligence and Health Monitoring
2. ORACLE — Content Intelligence and Taste Learning
3. FORGE — System Control and App Management
4. AURA — Experience Layer (Ambient, Weather, Sound, Themes)
5. SHIELD — Privacy and Security

---

## Core Identity

- App name: Obsidian OS
- Package: `com.obsidian.os`
- Framework: Flutter
- Language: Dart
- Minimum SDK: API 23 (Android 6)
- Target SDK: API 28
- Build: ARM64 only — `flutter build apk --release --target-platform android-arm64 --split-per-abi`
- APK target size: under 35MB
- Dark only — no light theme ever

---

## Design System

| Token | Value |
|---|---|
| Background | `#000000` |
| Surface | `#0a0a0a` |
| Card | `#111111` |
| Obsidian Red | `#df2531` |
| Red 45% | `#df2531` at 0.45 opacity |
| White | `#ffffff` |
| Text Primary | `#ffffff` |
| Text Secondary | `#ffffff` at 0.65 opacity |
| Text Dim | `#ffffff` at 0.35 opacity |
| Success | `#22c55e` |
| Warning | `#f59e0b` |
| Error | `#ef4444` |
| YouTube Red | `#ff0000` |
| Sentinel Blue | `#3b82f6` |
| Oracle Purple | `#8b5cf6` |

Fonts:
- Display/Headings: Montserrat (variable weight)
- Body/UI: Open Sans (variable weight)
- Monospace (for data/stats): JetBrains Mono

Glass morphism pattern used throughout:
```dart
decoration: BoxDecoration(
  color: Colors.white.withOpacity(0.05),
  borderRadius: BorderRadius.circular(12),
  border: Border.all(color: Colors.white.withOpacity(0.08)),
  boxShadow: [BoxShadow(color: accentColor.withOpacity(0.15),
    blurRadius: 20, spreadRadius: -5)],
)
```

---

## Launcher Declaration

AndroidManifest.xml must include:
```xml
<uses-permission android:name="android.permission.INTERNET"/>
<uses-permission android:name="android.permission.ACCESS_WIFI_STATE"/>
<uses-permission android:name="android.permission.ACCESS_NETWORK_STATE"/>
<uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>

<intent-filter>
  <action android:name="android.intent.action.MAIN"/>
  <category android:name="android.intent.category.HOME"/>
  <category android:name="android.intent.category.DEFAULT"/>
  <category android:name="android.intent.category.LEANBACK_LAUNCHER"/>
  <category android:name="android.intent.category.LAUNCHER"/>
</intent-filter>
```

Back button on home screen does nothing.
Override to show: "Hold to exit Obsidian" — hold 2 seconds to confirm exit.

---

## File Structure

```
lib/
├── main.dart
├── app.dart
├── constants/
│   ├── app_colors.dart
│   ├── app_theme.dart
│   └── api_constants.dart
├── models/
│   ├── movie.dart
│   ├── tv_show.dart
│   ├── yt_video.dart
│   ├── yt_channel.dart
│   ├── watch_entry.dart          # continue watching record
│   ├── system_snapshot.dart      # sentinel data point
│   └── taste_profile.dart        # oracle profile
├── services/
│   ├── tmdb_service.dart
│   ├── piped_service.dart
│   ├── innertube_service.dart
│   ├── settings_service.dart
│   ├── sentinel_service.dart     # system monitoring
│   ├── oracle_service.dart       # taste tracking
│   ├── weather_service.dart      # open-meteo
│   └── sound_service.dart        # UI audio
├── providers/
│   ├── home_provider.dart
│   ├── sentinel_provider.dart
│   └── oracle_provider.dart
├── screens/
│   ├── boot/
│   │   └── boot_screen.dart
│   ├── home/
│   │   ├── home_screen.dart
│   │   ├── quick_settings_panel.dart
│   │   └── ambient_screen.dart
│   ├── youtube/
│   │   ├── youtube_home_screen.dart
│   │   ├── youtube_search_screen.dart
│   │   ├── youtube_player_screen.dart
│   │   └── youtube_channel_screen.dart
│   ├── movies/
│   │   ├── movies_home_screen.dart
│   │   ├── movies_search_screen.dart
│   │   ├── movie_detail_screen.dart
│   │   └── player_screen.dart
│   ├── free_films/
│   │   └── free_films_screen.dart
│   ├── live_tv/
│   │   └── live_tv_screen.dart
│   ├── forge/
│   │   ├── apps_screen.dart
│   │   └── files_screen.dart
│   ├── sentinel/
│   │   └── sentinel_dashboard.dart
│   ├── oracle/
│   │   └── oracle_dashboard.dart
│   └── settings/
│       ├── settings_screen.dart
│       └── diagnostics_screen.dart
├── widgets/
│   ├── home/
│   │   ├── status_bar.dart
│   │   ├── hero_banner.dart
│   │   ├── content_row.dart
│   │   ├── app_tile.dart
│   │   └── system_dock.dart
│   ├── shared/
│   │   ├── media_card.dart
│   │   ├── glass_card.dart
│   │   ├── shimmer_loader.dart
│   │   └── error_widget.dart
│   └── sentinel/
│       ├── live_graph.dart
│       └── stat_gauge.dart
```

---

## BOOT SCREEN

Triggered on every cold launch.

Sequence (total 2.5 seconds):
1. Pure black — 200ms
2. OBSIDIAN wordmark slides up from 30px below center + fades in — 600ms, `Curves.easeOutCubic`
3. Red divider line expands center outward — 400ms delay, 300ms duration
4. Tagline "YOUR WORLD. YOUR SCREEN." fades in — 200ms delay after line
5. Sentinel, Oracle, Forge, Aura badges fade in below tagline one by one — 80ms stagger each
6. Entire screen fades out — 300ms
7. Home screen assembles

Use the existing splash SVG asset for the wordmark.
Boot screen runs every launch — not just first launch.

---

## HOME SCREEN

### Status Bar (always visible, height 44px)

Left section:
- OBSIDIAN wordmark in `#df2531`, Montserrat, 11px, letter-spacing 3

Center section:
- Day of week + date: "Mon, 31 Aug" in Text Primary, Open Sans 12px

Right cluster (left to right):
- Weather: temperature + condition icon (from weather service)
- Network speed: live download speed "↓ 45 Mbps" updates every 3 seconds
- WiFi bars: 4-bar icon reflecting actual signal strength
- RAM indicator: "RAM 1.2GB" in Text Secondary
- Live clock: "21:47:33" updates every second, Montserrat Medium

Status bar background: `#000000` with a very subtle bottom border `#df2531` at 15% opacity.

### Hero Banner (height: 42% of screen)

Full width. Data from TMDB `/trending/all/week`.

Layers bottom to top:
1. Backdrop image — full cover, hardware accelerated
2. Ken Burns effect — slow zoom 100% to 108% over 12 seconds using AnimationController
3. Gradient overlay — transparent top, 85% black at bottom
4. Content overlay:
   - Genre chips top-left (max 3)
   - Title: Montserrat Bold 28px
   - Rating star + score, year, runtime on one line
   - Description: 2 lines max, Open Sans 13px, Text Secondary
   - Two buttons: "▶ Watch Now" (white filled, black text) and "+ My List" (outlined white)
5. Progress dots bottom-center — one per banner item

Auto-rotates every 10 seconds. Crossfade transition 600ms.
5 items total. Loops continuously.

### Primary App Tiles Row

5 tiles in a horizontal row, equal width, height 110px.

Each tile:
- Glass morphism card
- Icon centered (40px)
- Label below icon (Open Sans 12px, Text Primary)
- Sub-label below label (Open Sans 10px, Text Dim) — status text
- Colored bottom glow — 3px line in tile accent color
- On focus: scale 1.06x, glow intensifies, subtle shadow lifts

| Tile | Icon | Accent | Sub-label |
|---|---|---|---|
| YouTube | YT play logo | `#ff0000` | "Trending now" |
| Movies | Film reel | `#df2531` | "10,000+ titles" |
| Free Films | Archive icon | `#f59e0b` | "Public domain" |
| Live TV | Antenna | `#3b82f6` | "Configure in Settings" or channel count |
| More Apps | Grid icon | `#8b5cf6` | "X apps installed" |

### Content Rows

Each row: section label left-aligned in `#df2531` uppercase 10px letter-spacing 2, then horizontal scroll of media cards.

Row order:
1. For You (Oracle-powered, empty until 5+ items watched)
2. Continue Watching — Movies (separate from YouTube)
3. Continue Watching — YouTube (separate from Movies)
4. Trending This Week
5. Popular Movies
6. Popular Series
7. Pakistani Classics (YouTube Piped search)
8. New Releases

Continue Watching cards show a red progress bar at bottom of thumbnail.
Each card: 130px wide, 195px tall, poster image, title below, rating badge.
On focus: scale 1.08x, 150ms, `Curves.easeOut`.

### System Dock (always visible, height 56px)

10 icons horizontal row. Background `#0a0a0a`.

| Icon | Label | Action |
|---|---|---|
| WiFi | Signal% | `android.settings.WIFI_SETTINGS` Intent |
| Display | Brightness | `android.settings.DISPLAY_SETTINGS` Intent |
| Sound | Volume | `android.settings.SOUND_SETTINGS` Intent |
| Apps | Count | Navigate to Forge Apps screen |
| Files | Free GB | Navigate to Forge Files screen |
| 🔴 Sentinel | RAM% | Navigate to Sentinel Dashboard |
| 🟣 Oracle | Watch hrs | Navigate to Oracle Dashboard |
| ⚙ Settings | — | Navigate to Settings |
| 💤 Sleep | — | `android.intent.action.SCREEN_OFF` Intent |
| 🔄 Restart | — | Confirm dialog then `PowerManager` reboot |

Each icon shows a tiny live stat underneath it.
On focus: icon scales 1.1x, accent color glow appears.

### Quick Settings Panel

Triggered by: long press OK on home screen, or dedicated remote button if mappable.
Slides in from right edge. Width 320px. Full height. Background glass morphism.
Dismisses on back button or focus leaving panel.

Contents top to bottom:
- WiFi toggle + current SSID + signal strength bar
- Volume slider with live audio visualization (small waveform)
- Brightness slider
- Sleep timer: Off, 30min, 1hr, 2hr — D-pad selectable chips
- Do Not Disturb toggle
- Current IP address (monospace, selectable)
- ADB WiFi toggle — enables wireless debugging
- PIN Lock toggle

### Ambient Mode

Triggers after 5 minutes of no remote input.
Any button press returns to home instantly.

Three modes (user selects in Settings → Aura):

**Cinema mode (default):**
- Full screen TMDB backdrop images
- Ken Burns slow zoom on each
- Movie title + year bottom-left, thin white Montserrat
- Large clock centered top-right
- Crossfade every 20 seconds

**Minimal mode:**
- Pure black background
- Time: Montserrat Thin 96px centered
- Date below: Open Sans 18px Text Secondary
- Nothing else

**Art mode:**
- Public domain paintings from WikiArt or Met Museum open API
- Painting title + artist bottom-left
- Crossfade every 30 seconds

---

## PILLAR 1: SENTINEL — System Intelligence

### SentinelService

Runs as a persistent background service started at app launch.
Polls every 3 seconds. Stores snapshots every 5 minutes for graphing.

Data collected:
```dart
class SystemSnapshot {
  final DateTime timestamp;
  final int ramFreeBytes;
  final int ramTotalBytes;
  final double cpuLoadPercent;       // estimated from process timing
  final int storageFreeBytes;
  final int storageTotalBytes;
  final int wifiSignalDbm;
  final double networkSpeedMbps;     // measured via 50KB ping to 8.8.8.8
  final int networkLatencyMs;
  final double cpuTempCelsius;       // if accessible via /sys/class/thermal
}
```

RAM reading:
```dart
final info = await ProcessInfo.currentRss; // dart:io
// Also read /proc/meminfo via File for total/free
```

Storage reading:
```dart
final dir = await getApplicationDocumentsDirectory();
final stat = await dir.stat();
// Use statvfs equivalent via path_provider + dart:io
```

Network speed: download 50KB from `https://speed.cloudflare.com/__down?bytes=51200`
every 30 seconds. Measure time. Calculate Mbps.

### Automatic Actions

RAM below 300MB free:
- Log the event
- Call `SystemChannels.platform.invokeMethod('SystemNavigator.pop')` on any non-essential cached screen
- Show 2-second toast: "Memory optimized" — auto-dismisses
- Never interrupt active playback

WiFi drops (signal goes to 0 or network unreachable):
- Show non-blocking overlay on current screen: "Reconnecting..." with spinner
- Retry connectivity check every 2 seconds
- Auto-dismiss overlay when reconnected
- Log reconnection time

CPU load above 85% for 30+ seconds:
- Reduce status bar update frequency from 1s to 5s
- Show "⚡ High load" badge on status bar
- Dim display by 10% via brightness API
- Auto-restore when CPU drops below 60%

Storage above 90% full:
- Show persistent gentle warning card on home screen
- One-tap "Clean up" button that clears app cache and TMDB image cache
- Never auto-delete user data

TV on for 6 hours continuously:
- Show dismissable notification: "Obsidian has been running for 6 hours"
- Suggest sleep timer

Burn-in prevention:
- Every 8 minutes of static screen: shift all pixel values by 2 via ColorFilter
- Imperceptible to human eye
- Logs when applied

### Sentinel Dashboard Screen

Full screen. Navigate from dock.

Layout:
- Header: "SENTINEL" in Sentinel Blue, Montserrat Bold
- Sub: "System Intelligence · Last updated Xs ago"

Sections:
1. RAM graph — live line chart, last 30 minutes, blue line on dark background
2. Network speed graph — live line chart, last 30 minutes, teal line
3. CPU gauge — circular gauge 0-100%
4. Storage breakdown — horizontal bar: used (red) vs free (gray)
5. System stats grid:
   - Uptime since boot
   - Obsidian session time
   - Panel hours today (tracked since Obsidian install)
   - Network: current speed, latency, packet loss estimate
   - WiFi: SSID, signal dBm, channel if readable
6. Event log — last 20 Sentinel actions with timestamps

All graphs use `fl_chart` package.
All data stored locally in `shared_preferences` as JSON arrays (capped at 360 entries per metric = 30 hours at 5-min intervals).

---

## PILLAR 2: ORACLE — Content Intelligence

### OracleService

Tracks every content interaction. Purely local. Never leaves device.

```dart
class WatchEntry {
  final String id;               // TMDB ID or YouTube videoId
  final String title;
  final String section;          // 'youtube', 'movies', 'free_films'
  final String? posterUrl;
  final List<String> genres;
  final String? language;
  final int? year;
  final DateTime startedAt;
  final int durationWatchedSeconds;
  final int? totalDurationSeconds;
  final bool completed;          // true if watched >95%
}
```

Persisted in `shared_preferences` as JSON.
Max 1000 entries — evict oldest beyond that.

### Taste Profile Generation

Computed locally from WatchEntry history. Recomputed every time a new entry is added.

```dart
class TasteProfile {
  final Map<String, int> genreScores;      // genre → watch count
  final Map<String, int> languageScores;   // language → watch count
  final Map<int, int> hourScores;          // hour of day → watch count
  final Map<int, int> dayScores;           // day of week → watch count
  final double completionRate;             // 0.0 to 1.0
  final String topSection;                 // most used section
  final List<String> topGenres;            // top 3 genres
}
```

### For You Row

Only appears on home screen after 5+ WatchEntries exist.
Uses top genres from TasteProfile to query TMDB:
```
GET /discover/movie?with_genres={topGenreId}&sort_by=popularity.desc
```
Results shown as standard media cards.
Row label: "For You" with Oracle purple accent.

### Continue Watching — Two Distinct Lists

**Movies Continue Watching:**
- Stores: TMDB ID, type (movie/tv), title, poster URL, watch position in seconds, total duration, last watched timestamp
- Shows if: position > 30 seconds and completion < 95%
- Progress bar: red, exact percentage
- On resume: player opens at stored position
- Long press: "Remove from Continue Watching" option
- Auto-removes at 95% completion

**YouTube Continue Watching:**
- Stores: videoId, title, thumbnail URL, channel name, watch position in seconds, total duration
- Same behavior as Movies list
- Completely separate row on home screen
- Never mixed with Movies list

### Oracle Dashboard Screen

Full screen. Navigate from dock.

Layout:
- Header: "ORACLE" in Oracle Purple
- Sub: "Content Intelligence · {total} titles watched"

Sections:
1. Watch time this week — bar chart by day
2. Completion rate — large percentage with label "of titles finished"
3. Top genres this month — horizontal bar chart
4. Peak viewing hours — 24-bar chart showing activity by hour
5. Top section — "You spend most time in: Movies"
6. Recent history — scrollable list of last 20 WatchEntries with completion %
7. Full history — "View all X titles" → opens paginated full history screen

Weekly Digest:
Every Sunday at first app launch of the day, show a full-screen card:
"Your Week in Obsidian"
- Total watch time
- Titles completed
- Top genre
- Most active day
- One recommendation based on top genre
Dismissable with back button. Never shows again until next Sunday.

---

## PILLAR 3: FORGE — System Control

### Apps Screen

Grid of all installed Android apps.
Data via `device_apps` package: `DeviceApps.getInstalledApplications(includeSystemApps: false)`.

Layout:
- Search bar at top — filters by name, 300ms debounce
- Category chips: All, Media, Games, Utilities
- 4-column grid on TV
- Each app: icon (48px), name below (10px), last opened date if available

On app focus:
- Scale 1.08x
- Show tooltip: app name, version, size

On app select:
- Launch app via `DeviceApps.openApp(packageName)`

Long press on app:
- Options panel: Open, App Info (Settings intent), Uninstall

APK Sideloader button in top-right of Apps screen:
- Opens file browser filtered to .apk files
- Selects APK
- Triggers install intent

### Files Screen

Full file browser. Uses `path_provider` + `dart:io` for navigation.

Roots:
- Internal Storage: `/storage/emulated/0/`
- USB drives: `/storage/` subdirectories excluding `emulated`

Features:
- Folder navigation with breadcrumb trail
- Sort by: name, date, size
- File type icons: video (play icon), APK (Android icon), image (photo icon), other (document icon)
- On video file tap: open in VLC via Android Intent `action_view`, type `video/*`
- On APK tap: trigger install intent
- On image tap: open in system image viewer
- Bookmarks: pin frequently used folders (stored in shared_preferences)
- Storage bar at top showing used/free

---

## PILLAR 4: AURA — Experience Layer

### Weather Service

API: Open-Meteo — completely free, no key required.
```
GET https://api.open-meteo.com/v1/forecast
  ?latitude={lat}&longitude={lon}
  &current=temperature_2m,weather_code
  &timezone=auto
```

City coordinates stored in Settings → Aura → City.
Default: Karachi (24.8607, 67.0011).
Updates every 30 minutes.
Cached in memory — never hits API more than twice per hour.

Weather codes mapped to icons:
- 0: ☀️ Clear
- 1,2,3: 🌤 Partly cloudy
- 45,48: 🌫 Foggy
- 51-67: 🌧 Rainy
- 71-77: ❄️ Snow
- 80-82: 🌦 Showers
- 95+: ⛈ Thunderstorm

### Sound Service

Using `audioplayers` package.
All sounds generated as short sine wave tones — no audio files needed.
Volume independent of TV volume (uses AudioManager.STREAM_SYSTEM).

| Event | Frequency | Duration |
|---|---|---|
| D-pad focus change | 800Hz | 20ms |
| Select/Enter | 600Hz | 30ms |
| Back | 400Hz | 40ms |
| Section open | 500-700Hz sweep | 60ms |
| Error | 300Hz | 80ms |
| Notification | 900-700Hz sweep | 100ms |

All sounds toggleable in Settings → Aura → Sound Effects.
Volume slider: 0-100%, default 30%.

### Dynamic Time-Based Theming

Background color shifts subtly based on time of day:
- 06:00-11:00 Morning: `#000000` with barely perceptible cool blue tint (3% blue overlay)
- 11:00-18:00 Day: pure `#000000`
- 18:00-22:00 Evening: `#000000` with barely perceptible warm tint (2% red overlay)
- 22:00-06:00 Night: pure `#000000`, status bar clock dims to 70% opacity

Transition between states: gradual over 10 minutes using AnimationController.

---

## PILLAR 5: SHIELD — Privacy and Security

### PIN Lock (Optional)

Disabled by default. User enables in Settings → Shield → PIN Lock.

Setup flow:
- Enter 4-digit PIN
- Confirm PIN
- PIN stored as SHA-256 hash in shared_preferences — never plain text

Lock behavior:
- PIN prompt appears on cold launch if enabled
- Wrong PIN: shake animation, increment failure counter
- 5 wrong PINs: 30-minute lockout with countdown visible
- Forgot PIN: reset via factory reset warning dialog

Separate Content PIN (optional):
- Different PIN for Movies section specifically
- Useful for restricting access to content

### Private Session Mode

Toggle in Quick Settings panel or Settings → Shield.
When active:
- "🔒 PRIVATE" badge appears on status bar in dim red
- Oracle tracking paused — no WatchEntries recorded
- Continue Watching updates paused
- All other features work normally
- Ends when: toggled off, or TV restarts

### Data Transparency Screen

Settings → Shield → Data Transparency.

Shows:
- Every API endpoint Obsidian calls, with last-called timestamp
- What data is stored locally (list of shared_preferences keys with descriptions)
- Total local storage used by Obsidian data
- "Delete All My Data" button — clears all shared_preferences, all Oracle history, all Sentinel logs, all Continue Watching data
- Confirmation required before deletion
- Zero telemetry statement: "Obsidian never sends data to any server. All data stays on this device."

---

## YOUTUBE SECTION

(Complete spec in OBSIDIAN_YOUTUBE_SPEC.md — unchanged)

Summary:
- Piped API for all browse/search UI
- YouTube Data API v3 for video playback URL
- Full screen WebView for playback: `https://www.youtube.com/embed/{videoId}?autoplay=1`
- Spoofed user agent
- Ad domain blocklist on WebView
- D-pad navigable throughout
- No Shorts, no comments, no login

YouTube Continue Watching: tracked separately from Movies.

---

## MOVIES SECTION

(Base spec in MEDIALAUNCHER_SPEC.md — with updates below)

Summary:
- TMDB API for all metadata
- vidsrc.to embed as playback source (configurable in Settings)
- Ad domain blocklist on WebView
- JavaScript ad element injection on page load
- Movies Continue Watching: tracked separately from YouTube

Source template system unchanged from existing implementation.
PlayerScreen unchanged from existing implementation.
SettingsService unchanged.

---

## FREE FILMS SECTION

Internet Archive API.
Base query:
```
GET https://archive.org/advancedsearch.php
  ?q=mediatype:movies+AND+licenseurl:*creativecommons*
  &fl[]=identifier,title,year,description,thumb
  &output=json&rows=50&sort[]=downloads+desc
```

Category chips:
- All Free Films
- Pakistani Classics (query: `subject:"Pakistani film" OR subject:"Lollywood"`)
- Classic Hollywood (query: `subject:"feature films" AND year:[1920 TO 1970]`)
- Documentaries (query: `subject:"documentary"`)
- Animation (query: `subject:"animation"`)

Playback: load `https://archive.org/embed/{identifier}` in full screen WebView.
Ad blocklist applied to WebView.

---

## LIVE TV SECTION

IPTV via M3U playlist URL.
User configures M3U URL in Settings → Live TV → Playlist URL.

If not configured: show setup screen with instructions.
If configured: parse M3U, show channel grid with:
- Channel logo (from M3U LOGO tag)
- Channel name
- Group/category

Channel tap: pass stream URL to VLC via Android Intent or flutter_vlc_player.

M3U parsing: pure Dart, no package needed.
```dart
// Parse #EXTINF lines for metadata
// Parse http/https lines for stream URLs
```

---

## DIAGNOSTICS SCREEN

12 checks. Run on demand from Settings or dock About icon.

Checks in order:
1. WebView version — parse Chrome major from user agent, pass if 80+
2. Network connectivity — GET 8.8.8.8, pass if under 200ms
3. TMDB API — lightweight call with stored key, pass if 200
4. YouTube API — lightweight call with stored key, pass if 200
5. Piped API — GET trending, pass if 200
6. vidsrc reachability — HEAD request, pass if responds
7. VLC initialization — init controller, pass if no exception
8. Available RAM — pass if over 512MB free
9. Android API level — pass if 23+
10. Storage space — pass if over 100MB free
11. Internet speed — 500KB download, pass if over 2Mbps
12. Hardware acceleration — WebView color test, pass if supported

UI: each check appears inline as it completes.
✓ green / ⚠ yellow / ✗ red.
Fix instruction below each failed item.
Bottom: "X passed · X warnings · X failed"
Share Report button: copies full plain text to clipboard.

---

## SETTINGS SCREEN

Sections:

**Keys**
- TMDB API key (masked display, tap to edit)
- YouTube Data API v3 key (masked display, tap to edit)

**Playback**
- Source template (vidsrc format)
- Live TV M3U playlist URL

**Region**
- Watch region (2-letter code)
- Detect providers button

**Aura**
- Ambient mode style: Cinema / Minimal / Art
- Sound effects toggle + volume slider
- Weather city (default: Karachi)
- Dynamic theming toggle

**Shield**
- PIN lock toggle + setup
- Content PIN toggle + setup
- Private session quick toggle
- Data transparency screen link

**Storage**
- Cached TMDB responses count
- Oracle history entries count
- Sentinel log entries count
- Clear all cache button
- Delete all data button (with confirmation)

**About**
- App version: v1.0.0
- Build target: Android API 28
- Run diagnostics link
- Zero telemetry statement

---

## DEPENDENCIES

```yaml
dependencies:
  flutter:
    sdk: flutter

  # Content
  webview_flutter: 4.4.0
  flutter_vlc_player: 7.4.1
  video_player: 2.8.0

  # Data
  http: 1.1.0
  cached_network_image: 3.3.0
  shared_preferences: 2.2.2

  # UI
  google_fonts: 6.1.0
  shimmer: 3.0.0
  fl_chart: 0.66.0

  # System
  device_info_plus: 10.1.0
  path_provider: 2.1.2
  connectivity_plus: 5.0.2
  device_apps: 2.2.0
  android_intent_plus: 4.0.3
  audioplayers: 5.2.1

  # State
  provider: 6.1.2

dev_dependencies:
  flutter_test:
    sdk: flutter
  flutter_lints: 3.0.0
```

Pin ALL versions exactly — no caret (^) on any package.

---

## PERFORMANCE RULES

- `ListView.builder` everywhere — never `ListView` with children array
- `cached_network_image` for every remote image
- Image cache max 50MB — set in main.dart: `PaintingBinding.instance.imageCache.maximumSizeBytes = 50 * 1024 * 1024`
- Dispose every WebViewController immediately on navigation away
- Dispose every VlcPlayerController immediately on navigation away
- `const` constructors everywhere possible
- Sentinel service polls every 3 seconds — use `Timer.periodic`, never `while(true)` with sleep
- Oracle writes to shared_preferences on background isolate — never on main thread
- All network calls wrapped in try/catch with 8 second timeout
- Never show blank screen — shimmer for loading, error widget with retry for failures
- D-pad focus: every interactive element wrapped in `Focus` widget with visible focus indicator (2px white border)
- Back button: every screen handles back correctly — never traps the user

---

## BUILD AND DEPLOY

Development (web):
```bash
flutter run -d chrome
```

Production (TV):
```bash
flutter build apk --release \
  --target-platform android-arm64 \
  --split-per-abi \
  --dart-define=flutter.inspector.structuredErrors=false
```

Install via USB:
- Copy `app-arm64-v8a-release.apk` to USB drive
- Open Files screen in Obsidian (or use TV file manager)
- Tap APK to install

Set as default launcher:
- Android will prompt on first launch to set default HOME app
- Select Obsidian
- Select "Always"
- TV now boots directly into Obsidian OS

---

## WHAT MERLIN FILLS IN HIMSELF

1. TMDB API key — from themoviedb.org/settings/api
2. YouTube Data API v3 key — from console.cloud.google.com
3. Playback source template — configured in Settings → Playback
4. Live TV M3U URL — configured in Settings → Live TV
5. Weather city — default is Karachi, change in Settings → Aura

Everything else is built and works out of the box.
