# Obsidian in the browser

The Obsidian Android app, built for the web, for family and friends who cannot install the APK. It is the same app: `lib/main_web.dart` runs the app's own `main()`.

## Build

From the project root:

```powershell
powershell -ExecutionPolicy Bypass -File website\build.ps1
```

This fills `website/public` with the built app.

## Deploy to Vercel

Deploy **this `website` folder** (not the project root):

```powershell
cd website
npx vercel --prod
```

The first run asks you to log in and name the project; accept the defaults. Vercel serves `public/` and turns `api/` into functions.

**Required once:** in Vercel → Project → Settings → Environment Variables, add `TMDB_API_KEY` (the TMDB v3 key). Without it every catalogue row says the server is not configured.

- `api/tmdb.js` adds the TMDB key on the server, so the site's code never contains it, and lets the CDN cache answers for everyone.
- `api/innertube.js` forwards the app's YouTube fallback requests, because a browser may not call youtube.com directly.
- Every function refuses requests that do not come from the site's own pages (`api/_guard.js`).
- The site sends `noindex`, so search engines leave it alone.

## Security

- No API key is in the site's code (the YouTube key is simply not used in a browser; it only added an optional check before playback).
- Headers, in `vercel.json`: a Content-Security-Policy that allows scripts only from this site and data only to the hosts the app uses; HSTS; a Permissions-Policy that turns off camera, microphone, location, payments and other device access; `Cross-Origin-Opener-Policy`; and no framing by other sites.
- Flutter's engine is served from this site (`--no-web-resources-cdn`), not Google's CDN.
- Everything a visitor saves (My List, Continue Watching, settings) stays in their own browser. There are no accounts, no analytics and no server-side storage.
- Film players run in a sandboxed frame: no pop-ups, no redirecting the page.

## Where the browser differs from Android, and why

| Android app | Browser | Why |
|---|---|---|
| vidsrc / VidLink / VidFast in a WebView with the main-frame ad fence | VidCore / YapGrid / EmbedWave in a sandboxed frame | A page cannot fence another site's navigations; the sandbox can, and vidsrc refuses to play sandboxed |
| Anime on Miruro | Anime through the normal player | Miruro sends X-Frame-Options: SAMEORIGIN |
| YouTube's mobile site with ad skipping | The app's built-in YouTube screens | youtube.com sends X-Frame-Options: SAMEORIGIN; ads inside YouTube's own player cannot be skipped from a page |
| Device scan, USB courier, launcher role, optimizer, audio boost | Show as unavailable | Browsers cannot reach device hardware |

## Update it

Run the build again, then `npx vercel --prod` from `website` again.
