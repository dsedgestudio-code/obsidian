import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/media_item.dart';

/// Continue Watching: what was last played, newest first, and where.
///
/// Unlike My List this keeps a small snapshot of each title (name, artwork),
/// so the row draws on its first frame with no lookups. It is a record of the
/// recent past; a poster that has since changed on TMDB does not matter here.
///
/// Season and episode are known on every platform (they are what Play was
/// pressed with). The position inside the film is known only in a browser,
/// where VidCore reports it every second — see [progress].
class WatchHistoryService extends ChangeNotifier {
  WatchHistoryService._();
  static final WatchHistoryService instance = WatchHistoryService._();

  static const _key = 'continue_watching';

  /// One row's worth. Older titles fall off the end.
  static const _max = 16;

  /// Past this share of the running time the rest is credits: a film counts
  /// as watched and a series moves on to its next episode.
  static const finishedAt = 0.92;

  SharedPreferences? _prefs;
  final List<WatchEntry> _entries = [];
  DateTime _lastSave = DateTime(0);

  /// The episode that just finished, so the credits still reporting it do
  /// not pull the entry back from the next episode.
  String? _finished;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    _entries.clear();
    for (final s in _prefs?.getStringList(_key) ?? const <String>[]) {
      try {
        _entries.add(WatchEntry.fromJson(jsonDecode(s) as Map<String, dynamic>));
      } catch (_) {
        // One unreadable entry must not cost the rest of the row.
      }
    }
    notifyListeners();
  }

  /// Newest first.
  List<WatchEntry> get entries => List.unmodifiable(_entries);

  WatchEntry? entryFor(String type, int id) {
    for (final e in _entries) {
      if (e.item.mediaType == type && e.item.id == id) return e;
    }
    return null;
  }

  /// Play was pressed. Moves the title to the front; the saved position is
  /// kept only if the same episode is being played again.
  Future<void> record(MediaItem item, {int? season, int? episode}) async {
    final old = entryFor(item.mediaType, item.id);
    final same = old != null && old.season == season && old.episode == episode;
    _entries
      ..remove(old)
      ..insert(
        0,
        WatchEntry(
          item: item,
          season: season,
          episode: episode,
          seconds: same ? old.seconds : null,
          duration: same ? old.duration : null,
        ),
      );
    if (_entries.length > _max) _entries.removeRange(_max, _entries.length);
    _finished = null;
    await _save();
    notifyListeners();
  }

  /// Seconds to resume from, or null to start at the beginning. A few seconds
  /// early, so the viewer lands on something they recognise.
  int? resumeAt(String type, int id, {int? season, int? episode}) {
    final e = entryFor(type, id);
    if (e == null || e.seconds == null) return null;
    if (type == 'tv' && (e.season != season || e.episode != episode)) {
      return null;
    }
    if (e.seconds! < 30 || (e.fraction ?? 0) >= finishedAt) return null;
    return e.seconds!.floor() - 5;
  }

  /// A position report from the player, about once a second. It may name a
  /// different episode than the one Play opened: the sources have their own
  /// episode picker, and what is playing is what counts.
  void progress(
    String type,
    int id, {
    int? season,
    int? episode,
    required double seconds,
    required double duration,
  }) {
    final i = _entries.indexWhere(
        (e) => e.item.mediaType == type && e.item.id == id);
    if (i < 0 || duration <= 0) return;
    final old = _entries[i];
    final s = type == 'tv' ? (season ?? old.season) : null;
    final ep = type == 'tv' ? (episode ?? old.episode) : null;
    final here = '$type/$id/$s/$ep';
    if (here == _finished) return;

    final moved = s != old.season || ep != old.episode;
    if (seconds / duration >= finishedAt) {
      _finished = here;
      if (type == 'tv') {
        // Season ends are resolved by the detail screen, which knows how many
        // episodes each season has.
        _entries[i] = WatchEntry(item: old.item, season: s, episode: (ep ?? 0) + 1);
      } else {
        _entries.removeAt(i);
      }
      _save();
      notifyListeners();
      return;
    }

    _entries[i] = WatchEntry(
      item: old.item,
      season: s,
      episode: ep,
      seconds: seconds,
      duration: duration,
    );
    // Every report would be a storage write a second; every ten is plenty
    // to come back to the right minute.
    if (moved || DateTime.now().difference(_lastSave).inSeconds >= 10) {
      _save();
    }
    if (moved) notifyListeners();
  }

  Future<void> remove(WatchEntry entry) async {
    _entries.remove(entry);
    await _save();
    notifyListeners();
  }

  /// The player said it reached the end.
  void finished(String type, int id, {int? season, int? episode}) =>
      progress(type, id,
          season: season, episode: episode, seconds: 1, duration: 1);

  /// Puts an entry back where it was, for Undo.
  Future<void> restore(int index, WatchEntry entry) async {
    _entries.insert(index.clamp(0, _entries.length), entry);
    await _save();
    notifyListeners();
  }

  Future<void> clear() async {
    _entries.clear();
    await _save();
    notifyListeners();
  }

  Future<void> _save() async {
    _lastSave = DateTime.now();
    await _prefs?.setStringList(
        _key, [for (final e in _entries) jsonEncode(e.toJson())]);
  }
}

class WatchEntry {
  final MediaItem item;

  /// Series only.
  final int? season;
  final int? episode;

  /// Position and running time in seconds, where the player reports them.
  final double? seconds;
  final double? duration;

  const WatchEntry({
    required this.item,
    this.season,
    this.episode,
    this.seconds,
    this.duration,
  });

  /// How far through, 0–1, or null when unknown.
  double? get fraction => seconds == null || duration == null || duration! <= 0
      ? null
      : (seconds! / duration!).clamp(0.0, 1.0);

  /// Stored in TMDB's own shape, so [MediaItem.fromJson] reads it back.
  Map<String, dynamic> toJson() => {
        'item': {
          'id': item.id,
          'title': item.title,
          'poster_path': item.posterPath,
          'backdrop_path': item.backdropPath,
          'media_type': item.mediaType,
          'vote_average': item.rating,
          'genre_ids': item.genreIds,
          'original_language': item.originalLanguage,
          'origin_country': item.originCountry,
          if (item.releaseDate != null)
            'release_date':
                item.releaseDate!.toIso8601String().substring(0, 10),
        },
        if (season != null) 's': season,
        if (episode != null) 'e': episode,
        if (seconds != null) 't': seconds,
        if (duration != null) 'd': duration,
      };

  factory WatchEntry.fromJson(Map<String, dynamic> j) => WatchEntry(
        item: MediaItem.fromJson(j['item'] as Map<String, dynamic>),
        season: j['s'] as int?,
        episode: j['e'] as int?,
        seconds: (j['t'] as num?)?.toDouble(),
        duration: (j['d'] as num?)?.toDouble(),
      );
}
