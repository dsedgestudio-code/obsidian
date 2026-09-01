import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'launcher_service.dart';

/// Crash-loop detection, and the one thing standing between a bad build and a
/// TV that will not turn on properly in another house.
///
/// ## The failure this exists for
///
/// Once Obsidian is HOME, a crash during startup is not an app problem, it is
/// a device problem: Android relaunches HOME, Obsidian crashes again, and the
/// screen never gets far enough for anyone to press anything. No settings
/// screen, no escape button, nothing to aim a remote at. An in-app "go back to
/// the old launcher" control is useless because the crash happens before it
/// can be drawn.
///
/// So the escape has to fire BEFORE any UI exists, driven by evidence from the
/// *previous* run rather than by the current one.
///
/// ## How
///
/// A marker file is written before start-up work begins and deleted once the
/// app has actually rendered. Finding a marker at launch therefore means the
/// last run died before it ever drew a frame. Two of those in a row and
/// Obsidian gives up the HOME role by itself, so the next press of HOME lands
/// on the TV's own launcher, and comes up in a plain screen explaining what
/// happened.
///
/// Two, not one: a single dirty marker is also what a power cut during
/// start-up looks like, and yanking the launcher because someone pulled the
/// plug would be its own bug.
class SafeMode {
  SafeMode._();
  static final SafeMode instance = SafeMode._();

  /// How many consecutive failed starts before the HOME role is surrendered.
  static const int threshold = 2;

  bool _active = false;
  int _strikes = 0;

  /// True when this run came up after repeated failed starts. The UI shows a
  /// recovery screen instead of the app.
  bool get active => _active;
  int get strikes => _strikes;

  Future<File?> _marker() async {
    try {
      final dir = await getApplicationSupportDirectory();
      return File('${dir.path}/startup_marker');
    } catch (_) {
      return null;
    }
  }

  /// Call before any risky start-up work. Returns true if the app should come
  /// up in safe mode instead of normally.
  ///
  /// Failing to read or write the marker returns false — a device where we
  /// cannot track health is not a device we should refuse to boot on.
  Future<bool> begin() async {
    if (kIsWeb) return false;
    final f = await _marker();
    if (f == null) return false;

    try {
      _strikes = f.existsSync()
          ? (int.tryParse(f.readAsStringSync().trim()) ?? 0)
          : 0;

      if (_strikes >= threshold) {
        _active = true;
        // Surrender HOME before drawing anything. This is the whole point:
        // by the time a human sees this screen, the TV can already be
        // recovered with the remote's HOME button alone.
        await LauncherService.instance.setHomeEnabled(false);
        return true;
      }

      f.writeAsStringSync('${_strikes + 1}');
      return false;
    } catch (_) {
      return false;
    }
  }

  /// Call once the app has genuinely rendered. Clears the strike count.
  ///
  /// Deliberately NOT called at the end of main(): reaching the end of main()
  /// only proves start-up code ran, not that anything appeared on screen, and
  /// a build that initialises fine and then throws in its first build() is
  /// exactly the failure this is guarding against.
  Future<void> markHealthy() async {
    if (kIsWeb || _active) return;
    try {
      final f = await _marker();
      if (f != null && f.existsSync()) f.deleteSync();
    } catch (_) {
      // A marker we cannot delete costs one false strike, which the threshold
      // of two absorbs.
    }
  }

  /// Leave safe mode and try a normal start again.
  Future<void> reset() async {
    try {
      final f = await _marker();
      if (f != null && f.existsSync()) f.deleteSync();
    } catch (_) {
      // Nothing useful to do; the user can still reinstall.
    }
    _active = false;
    _strikes = 0;
  }
}
