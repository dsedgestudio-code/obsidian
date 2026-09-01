import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'constants/app_theme.dart';
import 'services/my_list_service.dart';
import 'services/settings_service.dart';
import 'screens/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Full screen, no status or navigation bar. Landscape is locked in the
  // manifest rather than here, so the very first frame is already landscape.
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

  // Load persisted keys/region BEFORE first frame, so no screen ever renders a
  // "not configured" state that is about to become configured a tick later.
  await SettingsService.instance.load();
  await MyListService.instance.load();

  runApp(const ObsidianApp());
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
    );
  }
}
