import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants/api_constants.dart';

/// Runtime configuration, persisted on the device.
///
/// Everything here used to be a `const` you had to edit in Dart and rebuild an
/// APK for. On a TV you sideload over USB that is a terrible loop — so the API
/// keys, the region and the playback source now live here and are editable from
/// the Settings screen.
///
/// A compiled-in default still ships for each value, so a fresh install with no
/// settings behaves exactly as the constants did.
class SettingsService extends ChangeNotifier {
  SettingsService._();
  static final SettingsService instance = SettingsService._();

  static const _kTmdbKey = 'tmdb_api_key';
  static const _kYoutubeKey = 'youtube_api_key';
  static const _kRegion = 'watch_region';
  static const _kSourceTemplate = 'source_template';
  static const _kTvTemplate = 'tv_source_template';
  static const _kAudioLang = 'preferred_audio_language';

  SharedPreferences? _prefs;

  String _tmdbApiKey = '';
  String _youtubeApiKey = '';
  String _watchRegion = 'IN';
  String _sourceTemplate = '';
  String _tvTemplate = '';

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    _tmdbApiKey = _prefs?.getString(_kTmdbKey) ?? '';
    _youtubeApiKey = _prefs?.getString(_kYoutubeKey) ?? '';
    _watchRegion = _prefs?.getString(_kRegion) ?? 'IN';
    _sourceTemplate = _prefs?.getString(_kSourceTemplate) ?? '';
    _tvTemplate = _prefs?.getString(_kTvTemplate) ?? '';

    _audioLang = _prefs?.getString(_kAudioLang) ?? 'en';
    notifyListeners();
  }

  String get tmdbApiKey => _tmdbApiKey;
  /// Stored value wins; the compiled-in constant catches the empty case — same
  /// shape as the TMDB key and the source template. The placeholder counts as
  /// unset, so an unedited constant never gets sent to Google as a real key.
  String get youtubeApiKey {
    // Never in the browser build: the key would ship to every visitor, and
    // it only adds an optional check before playback.
    if (kIsWeb) return '';
    if (_youtubeApiKey.isNotEmpty) return _youtubeApiKey;
    return defaultYoutubeApiKey == 'YOUR_YOUTUBE_API_KEY_HERE'
        ? ''
        : defaultYoutubeApiKey;
  }

  /// True when the key came from the constant rather than from Settings.
  bool get usingDefaultYoutubeKey =>
      _youtubeApiKey.isEmpty && youtubeApiKey.isNotEmpty;
  String get watchRegion => _watchRegion;

  /// The live template: what Settings stored, falling back to the compiled-in
  /// [defaultSourceTemplate].
  ///
  /// The fallback is what makes this survive a dev environment that throws
  /// storage away — see the note on that constant. Same shape as the TMDB key:
  /// stored value wins, constant catches the empty case.
  ///
  /// Placeholders substituted at play time:
  ///   {id}       TMDB id of the title
  ///   {type}     'movie' or 'tv'
  ///   {title}    the title text, URL-encoded
  ///   {season}   season number, 1 when unknown
  ///   {episode}  episode number, 1 when unknown
  ///
  /// HARDCODED since 2026-09-25: a template typed into Settings by mistake
  /// silently broke playback, so stored values are now ignored and the
  /// Settings rows are gone. Change the constant in api_constants.dart.
  String get sourceTemplate => defaultSourceTemplate;

  /// True when the template came from the compiled-in constant rather than
  /// from Settings, so the UI can say which one is in play.
  bool get usingDefaultSource =>
      _sourceTemplate.isEmpty && defaultSourceTemplate.trim().isNotEmpty;

  bool get hasTmdbKey => _tmdbApiKey.trim().isNotEmpty;
  /// Reads through the getter so a hardcoded key counts as configured. Checking
  /// the stored field directly is the bug that made the source template report
  /// "not set" while a perfectly good default sat right there.
  bool get hasYoutubeKey => youtubeApiKey.trim().isNotEmpty;
  /// Reads through [sourceTemplate], so the compiled-in default counts as a
  /// configured source. Checking the stored field directly is what made the
  /// player claim "not set" while a perfectly good default was available.
  bool get hasSource => sourceTemplate.trim().isNotEmpty;

  /// The template used for series.
  ///
  /// Falls back to the movie template when unset, so a source that genuinely
  /// uses one shape needs no second value. Kept separate because most sources
  /// do NOT: a movie takes an id, a series takes id/season/episode as extra
  /// path segments, and one string cannot be both.
  String get tvTemplate {
    // Hardcoded — see [sourceTemplate].
    if (defaultTvSourceTemplate.trim().isNotEmpty) {
      return defaultTvSourceTemplate;
    }
    return sourceTemplate;
  }

  bool get hasTvTemplate => tvTemplate.trim().isNotEmpty;

  /// Builds the playback URL for a title, or null when no source is configured.
  ///
  /// [season] and [episode] default to 1 rather than being omitted: a template
  /// containing {season}/{episode} must always produce a valid URL, and an
  /// unsubstituted placeholder left in a path is a guaranteed 404.
  /// [lang] overrides the global preference for one title, which is what the
  /// audio picker on the detail screen sets. Null keeps the global default.
  String? playbackUrlFor({
    required int id,
    required String type,
    required String title,
    int season = 1,
    int episode = 1,
    String? lang,
    int source = 0,
  }) {
    // 0 is vidsrc; 1.. index [backupSources].
    final t = source == 0
        ? (type == 'tv' ? tvTemplate : sourceTemplate).trim()
        : (type == 'tv'
              ? backupSources[source - 1].$3
              : backupSources[source - 1].$2);
    if (t.isEmpty) return null;
    return t
        .replaceAll('{id}', '$id')
        .replaceAll('{type}', type)
        .replaceAll('{season}', '$season')
        .replaceAll('{episode}', '$episode')
        // Audio language, for sources that can serve a dub. TMDB cannot tell
        // us which dubs exist for a title - nobody publishes that in a
        // queryable form - so this is passed straight through to the source
        // and it decides. A provider that ignores the parameter simply serves
        // its default track, which is the old behaviour.
        .replaceAll('{lang}', lang ?? preferredAudioLanguage)
        .replaceAll('{title}', Uri.encodeComponent(title));
  }

  /// ISO 639-1, lower case. Substituted into a source template as {lang}.
  /// 'hi' Hindi, 'ur' Urdu, 'en' English.
  String _audioLang = 'en';
  String get preferredAudioLanguage => _audioLang;

  Future<void> setPreferredAudioLanguage(String v) async {
    _audioLang = v.trim().toLowerCase();
    await _prefs?.setString(_kAudioLang, _audioLang);
    notifyListeners();
  }

  Future<void> setTvTemplate(String v) async {
    _tvTemplate = v.trim();
    await _prefs?.setString(_kTvTemplate, _tvTemplate);
    notifyListeners();
  }

  Future<void> setTmdbApiKey(String v) async {
    _tmdbApiKey = v.trim();
    await _prefs?.setString(_kTmdbKey, _tmdbApiKey);
    notifyListeners();
  }

  Future<void> setYoutubeApiKey(String v) async {
    _youtubeApiKey = v.trim();
    await _prefs?.setString(_kYoutubeKey, _youtubeApiKey);
    notifyListeners();
  }

  Future<void> setWatchRegion(String v) async {
    _watchRegion = v.trim().toUpperCase();
    await _prefs?.setString(_kRegion, _watchRegion);
    notifyListeners();
  }

  Future<void> setSourceTemplate(String v) async {
    _sourceTemplate = v.trim();
    await _prefs?.setString(_kSourceTemplate, _sourceTemplate);
    notifyListeners();
  }
}
