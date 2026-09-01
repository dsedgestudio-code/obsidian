import 'package:flutter_test/flutter_test.dart';
import 'package:obsidian/models/media_item.dart';

MediaDetail parseWith(List<Map<String, dynamic>> videos) =>
    MediaDetail.fromJson({
      'id': 1,
      'title': 'X',
      'videos': {'results': videos},
    }, 'movie');

void main() {
  group('trailer picking', () {
    test('prefers an official Trailer over everything else', () {
      final d = parseWith([
        {'site': 'YouTube', 'type': 'Teaser', 'key': 'teaser', 'official': true},
        {'site': 'YouTube', 'type': 'Trailer', 'key': 'unofficial', 'official': false},
        {'site': 'YouTube', 'type': 'Trailer', 'key': 'official', 'official': true},
      ]);
      expect(d.trailerKey, 'official');
    });

    test('falls back to an unofficial Trailer', () {
      final d = parseWith([
        {'site': 'YouTube', 'type': 'Teaser', 'key': 'teaser'},
        {'site': 'YouTube', 'type': 'Trailer', 'key': 'trailer'},
      ]);
      expect(d.trailerKey, 'trailer');
    });

    test('falls back to a Teaser when there is no Trailer', () {
      final d = parseWith([
        {'site': 'YouTube', 'type': 'Teaser', 'key': 'teaser'},
      ]);
      expect(d.trailerKey, 'teaser');
    });

    test('ignores non-YouTube sites the IFrame player cannot play', () {
      // TMDB also lists Vimeo. Handing a Vimeo id to the YouTube player is a
      // black screen, not an error, so it has to be filtered here.
      final d = parseWith([
        {'site': 'Vimeo', 'type': 'Trailer', 'key': 'vimeo123', 'official': true},
      ]);
      expect(d.trailerKey, isNull);
    });

    test('is null when there are no videos at all', () {
      expect(parseWith([]).trailerKey, isNull);
      final none = MediaDetail.fromJson({'id': 1, 'title': 'X'}, 'movie');
      expect(none.trailerKey, isNull);
    });

    test('skips entries with a missing key', () {
      final d = parseWith([
        {'site': 'YouTube', 'type': 'Trailer'},
        {'site': 'YouTube', 'type': 'Trailer', 'key': 'good'},
      ]);
      expect(d.trailerKey, 'good');
    });
  });
}
