# Obsidian — Handover

State of the project as built, why it is built that way, and every trap found
the hard way. Written so a fresh session can pick up without relearning.

**Last updated:** 2026-09-01
**Build:** `flutter analyze` clean · 156 tests passing · APK 34.5MB

---

## 0. There are TWO projects

| Path | What it is |
|---|---|
| `C:\Users\DELL\Desktop\idk` | **Obsidian** — the main app. Everything below refers to this unless stated. |
| `C:\Users\DELL\Desktop\obsidian_probe` | **Obsidian Device Scan** — a standalone diagnostic APK, package `com.merlin.obsidian_probe`. Separate so it installs alongside Obsidian. |

Shipped probe APK: `C:\Users\DELL\Desktop\ObsidianDeviceScan.apk` (27.7MB).

The probe reuses `system_probe_service.dart` and `SystemProbe.kt` by **copy**,
not by shared package. If you change the probe logic in one, port it to the
other — there is no build-time link between them.

---

## 1. What this is

A Flutter media launcher for a whitelabel Android TV. Four sections behind a
launcher marquee: **YouTube**, **Movies** (TMDB), **Free Films** (Internet
Archive), **My Media** (local files). Plus **Diagnostics** (health) and
**Device Scan** (capabilities).

Runs as a normal app today. The next phase turns it into the TV's home
launcher — see `OBSIDIAN_OS_MASTER_SPEC.md` and the review in §11.

---

## 2. Target hardware — READ THIS FIRST

Two different devices have been used for testing and they are **not**
interchangeable. Most confusion in this project came from mixing them up.

### The TV — MEASURED on 2026-09-01 by Device Scan

| | Value | Consequence |
|---|---|---|
| SoC | Amlogic **TL1** (`ro.board.platform: tl1`), Droidlogic reference board | 4 cores @ 1.91GHz, 55°C at idle |
| ABI | **`armeabi-v7a` only — `is64Bit: false`** | 32-bit device; the arm64 slice of our APK is dead weight |
| RAM | **992MB**, LOW-RAM flagged, 294MB available, 256MB swap | heap cap **160MB**, 224MB with `largeHeap` (now set) |
| Android | 9 · API 28, security patch **2018-08-05** | as assumed, but never patched since |
| Build type | **`userdebug` · `ro.debuggable=1`** | **`adb root` should work — see below** |
| Fingerprint | **`google/shamu/shamu:7.1.1/...` — SPOOFED** | it claims to be a 2014 Nexus 6 phone; see below |
| Characteristics | `x30a4,nosdcard` — **does not contain `tv`** | why `FEATURE_TELEVISION` is false and phone apps get served |
| Board | CVTE — `com.cvte.tv.launcher.space` owns HOME | a second HOME app, `com.example.user.myapplication`, is also installed (factory leftover) — HOME replacement provably works here |
| Identity | leanback present, `FEATURE_TELEVISION` **false** | TV rows and the banner apply; the OS still self-reports as a phone |
| Display | 1920x1080 @ 60Hz, 240dpi, density 1.5 | single mode; no 4K, no high refresh |
| Decoders | H.264 + HEVC + **VP9** hardware (`OMX.amlogic.*`), no AV1 | video capability is good |
| WebView | **`com.android.webview` 66.0.3359.158 — Chrome 66, 2018** | this is a real risk to any embed-based playback |
| Widevine | **L1**, v14.0.0, HDCP `NO_DIGITAL_OUTPUT` (integrated panel) | DRM is NOT the Netflix blocker |
| Play Services | **v16.0.89** (~2019) | contributes to the YouTube app dying |
| Play Store | present (`com.android.vending` 13.9.35) | GMS may be updatable |
| Settings app | **`com.android.settings` ABSENT** | no stock Settings; CVTE's own UI only. Advice like "re-enable it in Settings" does not apply here |
| Netflix installed | `com.netflix.mediaclient` 4.16.1 — the **phone** client | the TV client is `com.netflix.ninja` |
| YouTube installed | `com.google.android.youtube.tv` 2.07.02 | correct app, starved of GMS |
| Packages | 97 total, only **2** user-installed | a clean, near-stock system image |
| Storage | `/system` 92% full (89MB free) · `/data` 2.8GB free · 15GB USB at `/mnt/media_rw/0000-0000` | no room in `/system`, plenty in `/data` |
| Accounts | **0**, permission granted so trustworthy | **Device Owner provisioning is POSSIBLE** |

### Two findings that change the plan

**1. The fingerprint is spoofed, and that is the root cause of the app problem.**
`ro.build.fingerprint` says `google/shamu/shamu:7.1.1/N8I11B/...`. `shamu` is
the Nexus 6 — a 2014 *phone* on Android 7.1.1. The device is actually Android 9
on an Amlogic TV board. The ODM pasted a Nexus 6 fingerprint in to inherit its
GMS certification instead of certifying their own model.

Everything downstream follows from that, and it is not app-side:

- Play and GMS believe this is a phone, so they serve **phone** builds. That is
  exactly why `com.netflix.mediaclient` is installed and `com.netflix.ninja`
  is not. The phone Netflix client on a panel with no touchscreen is not a bug
  we can fix.
- The claimed OS (7.1.1) and the real OS (9) disagree, so GMS ships an app
  built for the wrong contract. "Opens, works a while, dies" is the signature.
- Widevine is **L1** and decoders are fine. The earlier DRM hypothesis was
  wrong. The blocker is identity, not capability.

Practical consequence: **stop trying to fix the native YouTube and Netflix
apps.** They are broken by a decision the ODM made in the firmware. Obsidian
owning playback is the fix, not a workaround.

**2. `ro.debuggable=1` on a `userdebug` build — root is probably one command away.**
The probe reported "no root" because it only looked for `su` binaries. That is
the wrong test for this build type. On `userdebug` with `ro.debuggable=1`,
`adb root` restarts adbd as root without any exploit, unlock or flash.

Untested — needs someone at the TV with a cable:

```
adb root          # expect: "restarting adbd as root"
adb shell id      # expect: uid=0(root)
```

If that returns uid 0, the ceiling on the OS work moves a long way up, and the
Device Owner route becomes the *fallback* rather than the plan. Note `/system`
is 92% full and `ro.secure=1`, so remounting `/system` is still doubtful —
but `pm`, `settings`, `dpm` and package disabling all become free.

### The phone — used for earlier testing, NOT the target

Android 14 · API 34 · 3.8GB RAM · Chromium 151 · Dcode Cygnal 3 Lite.
Any number quoted before 2026-09-01 came from here, not the TV.

---

## 3. Current state, honestly

### Verified working
- Free Films (Internet Archive) — browse, search, playback
- My Media — local/USB file playback
- Movies — browse, search, detail, TMDB metadata
- YouTube — browse and search (Piped)
- Diagnostics — all 12 checks run on the phone

### Known broken / unverified
- **Movies playback** — loaded, then an ad redirect hijacked the page. Latest
  build blocks main-frame navigation. UNVERIFIED.
- **YouTube playback** — Error 153, then 152. Latest build aligns WebView
  baseUrl and iframe origin to `https://localhost`. UNVERIFIED.
- **Audio boost** — global `LoudnessEnhancer`; may be ignored by the ROM.
- **Device Scan** — built, never run on the TV.

### Not built
- Free Films detail screen (plays straight from grid)
- Focus wrapping between rows and the nav bar

---

## 4. Configuration — four slots

`lib/constants/api_constants.dart`:

```dart
const String tmdbApiKey              = 'a456ee…';                  // set
const String defaultYoutubeApiKey    = 'YOUR_YOUTUBE_API_KEY_HERE';// optional
const String defaultSourceTemplate   = '';                         // movie URL
const String defaultTvSourceTemplate = '';                         // tv URL
```

All **stored-value-wins, constant-as-fallback**. Settings overrides at runtime;
the constant survives a fresh install.

**Movies and TV need separate templates** — the URL shapes genuinely differ:

```
movie   https://<source>/embed/movie/{id}
tv      https://<source>/embed/tv/{id}/{season}/{episode}
```

Placeholders: `{id} {type} {title} {season} {episode}`.

Without `{season}`/`{episode}` in the TV template the season/episode picker is
**inert** — it produces byte-identical URLs and the source plays its own
default. The picker now shows a warning when that is the case.

The YouTube key is **optional** — browsing, search and playback all work
without it. It only adds a 1-unit pre-flight naming *why* a video will not play.

---

## 5. Traps found the hard way

Each cost real debugging time. Do not undo them.

### 5.1 `whenComplete` with an arrow body deadlocks
```dart
// DEADLOCK — Map.remove RETURNS the future, and whenComplete awaits whatever
// the callback returns, so the future waits on itself, forever.
final f = fetch().whenComplete(() => _inFlight.remove(key));

// CORRECT — block body returns null
final f = fetch().whenComplete(() { _inFlight.remove(key); });
```
This silently killed every Free Films shelf and all of YouTube.

### 5.2 Chrome throws away your settings every run
`shared_preferences` on web is `localStorage`, scoped **per origin** — and the
port is part of the origin. `flutter run -d chrome` picks a **random port each
launch**, so every restart is a fresh origin with empty storage.

Use `--web-port=8080`, or rely on the compiled-in constants.

### 5.3 `webview_flutter` has no web implementation
Neither playback path can *ever* work in a browser. Chrome is fine for layout,
rows, search and navigation — playback must be tested on the APK.

### 5.4 YouTube embed needs a matching, third-party origin
- Navigate straight to `/embed/{id}` → no host page, no `Referer` → **153**
- Host page with `baseUrl: youtube.com` → embed claims to be hosted on YouTube
  → **152**
- **Correct:** host page whose `baseUrl` and the iframe's `origin=` /
  `widget_referrer=` all say the same neutral origin (`https://localhost`),
  plus `referrerpolicy="strict-origin-when-cross-origin"`.

Also: the navigation allowlist must permit the host page's own base origin, or
it blocks the document it is trying to render.

### 5.5 Ad blocking: frames, not domains
A blocklist of ad domains cannot keep up — the redirect always comes from a
host not on it. The reliable discriminator is the **frame**:

- **Subframe** → the player and its CDN. Always allow.
- **Main frame** → the document being replaced. That IS the redirect.

Also: `[class*="ad"]` matches `header`, `loading`, `shadow`, `padding`,
`download`. And `iframe:not([src*="vidsrc"])` **deletes the player**, because
embed hosts nest the real video in an iframe on a different CDN domain. Both
caused a black screen. Selectors are now anchored, and iframes are never
removed.

### 5.6 HEAD lies
Embed hosts answer `HEAD` 404 while serving `GET` 200. Diagnostics used HEAD,
reported a false failure, *and* passed it because `< 500` counted as fine. Use
a ranged GET.

### 5.7 Stream extraction is dead everywhere
Verified by direct testing, not assumption:
- **Piped** — `pipedapi.kavin.rocks` dead; of 8 instances only
  `api.piped.private.coffee` serves data. `/streams` works for ~1 video in 3.
- **Innertube `/player`** — WEB and TVHTML5 return 200 with no
  `streamingData`; ANDROID and IOS return 400 `FAILED_PRECONDITION`.
- **Invidious** — 11 instances probed, zero returned `adaptiveFormats`.
  `inv.nadeko.net` replies literally `Endpoint disabled`.

This is YouTube's PO-token/attestation hardening. **Do not spend time on
another instance list.** The embed is the only path that works.

### 5.8 Type was sized for a phone, not a room
At ten feet on a 1080p panel (dPR 1.0), 12px subtends about what 5px does on a
laptop. `Layout.scale()` is the ladder. Do not flatten it back.

### 5.9 Local search results must not outrank real ones
The trigram index answers instantly from cache, but its corpus is "whatever you
browsed". Ranking it above live results returned Upma recipes for "how to make
shampoo". Local leads **only while the request is in flight**.

---

## 6. Architecture notes

### API discipline
Every call goes through a service with a session cache keyed by request path.
- `/trending/all/week` feeds the hero **and** row 1 — one call, two jobs.
- Detail is **one** call: `append_to_response=credits,similar,videos`.
- Genre/network/provider IDs are hardcoded constants, never fetched.
- Rows prefetch one ahead via `ListView.cacheExtent`, so shimmer is never seen
  during normal scrolling.

`RowSpec.path` **is** the cache key — reuse the shared constants, never retype
a path. A test enforces this.

### Fonts are bundled, not fetched
Playfair Display, Open Sans and Roboto ship in `assets/fonts/`. `google_fonts`
downloads at runtime — a network round trip before first text paint on a TV.
Do not reintroduce it.

### Memory rules (budgeted for 1GB)
- Never hold a WebView and the browse UI alive together.
- Dispose every `WebViewController` / `VideoPlayerController` on back.
- Every image caps its **decode** with `memCacheWidth`.
- Only the current tab is built — no `IndexedStack` across five tabs.

---

## 7. Layout / design

Direction is **cinema editorial**: Playfair at poster scale, generous negative
space, a red rule as the recurring motif, focus states that invert rather than
scale (6% scale does not survive ten feet).

- `constants/layout.dart` — every size, scaled by viewport
- `constants/app_theme.dart` — variable-font weight helpers
- `widgets/skeleton.dart` — one shimmer vocabulary, geometry matching the real
  thing. One shader per group, never per card.
- YouTube has its **own** design system (`yt_theme.dart`, `#0F0F0F`, Roboto)
  and deliberately shares nothing with Obsidian's.

---

## 8. Diagnostics vs Device Scan — two different tools

**Diagnostics** (`diagnostics_screen.dart`) — *is anything broken right now.*
12 health checks: WebView version, latency, speed, TMDB, YouTube, Piped,
playback source, player, RAM, API level, storage, hardware acceleration.
Reachable from the launcher footer or by pressing **`0`**, and from Settings.

**Device Scan** (`device_scan_screen.dart` + `system_probe_service.dart` +
`SystemProbe.kt`) — *what is this machine capable of.* Read-only. Produces
**verdicts**, not raw dumps:

- Device Owner provisionable? (account count; prints the `dpm` command)
- Netflix viability — **Widevine security level**
- YouTube app viability — **Play Services** present/enabled/version
- Launcher replacement — who owns HOME
- Hardware decoders — H.264 / HEVC / VP9 / AV1, software ones filtered out
- App hand-off targets — installed / DISABLED / absent
- Memory headroom — total, available, and the **per-app heap cap**
- Leanback identity — real Android TV or a phone build on a panel
- Privileged access — `su`, SELinux enforcing vs permissive

Plus raw sections: `getprop` (SoC, board, bootloader state), display modes,
`/proc/meminfo`, CPU, thermal, storage roots, WebView provider, all packages.

---

## 9. The native-app problem (YouTube / Netflix on the TV)

**Correction that changed the plan:** those apps are not *blocked*. They open,
run a while, error, and close. Netflix does not work at all.

**ANSWERED on 2026-09-01 — see §2.** The cause is the spoofed `shamu`
(Nexus 6, Android 7.1.1, *phone*) fingerprint baked into the firmware. GMS and
Play identify this panel as a 2014 phone, so they serve it phone software:

| Symptom | Earlier hypothesis | What the scan actually shows |
|---|---|---|
| Netflix never works | Widevine missing, or L3 where L1 is demanded | **Wrong.** Widevine is **L1**. Play delivered the *phone* client `com.netflix.mediaclient`; the TV client `com.netflix.ninja` is absent, because Play does not believe this is a TV. A touch-first phone client on a D-pad panel is not something we can repair |
| YouTube starts then dies | Play Services absent / disabled / outdated | **Partly right.** GMS v16.0.89 (~2019) is old, but the deeper problem is an app built for a claimed 7.1.1 phone running on real Android 9 TV hardware |

Neither is app-side and neither is ours to fix — it is a decision the ODM made
in the firmware. Obsidian owning playback is the fix, not a workaround.

**An app cannot read another app's crash.** Since Android 4.1 `logcat` returns
only your own process, so Obsidian can report the *conditions* but never
YouTube's stack trace. The one definitive command, if adb is ever available:

```bash
adb logcat -b crash     # then open YouTube on the TV and let it die
```

**If YouTube cannot be fixed** — and we cannot patch someone else's app —
the practical answer is **SmartTube** (`github.com/yuliskov/SmartTube`): an
open-source Android TV YouTube client built for old, uncertified, low-RAM
panels. No Play Services dependency, no ads, self-updating. Obsidian then
becomes the launcher that hands off to it, and our embed becomes the fallback.

---

## 10. Device Owner — the realistic path to "OS"

An APK can never be firmware. What it *can* be is **Device Owner**, provisioned
over adb on a device with **no accounts configured**:

```bash
adb shell dpm set-device-owner com.merlin.obsidian/.AdminReceiver
```

That converts several otherwise-impossible items into possible:

| Blocked for a normal app | Available as Device Owner |
|---|---|
| Reboot | `DevicePolicyManager.reboot()` |
| Screen off | `lockNow()` |
| Disable other apps | `setApplicationHidden()` |
| Silent APK install | no per-install dialog |
| Cannot be left | **Lock Task Mode** — true kiosk |

**Catch:** provisioning is refused once any account exists, so it usually means
a factory reset first. Device Scan reports the account count, which says in
advance whether this will work. Keep a way back: `dpm remove-active-admin`.

---

## 11. Review of `OBSIDIAN_OS_MASTER_SPEC.md`

The launcher core is right. These specific items are not achievable as written:

| Spec says | Reality |
|---|---|
| Sleep via `ACTION_SCREEN_OFF` | No such intent. Needs DEVICE_ADMIN `lockNow()`. |
| Restart via `PowerManager.reboot()` | `REBOOT` is signature-privileged. Device Owner only. |
| ADB WiFi toggle | Needs `WRITE_SECURE_SETTINGS` — signature-level. |
| CPU load from process timing | `/proc/stat` SELinux-blocked to apps since Android 8. |
| RAM low → `SystemNavigator.pop()` | Pops your own route. Frees nothing. |
| Burn-in via ±2 `ColorFilter` | Does not mitigate burn-in. Ambient Mode already does. |
| WiFi toggle | `setWifiEnabled()` returns false for non-system apps since API 29. |

Would regress verified work: `minSdk 23` (won't build — webview needs 24),
`google_fonts` + Montserrat (reverts bundled fonts and Playfair),
`webview_flutter 4.4.0` (we need 4.14.1), vidsrc via HEAD (reintroduces 5.6),
Free Films `licenseurl:creativecommons` (replaces verified collection queries),
arm64-only build (TV ABI still unmeasured).

**The 35MB APK target is arithmetically impossible** — already 34.5MB before
adding VLC (~40MB), fl_chart, audioplayers, device_apps. Realistic: 75–90MB.

Cut as decoration: 2–3% opacity time-based theming (imperceptible by its own
description), per-second status-bar rebuilds plus a download every 3 seconds,
weekly digest.

Inconsistency: weather defaults to Karachi and there is a "Pakistani Classics"
row, but `watchRegion` defaults to `IN`. Probably should be `PK`.

Suggested build order: manifest HOME category → Forge Apps → Ambient mode →
Sentinel dashboard (monitoring only, no auto-actions) → Oracle → the rest.

---

## 11b. Building the APK — READ THIS BEFORE CHANGING THE BUILD

Always build BOTH ABIs:

```bash
flutter build apk --release --target-platform android-arm,android-arm64
```

**Do NOT build arm-only "because the TV is 32-bit."** It was tried on
2026-09-01 and it produced an APK that installed everywhere and ran only on
the TV. On a 64-bit phone it showed "Obsidian keeps stopping" with no Dart
error, no safe-mode screen, and nothing in the app's own logs.

`--target-platform android-arm` strips only the FLUTTER slice. Two plugins —
`datastore_shared_counter` and `dartjni` — ship arm64 `.so` files regardless,
so the APK still contains a `lib/arm64-v8a/` folder. Android sees that folder,
selects arm64-v8a as the primary ABI on any 64-bit device, and then finds no
`libflutter.so` and no `libapp.so` inside it. UnsatisfiedLinkError, and the
process dies before Flutter starts — which is why safe mode never catches it.

The TV survived it only because the panel is 32-bit (`is64Bit: false`), so
Android picks `armeabi-v7a`, where the engine actually is.

Verify after every build — this takes two seconds and would have caught it:

```bash
unzip -l build/app/outputs/flutter-apk/app-release.apk | grep 'lib/.*\.so'
```

**Both** `armeabi-v7a` **and** `arm64-v8a` must contain `libflutter.so` and
`libapp.so`. If one has only plugin libs, that ABI is a crash.

---

## 12. Commands

```bash
# Main app
flutter analyze
flutter test
flutter run -d chrome --web-port=8080          # stable origin, keeps settings
flutter build apk --release --target-platform android-arm,android-arm64

dart run tool/forensic.dart                    # Internet Archive, live
flutter test tool/yt_live_test.dart            # Piped/YouTube backends, live
dart run tool/make_banner.dart                 # regenerate the TV banner
dart run flutter_launcher_icons                # regenerate launcher icons

# Probe tool (separate project)
cd ../obsidian_probe && flutter build apk --release \
  --target-platform android-arm,android-arm64
```

APK: `build/app/outputs/flutter-apk/app-release.apk`

---

## 13. Position on playback sources

The app ships a **configurable source template** and nothing else. Which URL
goes in that field is the user's decision, set at runtime or in the fallback
constant.

Built: WebView hardening — main-frame navigation fence, ad-domain blocklist,
overlay/pop-under stripping, `window.open` neutralised. Protective of the user
regardless of what URL is loaded, since those pages serve malvertising.

Not built, and declined: a hidden-WebView resolver that intercepts network
traffic to extract stream URLs out of an unlicensed aggregator.

---

## 14. Next

1. **Run `ObsidianDeviceScan.apk` on the TV.** Everything in §9, §10 and §11
   is guesswork until that report exists.
2. Verify the two unverified fixes: YouTube 152, Movies ad redirect.
3. Set both source templates so the season/episode picker works.
4. Git checkpoint — the repo is not yet initialised.
5. Then the launcher/OS phase, built on the scan rather than assumptions.

---

## 16. 2026-09-01 — what the second scan changed

Three things came out of the TV scan that were not guesses before.

**1. `armeabi-v7a` only.** `is64Bit: false`. The APK is now built with
`--target-platform android-arm` — 17.6MB instead of 34.5MB, and the arm64
slice was never going to be executed on this panel anyway. It still installs
and runs on arm64 phones, so nothing is lost by dropping it.

**2. The WebView is Chrome 66 (2018), and we were claiming Chrome 120.**
Both players hardcoded
`Mozilla/5.0 (Linux; Android 9; Mobile) ... Chrome/120.0.0.0`. Sites branch on
that string. Claiming 120 to a Chrome 66 engine gets the modern bundle, which
uses `?.` and `??` (Chrome 80+) and class fields (72+) — a SyntaxError, which
renders as a **black screen**, not as a degraded page. That is a live
candidate for the black-screen playback failure on the TV.

Fixed in `lib/services/browser_ua.dart` + `lib/services/ua_normalise.dart`:
ask the platform for its real UA over the `obsidian/probe` channel
(`WebSettings.getDefaultUserAgent`, new `"userAgent"` method in
`MainActivity.kt`) and strip only the tokens that trigger a cut-down page —
`; wv`, `Version/4.0`, `Build/...`. The Chrome version is left alone.
`dart --enable-asserts tool/ua_check.dart` is the check; it asserts against
the exact UA the TV reported.

Rule going forward: **never fabricate a UA.** Report the engine honestly.

**3. `ro.debuggable=1` on a `userdebug` build.** The probe's "no root" verdict
tested for `su` binaries, which is the wrong test for this build type. See §2
— `adb root` is untested and worth one minute with a cable.

Still unverified on the TV: the YouTube Error 152 origin fix, the Movies
ad-redirect fence, and now this UA change. All three are in the 17.6MB APK on
the Desktop.
