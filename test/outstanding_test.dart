import 'package:flutter_test/flutter_test.dart';
import 'package:obsidian/models/media_item.dart';
import 'package:obsidian/services/my_list_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

MediaItem item(int id, {String type = 'movie'}) => MediaItem(
      id: id,
      title: 'T$id',
      posterPath: '/p.jpg',
      backdropPath: null,
      overview: '',
      rating: 0,
      mediaType: type,
      year: null,
      genreIds: const [],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TvSeason parsing', () {
    // Seasons ride along on the detail response, so the picker costs no call.
    test('parses and sorts seasons', () {
      final s = TvSeason.parseList([
        {'season_number': 2, 'name': 'Season 2', 'episode_count': 13},
        {'season_number': 1, 'name': 'Season 1', 'episode_count': 7},
      ]);
      expect(s.map((e) => e.seasonNumber), [1, 2]);
      expect(s.first.episodeCount, 7);
    });

    // Season 0 is TMDB's Specials bucket; an empty season is unplayable.
    test('drops specials and empty seasons', () {
      final s = TvSeason.parseList([
        {'season_number': 0, 'name': 'Specials', 'episode_count': 5},
        {'season_number': 1, 'name': 'Season 1', 'episode_count': 0},
        {'season_number': 2, 'name': 'Season 2', 'episode_count': 10},
      ]);
      expect(s.map((e) => e.seasonNumber), [2]);
    });

    test('survives junk without throwing', () {
      expect(TvSeason.parseList(null), isEmpty);
      expect(TvSeason.parseList('nonsense'), isEmpty);
      expect(TvSeason.parseList([{'name': 'no numbers'}]), isEmpty);
    });

    test('a movie detail yields no seasons', () {
      final d = MediaDetail.fromJson({'id': 1, 'title': 'X'}, 'movie');
      expect(d.seasons, isEmpty);
    });

    test('a tv detail carries them through fromJson', () {
      final d = MediaDetail.fromJson({
        'id': 1396,
        'name': 'Breaking Bad',
        'seasons': [
          {'season_number': 1, 'name': 'Season 1', 'episode_count': 7},
        ],
      }, 'tv');
      expect(d.seasons.single.episodeCount, 7);
    });
  });

  group('MyList', () {
    late MyListService list;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      list = MyListService.instance;
      await list.load();
      await list.clear();
    });

    test('toggles on and off', () async {
      final m = item(27205);
      expect(list.contains(m), isFalse);
      expect(await list.toggle(m), isTrue);
      expect(list.contains(m), isTrue);
      expect(await list.toggle(m), isFalse);
      expect(list.contains(m), isFalse);
    });

    // A movie and a series can share a TMDB id, so type must be part of the key.
    test('a movie and a series with the same id are distinct', () async {
      await list.toggle(item(100, type: 'movie'));
      expect(list.contains(item(100, type: 'movie')), isTrue);
      expect(list.contains(item(100, type: 'tv')), isFalse);
    });

    test('newest addition comes first', () async {
      await list.toggle(item(1));
      await list.toggle(item(2));
      expect(list.ids.first, 'movie/2');
    });

    test('parseKey round-trips a stored key', () {
      final parsed = MyListService.parseKey('tv/1396');
      expect(parsed!.$1, 'tv');
      expect(parsed.$2, 1396);
    });

    test('parseKey rejects malformed keys rather than throwing', () {
      expect(MyListService.parseKey('garbage'), isNull);
      expect(MyListService.parseKey('tv/notanumber'), isNull);
    });

    test('survives a reload from storage', () async {
      await list.toggle(item(42));
      await list.load();
      expect(list.contains(item(42)), isTrue);
    });
  });
}
