import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/media_item.dart';

/// My List, persisted.
///
/// The button existed from the first build and did nothing — it opened the
/// detail screen, same as tapping the card. This makes it real.
///
/// Only the identity of each title is stored, not a snapshot of its metadata:
/// posters, ratings and overviews all change on TMDB, and a saved copy would
/// slowly drift out of date. The ids are rehydrated against the live API on
/// read, so the list always reflects current data.
class MyListService extends ChangeNotifier {
  MyListService._();
  static final MyListService instance = MyListService._();

  static const _key = 'my_list_ids';

  SharedPreferences? _prefs;

  /// Insertion-ordered so the newest addition shows first.
  final List<String> _ids = [];

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    _ids
      ..clear()
      ..addAll(_prefs?.getStringList(_key) ?? const []);
    notifyListeners();
  }

  /// "movie/27205" — type is part of the key because a movie and a series can
  /// share a TMDB id.
  static String keyFor(MediaItem item) => '${item.mediaType}/${item.id}';

  bool contains(MediaItem item) => _ids.contains(keyFor(item));

  int get length => _ids.length;

  /// Newest first.
  List<String> get ids => List.unmodifiable(_ids.reversed);

  Future<bool> toggle(MediaItem item) async {
    final k = keyFor(item);
    final added = !_ids.remove(k);
    if (added) _ids.add(k);
    await _prefs?.setStringList(_key, _ids);
    notifyListeners();
    return added;
  }

  /// Adds saved keys this list does not have yet ("movie/27205"), oldest
  /// first, keeping everything already here. Used by the browser build to
  /// merge a signed-in account's list; nothing on Android calls it.
  Future<void> addKeys(Iterable<String> keys) async {
    final missing = keys.where((k) => !_ids.contains(k)).toList();
    if (missing.isEmpty) return;
    _ids.insertAll(0, missing);
    await _prefs?.setStringList(_key, _ids);
    notifyListeners();
  }

  Future<void> clear() async {
    _ids.clear();
    await _prefs?.setStringList(_key, const []);
    notifyListeners();
  }

  /// Splits a stored key back into the two values the detail endpoint needs.
  static (String type, int id)? parseKey(String key) {
    final parts = key.split('/');
    if (parts.length != 2) return null;
    final id = int.tryParse(parts[1]);
    if (id == null) return null;
    return (parts[0], id);
  }
}
