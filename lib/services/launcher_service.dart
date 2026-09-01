import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Control over the HOME alias — whether Obsidian is an app or the OS.
///
/// The alias is declared disabled in the manifest and toggled at runtime, so
/// "become the launcher" and "stop being the launcher" are the same one-line
/// operation in both directions. That symmetry is the whole safety story: the
/// escape hatch is not extra machinery bolted on afterwards, it is the same
/// switch turned the other way.
class LauncherService {
  LauncherService._();
  static final LauncherService instance = LauncherService._();

  static const MethodChannel _channel = MethodChannel('obsidian/launcher');

  Future<T?> _call<T>(String method, [Map<String, Object?>? args]) async {
    if (kIsWeb) return null;
    try {
      return await _channel.invokeMethod<T>(method, args);
    } catch (_) {
      // Non-Android, or an APK older than the channel. Every caller treats
      // null as "unknown" and shows that rather than guessing.
      return null;
    }
  }

  /// Is the HOME alias switched on — i.e. does Obsidian appear in the list of
  /// things that can be the launcher at all?
  Future<bool> isHomeEnabled() async =>
      await _call<bool>('isHomeEnabled') ?? false;

  /// Is Obsidian the launcher the TV actually uses right now? Being enabled is
  /// not the same as being chosen: with two candidates and no default, Android
  /// asks the user each time.
  Future<bool> isDefaultHome() async =>
      await _call<bool>('isDefaultHome') ?? false;

  Future<String?> currentHome() => _call<String>('currentHome');

  /// Other packages that can act as HOME. This is the fallback set, and it is
  /// checked before Obsidian is ever allowed to take over.
  Future<List<String>> otherHomeApps() async {
    final raw = await _call<List<Object?>>('otherHomeApps');
    return raw?.whereType<String>().toList() ?? const [];
  }

  /// Turning HOME **on** is refused when nothing else can be HOME.
  ///
  /// If Obsidian were the only launcher on the device and it later crashed on
  /// startup, there would be nothing to fall back to and no way to reach a
  /// settings screen to fix it — the TV would boot to a black rectangle. The
  /// scan on 2026-09-01 found two other HOME apps on the target
  /// (com.cvte.tv.launcher.space and a factory leftover), so this check costs
  /// nothing there and refuses on a device where it would be a trap.
  ///
  /// Turning HOME **off** is never refused. The way out is always open.
  Future<HomeToggleResult> setHomeEnabled(bool enabled) async {
    if (enabled) {
      final others = await otherHomeApps();
      if (others.isEmpty) {
        return const HomeToggleResult(
          false,
          'Refused: no other launcher is installed, so there would be no way '
          'back if Obsidian failed to start. Install or re-enable the TV\'s '
          'own launcher first.',
        );
      }
    }
    final now = await _call<bool>('setHomeEnabled', {'enabled': enabled});
    if (now == null) {
      return const HomeToggleResult(false, 'Not supported on this device.');
    }
    return HomeToggleResult(now, null);
  }

  /// Best effort — this panel has no Settings app, so it may do nothing.
  /// Disabling the alias is the escape that always works.
  Future<bool> openHomeSettings() async =>
      await _call<bool>('openHomeSettings') ?? false;
}

class HomeToggleResult {
  /// The state the alias is actually in now, not the state that was asked for.
  final bool enabled;
  final String? error;
  const HomeToggleResult(this.enabled, this.error);
  bool get ok => error == null;
}
