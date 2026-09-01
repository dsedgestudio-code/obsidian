import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Audio gain above 100%, for public-domain films with quiet or muddy sound.
///
/// Flutter's own `setVolume` is clamped to 0.0-1.0, so anything above unity has
/// to happen natively. On Android that is LoudnessEnhancer, which compresses
/// rather than clips when the boosted signal exceeds the sample range — so
/// dialogue comes up without the loud parts turning to distortion.
///
/// It is genuinely best-effort. The effect attaches to the global output mix,
/// which stock Android honours and vendor ROMs sometimes do not. [available]
/// records what the device actually did, so the UI can tell the truth instead of
/// showing a slider that moves nothing.
class AudioBoost {
  const AudioBoost._();

  static const MethodChannel _channel = MethodChannel('obsidian/audio');

  /// null = not attempted yet, true/false = what the device reported.
  static bool? available;

  /// 0 dB = off. Above ~15 dB most material starts sounding pumped rather than
  /// louder, which is why the UI caps there.
  static Future<bool> setGainDb(double db) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      available = false;
      return false;
    }
    try {
      final ok = await _channel.invokeMethod<bool>(
        'setBoost',
        {'millibels': (db * 100).round()}, // 100 mB == 1 dB
      );
      available = ok ?? false;
      return available!;
    } on PlatformException catch (e) {
      debugPrint('AudioBoost failed: ${e.message}');
      available = false;
      return false;
    } on MissingPluginException {
      available = false;
      return false;
    }
  }

  /// Always call on leaving the player — a live global audio effect would keep
  /// boosting the TV's other apps.
  static Future<void> release() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<bool>('release');
    } catch (_) {
      // Nothing useful to do if teardown fails.
    }
  }
}
