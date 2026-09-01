import 'package:flutter_test/flutter_test.dart';
import 'package:obsidian/constants/api_constants.dart';
import 'package:obsidian/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('playback URL template', () {
    late SettingsService s;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      s = SettingsService.instance;
      await s.load();
    });

    test('returns null when no source is configured', () async {
      await s.setSourceTemplate('');
      expect(s.playbackUrlFor(id: 1, type: 'movie', title: 'X'), isNull);
    });

    test('substitutes every placeholder', () async {
      await s.setSourceTemplate('https://src.test/embed/{type}/{id}?t={title}');
      expect(
        s.playbackUrlFor(id: 27205, type: 'movie', title: 'Inception'),
        'https://src.test/embed/movie/27205?t=Inception',
      );
    });

    test('url-encodes the title so spaces cannot break the URL', () async {
      await s.setSourceTemplate('https://src.test/{title}');
      expect(
        s.playbackUrlFor(id: 1, type: 'tv', title: 'The Office & Co'),
        'https://src.test/The%20Office%20%26%20Co',
      );
    });

    test('region is uppercased on save', () async {
      await s.setWatchRegion('in');
      expect(s.watchRegion, 'IN');
    });
  });

  group('real-world source templates', () {
    late SettingsService s;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      s = SettingsService.instance;
      await s.load();
    });

    // The exact shape a {type}/{id} embed template takes. This was reported as
    // "still says no source added" — the template was fine, the PLAYER conflated
    // "running in a browser" with "nothing configured".
    test('substitutes a /embed/{type}/{id} template for a movie', () async {
      await s.setSourceTemplate('https://example.test/embed/{type}/{id}');
      expect(s.hasSource, isTrue);
      expect(
        s.playbackUrlFor(id: 27205, type: 'movie', title: 'Inception'),
        'https://example.test/embed/movie/27205',
      );
    });

    test('substitutes the same template for tv', () async {
      await s.setSourceTemplate('https://example.test/embed/{type}/{id}');
      expect(
        s.playbackUrlFor(id: 1396, type: 'tv', title: 'Breaking Bad'),
        'https://example.test/embed/tv/1396',
      );
    });

    test('surrounding whitespace is trimmed, not stored', () async {
      await s.setSourceTemplate('  https://example.test/e/{id}  ');
      expect(s.sourceTemplate, 'https://example.test/e/{id}');
      expect(s.playbackUrlFor(id: 5, type: 'movie', title: 'X'),
          'https://example.test/e/5');
    });

    test('a template with no placeholders is still a valid source', () async {
      await s.setSourceTemplate('https://example.test/fixed');
      expect(s.hasSource, isTrue);
      expect(s.playbackUrlFor(id: 5, type: 'movie', title: 'X'),
          'https://example.test/fixed');
    });

    test('whitespace-only clears the source', () async {
      await s.setSourceTemplate('   ');
      expect(s.hasSource, isFalse);
      expect(s.playbackUrlFor(id: 5, type: 'movie', title: 'X'), isNull);
    });
  });

  group('default source fallback', () {
    late SettingsService s;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      s = SettingsService.instance;
      await s.load();
    });

    // hasSource used to read the STORED field directly, so the player reported
    // "not set" even when a compiled-in default was available. It now reads
    // through sourceTemplate, which applies the fallback.
    test('hasSource agrees with sourceTemplate', () async {
      await s.setSourceTemplate('');
      expect(s.hasSource, s.sourceTemplate.trim().isNotEmpty);

      await s.setSourceTemplate('https://example.test/e/{id}');
      expect(s.hasSource, isTrue);
    });

    test('a stored template always wins over the default', () async {
      await s.setSourceTemplate('https://stored.test/{id}');
      expect(s.sourceTemplate, 'https://stored.test/{id}');
      expect(s.usingDefaultSource, isFalse);
    });
  });

  group('season and episode placeholders', () {
    late SettingsService s;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      s = SettingsService.instance;
      await s.load();
    });

    test('substitutes season and episode for a series template', () async {
      await s.setSourceTemplate(
          'https://example.test/embed/{type}/{id}/{season}/{episode}');
      expect(
        s.playbackUrlFor(id: 1396, type: 'tv', title: 'BB', season: 2, episode: 5),
        'https://example.test/embed/tv/1396/2/5',
      );
    });

    // An unsubstituted {season} left in a path is a guaranteed 404, so the
    // defaults must always fill it even when the caller does not care.
    test('defaults to season 1 episode 1 when not supplied', () async {
      await s.setSourceTemplate(
          'https://example.test/embed/{type}/{id}/{season}/{episode}');
      expect(
        s.playbackUrlFor(id: 1396, type: 'tv', title: 'BB'),
        'https://example.test/embed/tv/1396/1/1',
      );
    });

    test('leaves a movie template untouched by the new placeholders', () async {
      await s.setSourceTemplate('https://example.test/embed/{type}/{id}');
      expect(
        s.playbackUrlFor(id: 27205, type: 'movie', title: 'Inception'),
        'https://example.test/embed/movie/27205',
      );
    });
  });

  group('hardcoded key fallbacks', () {
    late SettingsService s;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      s = SettingsService.instance;
      await s.load();
    });

    // The unedited placeholder must never be treated as a real key — sending
    // "YOUR_YOUTUBE_API_KEY_HERE" to Google would fail confusingly instead of
    // cleanly reporting "no key configured".
    test('the placeholder constant counts as unset', () async {
      await s.setYoutubeApiKey('');
      if (defaultYoutubeApiKey == 'YOUR_YOUTUBE_API_KEY_HERE') {
        expect(s.youtubeApiKey, '');
        expect(s.hasYoutubeKey, isFalse);
      }
    });

    test('a stored key always wins over the constant', () async {
      await s.setYoutubeApiKey('stored-key');
      expect(s.youtubeApiKey, 'stored-key');
      expect(s.hasYoutubeKey, isTrue);
      expect(s.usingDefaultYoutubeKey, isFalse);
    });

    // hasYoutubeKey used to read the STORED field, so a hardcoded key would
    // have been used for requests while the UI insisted none was configured.
    test('hasYoutubeKey agrees with youtubeApiKey', () async {
      await s.setYoutubeApiKey('');
      expect(s.hasYoutubeKey, s.youtubeApiKey.trim().isNotEmpty);
      await s.setYoutubeApiKey('k');
      expect(s.hasYoutubeKey, s.youtubeApiKey.trim().isNotEmpty);
    });

    test('clearing a stored key falls back rather than erroring', () async {
      await s.setYoutubeApiKey('temp');
      await s.setYoutubeApiKey('');
      expect(s.youtubeApiKey, isA<String>());
    });
  });

  group('separate movie and TV templates', () {
    late SettingsService s;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      s = SettingsService.instance;
      await s.load();
      await s.setSourceTemplate('');
      await s.setTvTemplate('');
    });

    // The two shapes genuinely differ: a movie takes an id, a series takes
    // id/season/episode. One string cannot express both.
    test('each type uses its own template', () async {
      await s.setSourceTemplate('https://x.test/embed/movie/{id}');
      await s.setTvTemplate('https://x.test/embed/tv/{id}/{season}/{episode}');

      expect(
        s.playbackUrlFor(id: 927085, type: 'movie', title: 'M'),
        'https://x.test/embed/movie/927085',
      );
      expect(
        s.playbackUrlFor(id: 158876, type: 'tv', title: 'S', season: 1, episode: 5),
        'https://x.test/embed/tv/158876/1/5',
      );
    });

    // A source that really does use one shape should need only one value.
    test('TV falls back to the movie template when unset', () async {
      await s.setSourceTemplate('https://x.test/embed/{type}/{id}');
      expect(
        s.playbackUrlFor(id: 158876, type: 'tv', title: 'S'),
        'https://x.test/embed/tv/158876',
      );
    });

    test('a TV template does not leak into movie playback', () async {
      await s.setSourceTemplate('https://x.test/m/{id}');
      await s.setTvTemplate('https://x.test/t/{id}/{season}/{episode}');
      expect(
        s.playbackUrlFor(id: 1, type: 'movie', title: 'M'),
        'https://x.test/m/1',
      );
    });

    test('picker values reach the URL', () async {
      await s.setTvTemplate('https://x.test/t/{id}/{season}/{episode}');
      expect(
        s.playbackUrlFor(id: 9, type: 'tv', title: 'S', season: 4, episode: 12),
        'https://x.test/t/9/4/12',
      );
    });

    test('no templates at all yields null for both types', () async {
      expect(s.playbackUrlFor(id: 1, type: 'movie', title: 'M'), isNull);
      expect(s.playbackUrlFor(id: 1, type: 'tv', title: 'S'), isNull);
    });
  });

  group('picker-to-URL, the Moon Knight case', () {
    late SettingsService s;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      s = SettingsService.instance;
      await s.load();
      await s.setSourceTemplate('');
      await s.setTvTemplate('');
    });

    // Picking S1E4 produced the same URL as S1E1 because the template had no
    // placeholders to substitute into. The source then played its own default
    // and its next-episode control did the rest, which read as a dead picker.
    test('a template without {episode} ignores the selection', () async {
      await s.setSourceTemplate('https://x.test/embed/{type}/{id}');

      final e1 = s.playbackUrlFor(id: 92782, type: 'tv', title: 'MK',
          season: 1, episode: 1);
      final e4 = s.playbackUrlFor(id: 92782, type: 'tv', title: 'MK',
          season: 1, episode: 4);

      expect(e1, e4, reason: 'identical URLs is exactly the reported symptom');
      expect(e4!.contains('/4'), isFalse);
    });

    test('a template with the placeholders honours the selection', () async {
      await s.setTvTemplate('https://x.test/embed/tv/{id}/{season}/{episode}');

      expect(
        s.playbackUrlFor(id: 92782, type: 'tv', title: 'MK',
            season: 1, episode: 4),
        'https://x.test/embed/tv/92782/1/4',
      );
      expect(
        s.playbackUrlFor(id: 92782, type: 'tv', title: 'MK',
            season: 2, episode: 7),
        'https://x.test/embed/tv/92782/2/7',
      );
    });

    test('every episode of a season yields a distinct URL', () async {
      await s.setTvTemplate('https://x.test/t/{id}/{season}/{episode}');
      final urls = <String>{
        for (var e = 1; e <= 6; e++)
          s.playbackUrlFor(id: 1, type: 'tv', title: 'MK', season: 1, episode: e)!,
      };
      expect(urls.length, 6, reason: 'no two episodes may collide');
    });
  });
}
