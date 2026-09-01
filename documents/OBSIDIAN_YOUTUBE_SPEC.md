# Obsidian — YouTube Section Spec for Claude Code

## Overview

Rebuild the entire YouTube section of Obsidian from scratch. This is a
fully custom YouTube frontend that feels identical to the real YouTube
app. It uses no official YouTube API key and has no quota limits.

This spec is separate from the Movies section spec. The YouTube section
has its own distinct color system, font, and design language. Do not
mix Movies section styling into this section.

---

## Data Sources

**Primary:** Piped API
- Base URL: `https://pipedapi.kavin.rocks`
- No API key required
- No authentication required

**Fallback:** YouTube Innertube API
- URL: `https://www.youtube.com/youtubei/v1`
- No API key required
- Triggers automatically if Piped returns an error or times out after 3 seconds
- Every Innertube request body must include:
```json
{
  "context": {
    "client": {
      "clientName": "WEB",
      "clientVersion": "2.20240101.00.00"
    }
  }
}
```

**Fallback logic:**
```dart
try {
  final result = await PipedService.fetch(endpoint).timeout(Duration(seconds: 3));
  return result;
} catch (_) {
  return await InnertubeService.fetch(equivalent_endpoint);
}
```

---

## Design System — YouTube Section Only

Match real YouTube dark mode exactly:

| Element | Color |
|---|---|
| Background | `#0F0F0F` |
| Top bar | `#212121` |
| Card background | `#0F0F0F` |
| Primary text | `#FFFFFF` |
| Secondary text | `#AAAAAA` |
| Accent / active | `#FF0000` |
| Chip selected | white background, black text |
| Chip unselected | transparent, `#AAAAAA` border and text |
| Duration badge | black `70%` opacity, white text |

**Font:** Roboto — YouTube's actual font. Import via Google Fonts package.
`GoogleFonts.roboto()`

**Border radius:** 8px on video cards, 20px on filter chips.

---

## File Structure

```
lib/screens/youtube/
├── youtube_home_screen.dart
├── youtube_search_screen.dart
├── youtube_player_screen.dart
└── youtube_channel_screen.dart

lib/services/
├── piped_service.dart
└── innertube_service.dart

lib/models/
├── yt_video.dart
└── yt_channel.dart

lib/widgets/youtube/
├── yt_video_card.dart
├── yt_filter_chip_row.dart
├── yt_top_bar.dart
└── yt_player_controls.dart
```

---

## Models

### YtVideo
```dart
class YtVideo {
  final String videoId;
  final String title;
  final String thumbnailUrl;
  final String channelName;
  final String channelId;
  final String viewCount;
  final String uploadedDate;
  final int durationSeconds;
}
```

### YtChannel
```dart
class YtChannel {
  final String channelId;
  final String name;
  final String bannerUrl;
  final String avatarUrl;
  final String subscriberCount;
  final List<YtVideo> videos;
}
```

---

## Screen 1: YouTube Home Screen

**Piped endpoint:** `GET /trending?region=US`

**Layout top to bottom:**
1. Top bar — YouTube logo (red wordmark) left, search icon right
2. Filter chips row — horizontal scroll, no wrap:
   - All, Videos, Music, Gaming, News, Sports, Technology
   - Selected chip: white background, black text
   - Unselected: gray border, gray text
3. Video card grid — 2 columns on TV/wide, 1 column on narrow
4. Infinite scroll — on reaching last 4 cards, fetch next page

**Video card layout:**
- Thumbnail 16:9 ratio, full card width
- Duration badge: bottom-right corner of thumbnail, black 70% opacity background, white Roboto text, 4px padding, 4px border radius
- Below thumbnail: channel avatar left (32px circle), title right (2 lines max, white, 14sp Roboto Medium), channel name below title (gray, 12sp), view count + upload date below channel name (gray, 12sp)
- Card tap → opens YouTube Player Screen
- Channel avatar tap → opens YouTube Channel Screen

**Loading state:**
- Shimmer on all cards while Piped data fetches
- Never show blank or white screen

**Empty/error state:**
- Centered icon, "Couldn't load videos", retry button
- Retry button D-pad focusable

---

## Screen 2: YouTube Search Screen

**Opens from:** search icon tap on home top bar

**Layout:**
- Search bar full width at top, autofocused on open, Roboto font
- Filter chips below: All, Videos, Channels, Playlists
- Results as vertical list of video cards (same format as home)
- Empty state: show 5 suggested search terms as tappable chips

**Search behavior:**
- 800ms debounce — only fires API call 800ms after user stops typing
- Cancel previous in-flight request if user types again before it completes
- Timer resets on every keystroke
- Timer cancelled in dispose()

**Piped primary:**
```
GET https://pipedapi.kavin.rocks/search?q={query}&filter=videos
```

**Innertube fallback:**
```
POST https://www.youtube.com/youtubei/v1/search
Body: { "context": {...}, "query": "{query}" }
```

**Parse Innertube response:**
```dart
final contents = data['contents']['twoColumnSearchResultsRenderer']
  ['primaryContents']['sectionListRenderer']['contents'];
// iterate sections → itemSectionRenderer → contents → videoRenderer
```

**Result card:** thumbnail, duration badge, title, channel name, view count — identical to home card.

---

## Screen 3: YouTube Player Screen

### Stream URL Fetching

**Piped streams endpoint:**
```
GET https://pipedapi.kavin.rocks/streams/{videoId}
```

Response contains `videoStreams` array. Each item has `url`, `quality`, `mimeType`. Select the highest quality `video/mp4` stream available.

**CRITICAL — Stream URL Caching Rule:**
- Stream URLs expire. Never cache to disk. Never cache to SharedPreferences.
- Cache in memory only: `Map<String, _StreamCacheEntry> _streamCache`
- TTL: 30 seconds per entry
- Maximum 3 entries — evict oldest when map exceeds 3
- Structure:
```dart
class _StreamCacheEntry {
  final String url;
  final DateTime fetchedAt;
  bool get isExpired => DateTime.now().difference(fetchedAt).inSeconds > 30;
}
```

### Prefetch on Focus — Critical for Zero Latency

When a video card receives D-pad focus or mouse hover, immediately start
fetching that video's stream URL in the background silently. By the time
the user presses OK/play, the URL is already in the cache.

```dart
// In YtVideoCard widget
onFocusChange: (hasFocus) {
  if (hasFocus) {
    StreamPrefetchService.prefetch(video.videoId); // silent, no await
  }
}
```

On video open:
1. Check `_streamCache` for videoId
2. If hit and not expired → play immediately, zero latency
3. If miss or expired → fetch fresh, show shimmer overlay on player while fetching
4. Never show blank black screen under any circumstance

### Video Player

Use `video_player` Flutter package. NOT WebView. NOT any other package.

```yaml
video_player: ^2.8.0
```

**Player layout:**
- Full screen always — no app chrome visible
- Black background
- Video centered, aspect ratio preserved
- Controls overlay — auto-hides after 3 seconds of inactivity
- Shimmer overlay shown only during initial stream URL fetch (not during normal buffering)

**Controls overlay (visible on interaction):**
- Top bar: back button left, video title center, quality selector right
- Center: play/pause button (56px icon)
- Bottom: seek bar full width, current time left, total time right
- Seek bar: red progress, gray buffer indicator, white thumb

**Quality selector:**
- Options built from Piped `videoStreams` array
- Default: highest quality available
- Tapping quality option switches stream, resumes from same position

**D-pad controls — mandatory for TV:**

| Key | Action |
|---|---|
| OK / Enter | Play / Pause |
| Left arrow | Seek back 10 seconds |
| Right arrow | Seek forward 10 seconds |
| Up arrow | Show controls overlay |
| Down arrow | Hide controls overlay |
| Back | Return to previous screen |

**Back button behavior:**
```dart
// Dispose immediately on back — mandatory for RAM on weak TV hardware
@override
void dispose() {
  _videoController.dispose();
  _streamCache.remove(widget.videoId); // free the entry
  super.dispose();
}
```

**Below player (scrollable, only visible when controls hidden):**
- Video title (white, 16sp Roboto Medium)
- View count · Upload date (gray, 13sp)
- Channel row: avatar (40px circle) + channel name + subscriber count + Visit Channel button
- Related videos list: vertical list of video cards from Piped `relatedStreams`
- No comments section

---

## Screen 4: YouTube Channel Screen

**Piped endpoint:** `GET /channel/{channelId}`

**Layout:**
- Channel banner image full width, 180px height, cover fit
- Below banner: channel avatar (72px circle, overlapping banner bottom), channel name (white, 20sp Roboto Bold), subscriber count (gray, 14sp)
- Subscribe button — decorative only, no functionality, gray outlined
- Tabs row: Videos, About
- Videos tab: 2-column grid of video cards, same format as home
- About tab: channel description text, gray, 14sp, scrollable

**Loading state:** shimmer on banner, avatar, and grid while fetching.

---

## What Is Excluded — Do Not Build

- Comments — none, anywhere
- YouTube Shorts — none
- Login / Google account — none
- Subscriptions feed — none
- Notifications — none
- YouTube Premium features — none
- Like / dislike buttons — none
- Save to playlist — none

---

## Performance Rules

- All thumbnails via `cached_network_image` — never load raw
- Video player controller disposed immediately on back navigation
- Search debounced at 800ms — never fire on every keystroke
- Piped timeout 3 seconds then Innertube fallback — never hang indefinitely
- Prefetch max 3 stream URLs in memory — never more
- Stream URLs never written to disk — memory only, 30 second TTL
- `const` constructors everywhere possible

---

## Dependencies to Add to pubspec.yaml

```yaml
video_player: ^2.8.0
```

All other dependencies already exist in the main Obsidian spec.

---

## Final Notes

- This YouTube section must feel identical to the real YouTube dark mode app
- Every interactive element must be D-pad focusable with visible focus indicator (white border, 2px)
- Never show a blank screen — shimmer for loading, error widget for failures, always with a retry button the D-pad can reach
- The prefetch + shimmer combination must be implemented exactly as described — this is the most important UX detail in the entire YouTube section
