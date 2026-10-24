import 'package:flutter_test/flutter_test.dart';
import 'package:obsidian/models/media_item.dart';
import 'package:obsidian/services/watch_history_service.dart';
import 'package:obsidian/web/title_links.dart';
import 'package:shared_preferences/shared_preferences.dart';

MediaItem item(int id, {String type = 'movie'}) => MediaItem(
      id: id,
      title: 'T$id',
      posterPath: '/p.jpg',
      backdropPath: '/b.jpg',
      overview: '',
      rating: 7.5,
      mediaType: type,
      year: '2020',
      releaseDate: DateTime(2020, 5, 1),
      genreIds: const [18],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final h = WatchHistoryService.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await h.load();
  });

  test('newest first, survives a restart', () async {
    await h.record(item(1));
    await h.record(item(2, type: 'tv'), season: 2, episode: 5);
    await h.load();
    expect(h.entries.map((e) => e.item.id), [2, 1]);
    expect(h.entries.first.season, 2);
    expect(h.entries.first.episode, 5);
    expect(h.entries.first.item.title, 'T2');
    expect(h.entries.first.item.year, '2020');
  });

  test('resumes the same episode only, a little early', () async {
    await h.record(item(3, type: 'tv'), season: 1, episode: 4);
    h.progress('tv', 3, season: 1, episode: 4, seconds: 600, duration: 2400);
    expect(h.resumeAt('tv', 3, season: 1, episode: 4), 595);
    expect(h.resumeAt('tv', 3, season: 1, episode: 5), isNull);
  });

  test('the player changing episode moves the entry with it', () async {
    await h.record(item(4, type: 'tv'), season: 1, episode: 1);
    h.progress('tv', 4, season: 1, episode: 2, seconds: 90, duration: 2400);
    expect(h.entryFor('tv', 4)!.episode, 2);
  });

  test('a finished episode moves on, and the credits do not pull it back',
      () async {
    await h.record(item(5, type: 'tv'), season: 1, episode: 3);
    h.progress('tv', 5, season: 1, episode: 3, seconds: 2300, duration: 2400);
    h.progress('tv', 5, season: 1, episode: 3, seconds: 2350, duration: 2400);
    final e = h.entryFor('tv', 5)!;
    expect((e.season, e.episode, e.seconds), (1, 4, null));
  });

  test('a finished film leaves the row', () async {
    await h.record(item(6));
    h.progress('movie', 6, seconds: 5900, duration: 6000);
    expect(h.entryFor('movie', 6), isNull);
  });

  test('the player saying "ended" counts as watched', () async {
    await h.record(item(9, type: 'tv'), season: 2, episode: 7);
    h.finished('tv', 9, season: 2, episode: 7);
    expect(h.entryFor('tv', 9)!.episode, 8);
  });

  test('undo puts it back where it was', () async {
    await h.record(item(7));
    await h.record(item(8));
    final e = h.entries[1];
    await h.remove(e);
    await h.restore(1, e);
    expect(h.entries.map((x) => x.item.id), [8, 7]);
  });

  test('title links', () {
    expect(TitleLinks.parse('/title/tv/1399'), ('tv', 1399));
    expect(TitleLinks.parse('/title/movie/27205/'), ('movie', 27205));
    expect(TitleLinks.parse('/title/person/1'), isNull);
    expect(TitleLinks.parse('/title/tv/abc'), isNull);
    expect(TitleLinks.parse('/'), isNull);
    expect(TitleLinks.path('tv', 1399), '/title/tv/1399');
  });
}
