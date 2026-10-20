import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase/supabase.dart';
import 'package:web/web.dart' as web;

import '../services/my_list_service.dart';
import 'account_config.dart';

/// One watched film or episode.
class Watched {
  final String type;
  final int id;
  final int? season, episode;
  final DateTime at;
  const Watched(this.type, this.id, this.season, this.episode, this.at);
}

/// One file played from the person's own device. Name only.
class PlayedFile {
  final String name;
  final DateTime at;
  const PlayedFile(this.name, this.at);
}

/// The website's accounts: Google sign-in through Supabase, and each
/// person's My List, watch history and My Media list saved to their account.
///
/// Signed out, nothing here runs and the site behaves as it always has (My
/// List in this browser only). Signed in, My List is merged both ways and
/// kept in sync, and plays are recorded. Every row is locked to its owner by
/// the database (website/supabase/schema.sql), not by this code.
class AccountService extends ChangeNotifier {
  AccountService._();
  static final AccountService instance = AccountService._();

  SupabaseClient? _client;
  StreamSubscription<AuthState>? _sub;

  User? get user => _client?.auth.currentUser;
  bool get signedIn => user != null;

  /// Display name from Google, falling back to the email.
  String get name {
    final meta = user?.userMetadata ?? const {};
    return (meta['full_name'] ?? meta['name'] ?? user?.email ?? '') as String;
  }

  String get email => user?.email ?? '';
  String? get avatarUrl =>
      (user?.userMetadata ?? const {})['avatar_url'] as String?;

  /// The My List keys last known to match the account, so a change can be
  /// sent as just what was added or removed.
  Set<String> _synced = {};

  static const _sessionKey = 'obsidian.account.session';

  Future<void> init() async {
    if (!accountsConfigured) return;
    _client = SupabaseClient(
      supabaseUrl,
      supabaseAnonKey,
      authOptions: const AuthClientOptions(
        authFlowType: AuthFlowType.pkce,
        pkceAsyncStorage: _BrowserStorage(),
      ),
    );
    final auth = _client!.auth;

    // Keep the session in this browser across reloads; forget it on sign-out.
    _sub = auth.onAuthStateChange.listen((s) {
      final session = s.session;
      if (session != null) {
        _store(_sessionKey, jsonEncode(session.toJson()));
      } else if (s.event == AuthChangeEvent.signedOut) {
        _remove(_sessionKey);
        _synced = {};
      }
      notifyListeners();
    });

    // Back from Google: the URL carries a one-time code to exchange.
    final code = Uri.base.queryParameters['code'];
    if (code != null) {
      try {
        await auth.exchangeCodeForSession(code);
      } catch (e) {
        debugPrint('Sign-in could not be completed: $e');
      }
      // Drop ?code=... so a reload does not try to use it again.
      web.window.history.replaceState(null, '', Uri.base.path);
    } else {
      final saved = _read(_sessionKey);
      if (saved != null) {
        try {
          await auth.recoverSession(saved);
        } catch (_) {
          _remove(_sessionKey); // expired or revoked elsewhere
        }
      }
    }

    MyListService.instance.addListener(_pushMyList);
    if (signedIn) await _pullMyList();
    notifyListeners();
  }

  /// Sends the browser to Google, which returns here signed in.
  Future<void> signInWithGoogle() async {
    final res = await _client!.auth.getOAuthSignInUrl(
      provider: OAuthProvider.google,
      redirectTo: '${web.window.location.origin}/',
    );
    web.window.location.assign(res.url);
  }

  /// [SignOutScope.local] this device, [SignOutScope.others] every other
  /// device, [SignOutScope.global] everywhere.
  Future<void> signOut(SignOutScope scope) async {
    await _client!.auth.signOut(scope: scope);
    notifyListeners();
  }

  /// Removes the account and every row it owns (cascade in the schema).
  Future<void> deleteAccount() async {
    await _client!.rpc('delete_my_account');
    await _client!.auth.signOut(scope: SignOutScope.local);
    _remove(_sessionKey);
    notifyListeners();
  }

  // ------------------------------------------------------------ My List

  /// After sign-in: what the account has is added here, and what this browser
  /// had is added to the account. Nothing is lost on either side.
  Future<void> _pullMyList() async {
    final rows = await _client!
        .from('my_list')
        .select('item_key, added_at')
        .order('added_at');
    final remote = [for (final r in rows) r['item_key'] as String];
    await MyListService.instance.addKeys(remote);
    final local = MyListService.instance.ids.toSet();
    final toUpload = local.difference(remote.toSet());
    if (toUpload.isNotEmpty) {
      await _client!.from('my_list').upsert([
        for (final k in toUpload) {'user_id': user!.id, 'item_key': k},
      ]);
    }
    _synced = local;
  }

  Future<void> _pushMyList() async {
    if (!signedIn) return;
    final now = MyListService.instance.ids.toSet();
    final added = now.difference(_synced);
    final removed = _synced.difference(now);
    _synced = now;
    try {
      if (added.isNotEmpty) {
        await _client!.from('my_list').upsert([
          for (final k in added) {'user_id': user!.id, 'item_key': k},
        ]);
      }
      if (removed.isNotEmpty) {
        await _client!
            .from('my_list')
            .delete()
            .eq('user_id', user!.id)
            .inFilter('item_key', removed.toList());
      }
    } catch (e) {
      debugPrint('My List sync failed: $e');
    }
  }

  // ------------------------------------------------------- History, media

  /// A film or episode started in the player. One row per title, newest kept.
  Future<void> recordWatch(String type, int id, {int? season, int? episode}) async {
    if (!signedIn) return;
    try {
      await _client!.from('watch_history').upsert({
        'user_id': user!.id,
        'item_key': '$type/$id',
        'season': season,
        'episode': episode,
        'watched_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (e) {
      debugPrint('History not saved: $e');
    }
  }

  Future<void> recordMyMedia(String name) async {
    if (!signedIn) return;
    try {
      await _client!.from('my_media').upsert({
        'user_id': user!.id,
        'name': name.length > 300 ? name.substring(0, 300) : name,
        'played_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (e) {
      debugPrint('My Media not saved: $e');
    }
  }

  Future<List<Watched>> history() async {
    final rows = await _client!
        .from('watch_history')
        .select()
        .order('watched_at', ascending: false)
        .limit(100);
    return [
      for (final r in rows)
        if ((r['item_key'] as String).split('/') case [final t, final i])
          Watched(t, int.parse(i), r['season'] as int?, r['episode'] as int?,
              DateTime.parse(r['watched_at'] as String).toLocal()),
    ];
  }

  Future<void> clearHistory() =>
      _client!.from('watch_history').delete().eq('user_id', user!.id);

  Future<List<PlayedFile>> myMedia() async {
    final rows = await _client!
        .from('my_media')
        .select()
        .order('played_at', ascending: false)
        .limit(100);
    return [
      for (final r in rows)
        PlayedFile(r['name'] as String,
            DateTime.parse(r['played_at'] as String).toLocal()),
    ];
  }

  Future<void> clearMyMedia() =>
      _client!.from('my_media').delete().eq('user_id', user!.id);

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}

String? _read(String key) => web.window.localStorage.getItem(key);
void _store(String key, String value) =>
    web.window.localStorage.setItem(key, value);
void _remove(String key) => web.window.localStorage.removeItem(key);

/// Holds the PKCE code verifier between leaving for Google and coming back.
class _BrowserStorage extends GotrueAsyncStorage {
  const _BrowserStorage();

  @override
  Future<String?> getItem({required String key}) async => _read(key);

  @override
  Future<void> setItem({required String key, required String value}) async =>
      _store(key, value);

  @override
  Future<void> removeItem({required String key}) async => _remove(key);
}
