import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'constants/app_theme.dart';
import 'services/my_list_service.dart';
import 'services/watch_history_service.dart';
import 'services/settings_service.dart';
import 'services/safe_mode.dart';
import 'services/usb_courier.dart';
import 'screens/safe_mode_screen.dart';
import 'screens/splash_screen.dart';
import 'web/title_links.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Before anything that could fail. If the last two starts died before ever
  // drawing a frame, this hands back the HOME role and comes up in a plain
  // recovery screen instead — see SafeMode for why that has to happen here
  // rather than behind a button.
  if (await SafeMode.instance.begin()) {
    runApp(const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: SafeModeScreen(),
    ));
    return;
  }

  // Flutter's image cache defaults to 100MB. The scan of the target on
  // 2026-09-01 reported a 160MB per-app heap cap (224MB with largeHeap) on a
  // device Android itself flags as LOW-RAM — so the DEFAULT CACHE ALONE is
  // most of the budget the whole app has to live in, engine and Dart heap
  // included. 40MB still holds several screens' worth of w342 posters.
  PaintingBinding.instance.imageCache.maximumSizeBytes = 40 << 20;

  // Full screen, no status or navigation bar. Orientation is not locked: the
  // manifest says fullUser, so the app follows the device and the phone's own
  // auto-rotate switch. A TV has no sensor and simply stays landscape.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  // Load persisted keys/region BEFORE first frame, so no screen ever renders a
  // "not configured" state that is about to become configured a tick later.
  await SettingsService.instance.load();
  await MyListService.instance.load();
  await WatchHistoryService.instance.load();

  runApp(const ObsidianApp());

  // Health is declared only after a frame has actually reached the screen. A
  // build that initialises cleanly and then throws inside its first build() is
  // exactly the failure safe mode exists for, and it would look healthy if
  // this were called at the end of main().
  WidgetsBinding.instance
      .addPostFrameCallback((_) => SafeMode.instance.markHealthy());

  // Deliberately after runApp and deliberately not awaited. The courier runs a
  // full device scan, which takes seconds; blocking the first frame on a stick
  // that usually is not there would make every cold start feel broken.
  UsbCourier.instance.start();
}

class ObsidianApp extends StatelessWidget {
  const ObsidianApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Rebuild the whole tree when a setting changes. Settings change rarely, so
    // the cost is nil, and it removes a whole class of staleness: a screen built
    // before you set the API key or the playback source can no longer sit there
    // showing the old "not configured" state.
    // Both stores drive UI that must not go stale: a changed key or a newly
    // saved title has to reach every screen already built.
    return ListenableBuilder(
      listenable: Listenable.merge(
        [SettingsService.instance, MyListService.instance],
      ),
      builder: (context, _) => _app(),
    );
  }

  Widget _app() {
    return MaterialApp(
      title: 'Obsidian',
      debugShowCheckedModeBanner: false,
      theme: buildObsidianTheme(),
      // Enter/Select on a remote should activate whatever has focus. Flutter
      // maps Enter and Space by default but not the TV select key, which is what
      // most Android remotes actually send.
      shortcuts: {
        ...WidgetsApp.defaultShortcuts,
        const SingleActivator(LogicalKeyboardKey.select): const ActivateIntent(),
        const SingleActivator(LogicalKeyboardKey.gameButtonA):
            const ActivateIntent(),
      },
      home: const SplashScreen(),
      // Browser only. The address may be a title link (/title/tv/1399); the
      // app still starts on the splash, which opens that title itself.
      navigatorObservers: [if (TitleLinks.enabled) TitleLinkObserver()],
      onGenerateInitialRoutes: TitleLinks.enabled
          ? (_) => [
                MaterialPageRoute(
                  settings: const RouteSettings(name: '/'),
                  builder: (_) => const SplashScreen(),
                ),
              ]
          : null,
    );
  }
}
