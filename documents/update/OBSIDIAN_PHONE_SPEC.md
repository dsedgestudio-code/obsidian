# OBSIDIAN — Phone Version Spec for Claude Code

## What This Is

This document covers the phone version of Obsidian. The TV version
already exists and works. This is an extension of the same codebase
for phone use — same design system, same settings infrastructure,
same TMDB integration. Three things are being added or fixed:

1. Genre browsing with full catalogue per genre
2. Dub selector that actually works for movies
3. Dedicated anime section using TMDB + Miruro.to WebView playback

Do not rebuild what already works. Only add or fix what this document
describes.

---

## Design System (unchanged from existing)

- Background: `#000000`
- Primary accent: `#df2531`
- Text primary: `#ffffff`
- Text secondary: `#ffffff` at 65% opacity
- Fonts: Montserrat (headings), Open Sans (body)
- Dark only — no light theme

---

## FIX 1: Genre Full Catalogue Screen

### Problem
The Movies home screen has Netflix-style genre rows. Tapping a genre
row header or chip does nothing — there is no way to browse the full
catalogue for a single genre.

### Fix
When user taps a genre chip or genre row header, push a new screen
`GenreScreen` that shows the complete paginated catalogue for that genre.

**TMDB endpoints:**
- Movies: `GET /discover/movie?with_genres={genreId}&sort_by=popularity.desc&page={page}`
- TV Shows: `GET /discover/tv?with_genres={genreId}&sort_by=popularity.desc&page={page}`
- Anime: `GET /discover/movie?with_genres=16&with_origin_country=JP&sort_by=popularity.desc&page={page}`

**GenreScreen layout:**
- Header: genre name in Montserrat Bold 20px + back button
- Filter chips below header: Movies | TV Shows (toggle between the two)
- Grid of media cards — 2 columns on phone
- Each card: poster image, title, rating badge
- Infinite scroll — load next page when user reaches last 4 items
- 20 items per page
- Shimmer loading on first load
- Error state with retry button if API fails

**Genre list to show as chips on Movies home screen:**
Action (28), Adventure (12), Animation (16), Comedy (35), Crime (80),
Documentary (99), Drama (18), Fantasy (14), Horror (27), Mystery (9648),
Romance (10749), Sci-Fi (878), Thriller (53), Anime (special — see below)

**Anime chip:**
- Label: "Anime"
- Tapping it opens GenreScreen with query:
  `/discover/tv?with_genres=16&with_origin_country=JP`
  AND `/discover/movie?with_genres=16&with_origin_country=JP`
  merged and sorted by popularity
- This chip routes to the Anime playback system (Fix 3) when a title
  is tapped — not the standard movie player

---

## FIX 2: Dub Selector Works for Movies and TV

### Problem
The dub/sub language buttons (English, Hindi, Urdu) exist in the UI
and highlight when tapped but do nothing. The player loads whatever
vidsrc.to serves by default regardless of selection.

### Fix
When user selects a language in the player screen, dispose the current
WebViewController and create a new one loading the vidsrc URL with the
correct language parameter.

**URL format:**
```
English: https://vidsrc.to/embed/{type}/{id}?ds_lang=en
Hindi:   https://vidsrc.to/embed/{type}/{id}?ds_lang=hi
Urdu:    https://vidsrc.to/embed/{type}/{id}?ds_lang=ur
```

Where `{type}` is `movie` or `tv` and `{id}` is the TMDB ID.

**Implementation:**
- Store selected language in a `String _selectedLang` state variable
- Default value: `'en'` on first load
- When user taps a language button:
  1. Update `_selectedLang`
  2. Call `_controller?.loadRequest(Uri.parse(newUrl))` with the
     updated URL including `?ds_lang={_selectedLang}`
  3. Show brief shimmer overlay while new URL loads
- Language buttons highlight with `#df2531` border when selected
- This applies to movies and TV shows ONLY — not anime
- Anime uses Miruro which has its own built-in sub/dub selector

**Existing ad blocklist and JS injection remain unchanged.**

---

## FIX 3: Dedicated Anime Section with Miruro Playback

### Detection
A title is anime if BOTH conditions are true:
- TMDB genre list contains ID 16 (Animation)
- TMDB `origin_country` contains "JP"

Store this as a boolean `bool get isAnime` on the media model.
Check this before routing to any player.

### Anime Discovery — TMDB
Use existing TMDB service. No new database needed.

Anime home rows on the Movies screen:
- "Trending Anime" — `/trending/tv/week?with_genres=16&with_origin_country=JP`
- "Popular Anime" — `/discover/tv?with_genres=16&with_origin_country=JP&sort_by=popularity.desc`
- "Anime Movies" — `/discover/movie?with_genres=16&with_origin_country=JP&sort_by=popularity.desc`

These rows appear on the Movies home screen below the existing rows.
Same horizontal scroll card format as other rows.

### Anime Detail Screen
Same detail screen as movies. Show:
- Poster, title, rating, year, description from TMDB
- Genre tags
- Episode count from TMDB (`number_of_episodes` for TV)
- "Watch on Miruro" button — red, full width, replaces the standard
  Play button for anime titles

### Anime Playback — Miruro.to WebView

When user taps "Watch on Miruro" button:

1. Push a new full screen route — `AnimePlayerScreen`
2. No scaffold, no app bar, no title — pure full screen
3. Configure WebViewController with ALL of these before loadRequest:
   ```dart
   _controller = WebViewController()
     ..setJavaScriptMode(JavaScriptMode.unrestricted)
     ..setUserAgent(
       'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
       'AppleWebKit/537.36 (KHTML, like Gecko) '
       'Chrome/120.0.0.0 Safari/537.36'
     )
     ..setBackgroundColor(Colors.black)
     ..enableZoom(false)
     ..setNavigationDelegate(NavigationDelegate(
       onPageFinished: (_) => _injectJs(),
       onNavigationRequest: (req) {
         if (_isAdDomain(req.url)) return NavigationDecision.prevent;
         return NavigationDecision.navigate;
       },
     ))
     ..loadRequest(Uri.parse(
       'https://miruro.to/search?query=${Uri.encodeComponent(title)}'
     ));
   ```
   CRITICAL: Use desktop Chrome user agent — NOT mobile Android.
   Miruro detects and blocks mobile/WebView user agents causing black screen.
   Desktop Chrome user agent bypasses this block.

4. Also add to AndroidManifest.xml application tag if not present:
   ```xml
   android:usesCleartextTraffic="true"
   ```

5. After page finishes loading inject this JavaScript:
   ```javascript
   document.querySelector('header')?.remove();
   document.querySelector('nav')?.remove();
   document.querySelector('.top-bar')?.remove();
   document.querySelector('[class*="header"]')?.remove();
   document.querySelector('[class*="navbar"]')?.remove();
   document.body.style.paddingTop = '0';
   document.body.style.margin = '0';
   document.body.style.overflow = 'auto';
   ```

6. Apply existing ad domain blocklist via NavigationDelegate

7. Show a floating back button:
   - Position: top-left, 16px from top, 16px from left
   - Style: red circle `#df2531`, white back arrow icon, 44px diameter,
     80% opacity
   - Always visible, overlays the WebView
   - Tapping it pops the route and disposes the WebView controller

8. Dispose WebViewController immediately on back navigation:
   ```dart
   @override
   void dispose() {
     _controller.loadRequest(Uri.parse('about:blank'));
     super.dispose();
   }
   ```

**The user experience:**
- Miruro's search results appear full screen
- User taps their show
- Miruro's player loads with built-in sub/dub toggle and server selector
- User picks "Dub" for English dub — Miruro handles this natively
- No custom player controls needed — Miruro's player is complete

**Why this approach:**
- Miruro.to loads from Pakistan (confirmed working)
- Sub/dub toggle is built into Miruro's player — no need to build it
- Server selection (bee, hop, kiwi, nun, etc.) is built in — automatic
  failover if one server is down
- The floating back button is the only app UI visible
- Feels native — no browser chrome visible

### Anime in Search
When user searches in the Movies search screen and results include
anime (detected by genre 16 + origin JP), those cards navigate to the
anime detail screen with the Miruro playback button — not the standard
player.

---

## WHAT NOT TO CHANGE

- SettingsService — do not touch
- Existing PlayerScreen for movies/TV — only add the ds_lang parameter
  fix, nothing else
- TMDB service — only add the new discover endpoints
- YouTube section — do not touch
- Free Films section — do not touch
- All existing settings, diagnostics, Oracle, Sentinel — do not touch

---

## FILE CHANGES SUMMARY

**New files:**
- `lib/screens/movies/genre_screen.dart`
- `lib/screens/movies/anime_player_screen.dart`

**Modified files:**
- `lib/screens/movies/player_screen.dart` — add ds_lang URL parameter
- `lib/screens/movies/movies_home_screen.dart` — add genre chips,
  add anime rows, wire genre chip taps to GenreScreen
- `lib/screens/movies/movie_detail_screen.dart` — detect anime,
  show Miruro button instead of Play for anime titles
- `lib/models/media_item.dart` or equivalent — add `isAnime` getter
- `lib/screens/movies/movies_search_screen.dart` — route anime results
  to anime detail screen

**No new packages required.** Everything uses existing dependencies.

---

## TESTING CHECKLIST

Before considering this done, verify:

1. Tapping "Action" genre chip opens GenreScreen with Action movies
2. Tapping "Anime" genre chip shows Japanese animation titles
3. Tapping a non-anime title in genre screen opens standard player
4. Tapping Hindi dub button reloads player with `?ds_lang=hi`
5. Tapping English dub button reloads player with `?ds_lang=en`
6. A known anime title (e.g. Attack on Titan) shows "Watch on Miruro"
   button instead of standard Play button
7. Tapping "Watch on Miruro" opens full screen WebView with Miruro
   search results for that title
8. Miruro header is hidden — only content visible
9. Floating back button is visible and returns to detail screen
10. A non-anime title (e.g. Spiderman) does NOT show Miruro button
