import 'package:flutter_test/flutter_test.dart';
import 'package:obsidian/models/media_item.dart';

void main() {
  // Shapes copied from live TMDB responses (2026-09-25).
  test('anime TV from a list row: genre_ids + origin_country JP', () {
    final m = MediaItem.fromJson({
      'id': 1, 'name': 'Bleach', 'genre_ids': [10759, 16, 10765],
      'origin_country': ['JP'], 'original_language': 'ja',
    }, fallbackType: 'tv');
    expect(m.isAnime, isTrue);
  });

  test('anime movie from a list row: no origin_country, ja catches it', () {
    final m = MediaItem.fromJson({
      'id': 2, 'title': 'Spirited Away', 'genre_ids': [16, 10751, 14],
      'original_language': 'ja',
    }, fallbackType: 'movie');
    expect(m.isAnime, isTrue);
  });

  test('detail response: genres [{id,name}] instead of genre_ids', () {
    final m = MediaItem.fromJson({
      'id': 372058, 'title': 'Your Name.',
      'genres': [{'id': 16, 'name': 'Animation'}, {'id': 18, 'name': 'Drama'}],
      'origin_country': ['JP'], 'original_language': 'ja',
    }, fallbackType: 'movie');
    expect(m.genreIds, [16, 18]);
    expect(m.isAnime, isTrue);
  });

  test('western animation and Japanese live action are not anime', () {
    final toyStory = MediaItem.fromJson({
      'id': 3, 'title': 'Toy Story', 'genre_ids': [16, 35],
      'original_language': 'en', 'origin_country': ['US'],
    });
    final liveAction = MediaItem.fromJson({
      'id': 4, 'title': 'Drive My Car', 'genre_ids': [18],
      'original_language': 'ja', 'origin_country': ['JP'],
    });
    expect(toyStory.isAnime, isFalse);
    expect(liveAction.isAnime, isFalse);
  });
}
