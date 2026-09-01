import 'package:flutter_test/flutter_test.dart';
import 'package:obsidian/models/media_item.dart';
import 'package:obsidian/screens/movies/row_specs.dart';
import 'package:obsidian/widgets/content_row.dart';

void main() {
  group('MediaItem.fromJson', () {
    test('reads movie shape (title / release_date)', () {
      final m = MediaItem.fromJson({
        'id': 1,
        'title': 'Dune',
        'release_date': '2021-10-22',
        'poster_path': '/p.jpg',
        'vote_average': 7.8,
        'overview': 'Sand.',
      }, fallbackType: 'movie');

      expect(m.title, 'Dune');
      expect(m.year, '2021');
      expect(m.mediaType, 'movie');
      expect(m.isTv, isFalse);
    });

    test('reads tv shape (name / first_air_date)', () {
      final m = MediaItem.fromJson({
        'id': 2,
        'name': 'Breaking Bad',
        'first_air_date': '2008-01-20',
        'vote_average': 8.9,
      }, fallbackType: 'tv');

      expect(m.title, 'Breaking Bad');
      expect(m.year, '2008');
      expect(m.isTv, isTrue);
    });

    test('media_type in the payload beats the fallback', () {
      // This is what lets /trending/all/week feed a mixed row from one call.
      final m = MediaItem.fromJson(
        {'id': 3, 'name': 'Wednesday', 'media_type': 'tv'},
        fallbackType: 'movie',
      );
      expect(m.isTv, isTrue);
    });

    test('survives missing optional fields', () {
      final m = MediaItem.fromJson({'id': 4}, fallbackType: 'movie');
      expect(m.title, 'Untitled');
      expect(m.year, isNull);
      expect(m.rating, 0);
      expect(m.genreIds, isEmpty);
    });
  });

  group('MediaDetail.fromJson', () {
    test('pulls cast and similar from ONE append_to_response payload', () {
      final d = MediaDetail.fromJson({
        'id': 10,
        'title': 'Interstellar',
        'release_date': '2014-11-05',
        'runtime': 169,
        'genres': [
          {'id': 878, 'name': 'Sci-Fi'},
          {'id': 18, 'name': 'Drama'},
        ],
        'credits': {
          'cast': [
            {'name': 'Matthew McConaughey', 'character': 'Cooper'},
          ],
        },
        'similar': {
          'results': [
            {'id': 11, 'title': 'Arrival', 'poster_path': '/a.jpg'},
          ],
        },
      }, 'movie');

      expect(d.runtimeMinutes, 169);
      expect(d.genreNames, ['Sci-Fi', 'Drama']);
      expect(d.cast.single.name, 'Matthew McConaughey');
      expect(d.similar.single.title, 'Arrival');
    });

    test('falls back to episode_run_time for TV', () {
      final d = MediaDetail.fromJson({
        'id': 12,
        'name': 'The Office',
        'episode_run_time': [22, 25],
      }, 'tv');
      expect(d.runtimeMinutes, 22);
    });

    test('drops similar entries with no poster', () {
      final d = MediaDetail.fromJson({
        'id': 13,
        'title': 'X',
        'similar': {
          'results': [
            {'id': 14, 'title': 'HasPoster', 'poster_path': '/p.jpg'},
            {'id': 15, 'title': 'NoPoster'},
          ],
        },
      }, 'movie');
      expect(d.similar.map((e) => e.title), ['HasPoster']);
    });
  });

  group('row spec cache keys', () {
    // The path string IS the cache key. If someone retypes a path at a call site
    // instead of reusing the shared constant, the second tab silently becomes a
    // cache MISS and costs a call that should have been free. This test is the
    // thing that fails when that happens.
    test('rows shared between tabs are the identical constant', () {
      expect(homeRows.contains(popularSeries), isTrue);
      expect(seriesRows.contains(popularSeries), isTrue);
      expect(homeRows.contains(popularMovies), isTrue);
      expect(movieRows.contains(popularMovies), isTrue);
      expect(homeRows.contains(netflixOriginals), isTrue);
      expect(seriesRows.contains(netflixOriginals), isTrue);
    });

    test('no two different rows share a path', () {
      final all = <RowSpec>{...homeRows, ...seriesRows, ...movieRows};
      final paths = all.map((r) => r.path).toList();
      expect(
        paths.length,
        paths.toSet().length,
        reason: 'Two distinct rows share a path, so one would serve the '
            "other's cached results.",
      );
    });

    test('every path starts with a slash and carries no api_key', () {
      for (final r in [...homeRows, ...seriesRows, ...movieRows]) {
        expect(r.path.startsWith('/'), isTrue, reason: r.label);
        expect(r.path.contains('api_key'), isFalse, reason: r.label);
      }
    });
  });
}
