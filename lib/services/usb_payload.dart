import 'dart:convert';

/// Parsing and validation for the USB payload manifest.
///
/// Deliberately pure — no Flutter, no dart:io — so `tool/payload_check.dart`
/// can exercise it under plain `dart` with no device and no stick.
///
/// ## Why there is a secret in here
///
/// This code applies configuration that arrives on a removable drive. Any
/// drive. Without a check, plugging in an unknown stick would let it rewrite
/// the playback source, the API keys and the region on a TV in someone's
/// living room. That is a trust boundary, so the manifest has to prove it came
/// from us before a single field is read.
///
/// A shared secret compiled into the APK is not cryptography and is not meant
/// to be — anyone who unpacks the APK can read it. It is scoped to the actual
/// threat, which is an unrelated stick being plugged into a family TV, not a
/// targeted attack. If that ever stops being the threat, this becomes a
/// signature over the manifest bytes and the parse below is where it goes.
const String payloadSecret = 'obsidian-tl1-2026';

/// A parsed, validated payload. [error] non-null means nothing was applied.
class UsbPayload {
  final String? error;

  /// Identifies this payload so the same stick replugged twice is not
  /// re-applied. Required: without it there is no way to be idempotent.
  final String id;

  /// Settings to write. Only keys actually present in the manifest appear
  /// here, so a payload can change one field without clearing the rest.
  final Map<String, String> settings;

  const UsbPayload._(this.id, this.settings, this.error);

  const UsbPayload.failed(String this.error)
      : id = '',
        settings = const {};

  bool get ok => error == null;

  /// Recognised settings keys, mapped to nothing here — the courier owns the
  /// setters. Anything not on this list is ignored rather than rejected, so an
  /// older APK can still read a newer stick instead of refusing it outright.
  static const Set<String> knownSettings = {
    'tmdbApiKey',
    'youtubeApiKey',
    'sourceTemplate',
    'tvSourceTemplate',
    'watchRegion',
  };

  static UsbPayload parse(String raw) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (e) {
      return const UsbPayload.failed('payload.json is not valid JSON');
    }
    if (decoded is! Map) {
      return const UsbPayload.failed('payload.json must be a JSON object');
    }

    if (decoded['secret'] != payloadSecret) {
      return const UsbPayload.failed(
          'Wrong or missing secret — this stick was not prepared for Obsidian');
    }

    final id = decoded['payloadId'];
    if (id is! String || id.trim().isEmpty) {
      return const UsbPayload.failed('payloadId is required');
    }

    final rawSettings = decoded['settings'];
    if (rawSettings != null && rawSettings is! Map) {
      return const UsbPayload.failed('settings must be a JSON object');
    }

    final settings = <String, String>{};
    if (rawSettings is Map) {
      for (final entry in rawSettings.entries) {
        final k = entry.key;
        final v = entry.value;
        // Values must be strings. A number or bool here means the stick was
        // hand-edited wrong, and silently stringifying it would write
        // nonsense into settings that is then hard to trace back.
        if (k is String && knownSettings.contains(k) && v is String) {
          settings[k] = v;
        }
      }
    }

    return UsbPayload._(id.trim(), settings, null);
  }
}
