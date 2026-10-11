import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obsidian/constants/app_theme.dart';
import 'package:obsidian/models/media_item.dart';
import 'package:obsidian/screens/archive/archive_screen.dart';
import 'package:obsidian/screens/archive/my_media_screen.dart';
import 'package:obsidian/screens/launcher_screen.dart';
import 'package:obsidian/screens/movies/detail_screen.dart';
import 'package:obsidian/screens/movies/device_scan_screen.dart';
import 'package:obsidian/screens/movies/diagnostics_screen.dart';
import 'package:obsidian/screens/movies/genre_screen.dart';
import 'package:obsidian/screens/movies/movies_shell.dart';
import 'package:obsidian/screens/movies/my_list_screen.dart';
import 'package:obsidian/screens/movies/optimizer_screen.dart';
import 'package:obsidian/screens/movies/search_screen.dart';
import 'package:obsidian/screens/movies/sentinel_screen.dart';
import 'package:obsidian/screens/movies/settings_screen.dart';
import 'package:obsidian/screens/safe_mode_screen.dart';
import 'package:obsidian/screens/youtube/youtube_home_screen.dart';
import 'package:obsidian/screens/youtube/youtube_search_screen.dart';
import 'package:obsidian/widgets/hero_banner.dart';
import 'package:obsidian/widgets/top_bar.dart';

/// The app follows the device now, so every screen has to survive a phone held
/// upright as well as on its side. Same idea as layout_test: render the real
/// widgets at the sizes that ship and fail on any overflow.
const _item = MediaItem(
  id: 1,
  title: 'The Lord of the Rings: The Fellowship of the Ring',
  posterPath: null,
  backdropPath: null,
  overview: 'A meek Hobbit from the Shire and eight companions set out on a '
      'journey to destroy the powerful One Ring and save Middle-earth.',
  rating: 8.4,
  mediaType: 'movie',
  year: '2001',
  genreIds: [12, 14],
);

/// Without this every glyph is the test font's full-width square, and rows
/// that fit comfortably on the phone are reported as overflowing.
Future<void> _loadFonts() async {
  for (final (family, file) in const [
    ('Playfair', 'PlayfairDisplay.ttf'),
    ('OpenSans', 'OpenSans.ttf'),
    ('Roboto', 'Roboto.ttf'),
  ]) {
    final bytes = File('assets/fonts/$file').readAsBytesSync();
    await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes))))
        .load();
  }
}

void main() {
  setUpAll(_loadFonts);

  // A small phone upright, a large one upright, and a phone on its side.
  const sizes = [
    ('portrait small', Size(360, 760)),
    ('portrait large', Size(412, 915)),
    ('landscape', Size(806, 360)),
  ];

  final screens = <(String, Widget Function())>[
    ('launcher', () => const LauncherScreen()),
    ('movies shell', () => const MoviesShell()),
    ('settings', () => const SettingsScreen()),
    // A tab of MoviesShell, so it brings no Material of its own.
    ('search', () => const Scaffold(body: SearchScreen())),
    ('my list', () => const MyListScreen()),
    ('detail', () => const DetailScreen(item: _item)),
    ('diagnostics', () => const DiagnosticsScreen()),
    ('device scan', () => const DeviceScanScreen()),
    ('optimizer', () => const OptimizerScreen()),
    ('sentinel', () => const SentinelScreen()),
    ('genre', () => GenreScreen.genre('Action', 28, 10759)),
    ('free films', () => const ArchiveScreen()),
    ('my media', () => const MyMediaScreen()),
    ('safe mode', () => const SafeModeScreen()),
    ('youtube home', () => const YoutubeHomeScreen()),
    ('youtube search', () => const YoutubeSearchScreen()),
    (
      'hero banner',
      () => Scaffold(
            body: HeroBanner(
              items: const [_item, _item],
              onPlay: (_) {},
              onDetails: (_) {},
            ),
          ),
    ),
    (
      'nav and top bar',
      () => Scaffold(
            body: Column(
              children: [
                TopBar(
                  selectedProvider: null,
                  onProviderSelected: (_) {},
                  onSearch: () {},
                ),
                const Spacer(),
                ObsidianNavBar(index: 0, onTap: (_) {}),
              ],
            ),
          ),
    ),
  ];

  for (final (sizeName, size) in sizes) {
    group('no overflow at $sizeName', () {
      for (final (name, build) in screens) {
        testWidgets(name, (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.reset);

          // Only layout is under test. Screens that reach for a plugin or the
          // network fail in their own ways here, and those are not this file's
          // business.
          final overflows = <String>[];
          final previous = FlutterError.onError;
          FlutterError.onError = (details) {
            final text = details.exceptionAsString();
            if (text.contains('overflowed')) {
              overflows.add(details.toString());
            }
          };
          addTearDown(() => FlutterError.onError = previous);

          await tester.pumpWidget(MaterialApp(
            theme: buildObsidianTheme(),
            home: build(),
          ));
          await tester.pump(const Duration(milliseconds: 400));
          await tester.pump(const Duration(seconds: 2));

          // Dispose before the test ends so carousel and splash timers do not
          // outlive it.
          await tester.pumpWidget(const SizedBox());
          await tester.pump(const Duration(seconds: 1));
          FlutterError.onError = previous;

          expect(overflows, isEmpty, reason: overflows.join('\n\n'));
        });
      }
    });
  }
}
