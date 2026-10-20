# Product

<!-- impeccable:product-schema 1 -->

## Platform

The Obsidian Android app, also built for the browser. The browser build is the same app: `lib/main_web.dart` runs the app's own `main()`. It is not a separate website; one was built first and rejected by the owner on 2026-10-19 for not being the app.

## Stack

Flutter. Android: `lib/main.dart`. Browser: `flutter build web -t lib/main_web.dart`, deployed to Vercel from `website/`. The only browser-specific code is `lib/web/browser_webview.dart` (the stand-in for the Android WebView) plus small `kIsWeb` branches.

## Users

Family and friends of the owner, mostly people who cannot install the Android app: iPhone and iPad users, anyone on a laptop. They open a shared link and want to find something and press play within a minute.

## Product Purpose

The same Obsidian catalogue as the TV/phone app, in any browser: Movies & Series (TMDB), Free Films (Internet Archive), YouTube, My List and My Media (play a file from your own device).

Success: someone who has never used it finds a title and is watching within a minute, on any device.

## Constraints

- The browser build behaves like the Android app. Where a browser physically cannot do what the Android WebView does (show youtube.com or Miruro inside a page, intercept another site's navigations), the closest working equivalent is used and recorded in `lib/web/browser_webview.dart`.
- Android behaviour never changes because of the browser build: every web difference is behind `kIsWeb`.
- Unlisted link for family and friends, not a public site.
- Must stay fast with around 1,000 people at once.
- Works on phones and desktops.
