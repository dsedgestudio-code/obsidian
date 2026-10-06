import 'package:flutter_test/flutter_test.dart';
import 'package:obsidian/constants/api_constants.dart';
import 'package:obsidian/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Sources are hardcoded: a template typed into Settings once broke movie
  // playback. Whatever is stored, playback must use the constants.
  group('hardcoded playback sources', () {
    late SettingsService s;

    setUp(() async {
      SharedPreferences.setMockInitialValues({
        'source_template': 'https://wrong.test/{id}',
        'tv_source_template': 'https://wrong.test/tv/{id}',
      });
      s = SettingsService.instance;
      await s.load();
    });

    test('a stored template is ignored', () async {
      await s.setSourceTemplate('https://wrong.test/{id}');
      await s.setTvTemplate('https://wrong.test/tv/{id}');
      expect(s.sourceTemplate, defaultSourceTemplate);
      expect(s.tvTemplate, defaultTvSourceTemplate);
      expect(s.hasSource, isTrue);
    });

    // A query string on a movie link makes vidsrc.to lose the id.
    test('movie URL: bare vidsrc link, no query string', () {
      expect(s.playbackUrlFor(id: 27205, type: 'movie', title: 'Inception'),
          'https://vidsrc.to/embed/movie/27205');
    });

    test('backup source: index 1 is the first of backupSources', () {
      expect(
          s.playbackUrlFor(
              id: 1399, type: 'tv', title: 'x',
              season: 2, episode: 3, source: 1),
          'https://vidlink.pro/tv/1399/2/3');
      expect(s.playbackUrlFor(id: 27205, type: 'movie', title: 'x', source: 2),
          'https://vidfast.pro/movie/27205');
    });

    test('series URL carries season, episode and subtitle language', () {
      expect(
          s.playbackUrlFor(
              id: 92782, type: 'tv', title: 'Moon Knight',
              season: 1, episode: 4, lang: 'hi'),
          'https://vidsrc.to/embed/tv/92782/1/4?ds_lang=hi');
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

}
