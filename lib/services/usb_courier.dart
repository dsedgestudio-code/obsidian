import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'sentinel.dart';
import 'settings_service.dart';
import 'system_probe_service.dart';
import 'usb_payload.dart';

/// The USB courier: instructions in, report out.
///
/// The stick is the delivery mechanism for this whole project, because the TV
/// lives in another house and the person holding the stick is not going to run
/// adb. Plug it in and Obsidian configures itself, scans the device, and
/// writes what it found back onto the same stick to be carried home.
///
/// ## The one thing a USB cannot do
///
/// Android has no autorun. Mounting a volume broadcasts ACTION_MEDIA_MOUNTED
/// and nothing else — a stick cannot install or start anything by itself. So
/// Obsidian has to be installed once, by hand, from the TV's file manager.
/// After that it is resident and every later plug-in is fully automatic. That
/// first install is not a gap we can close; it is how the platform works.
///
/// ## Where things are read and written
///
/// On API 28 a removable volume's ROOT is readable with READ_EXTERNAL_STORAGE
/// but NOT writable by an app — only the Storage Access Framework can write
/// there, and SAF needs a human picking a folder. What an app *can* write is
/// its own directory on that same volume, which is what
/// getExternalStorageDirectories() hands back. So:
///
///   read   /storage/XXXX-XXXX/obsidian/payload.json
///   write  /storage/XXXX-XXXX/Android/data/com.merlin.obsidian/files/
///
/// Both are on the stick. Whoever carries it back just looks in the second
/// folder. No root, no adb, no SAF prompt on a TV nobody is sitting at.
class UsbCourier {
  UsbCourier._();
  static final UsbCourier instance = UsbCourier._();

  static const MethodChannel _channel = MethodChannel('obsidian/usb');

  /// Where the payload is expected on the stick, relative to the volume root.
  static const String payloadPath = 'obsidian/payload.json';

  /// Surfaced so the UI can show what the last plug-in did without the courier
  /// needing to know anything about widgets.
  final ValueNotifier<CourierRun?> lastRun = ValueNotifier<CourierRun?>(null);

  bool _busy = false;

  /// Call once at startup. Wires the mount broadcast and sweeps whatever is
  /// already mounted — a stick left in the TV over a power cycle never
  /// broadcasts anything, so start-up has to look for itself.
  Future<void> start() async {
    if (kIsWeb) return;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'mediaMounted') {
        // The volume takes a moment to become readable after the broadcast.
        await Future<void>.delayed(const Duration(milliseconds: 800));
        await sweep();
      }
      return null;
    });
    await sweep();
  }

  /// Looks at every removable volume for a payload and acts on the first one
  /// that carries a valid manifest.
  ///
  /// Overlapping sweeps are dropped rather than queued: the mount broadcast
  /// and the start-up sweep routinely fire within a second of each other, and
  /// applying the same payload twice concurrently is the one way this could
  /// corrupt its own journal.
  Future<CourierRun?> sweep() async {
    if (kIsWeb || _busy) return null;
    _busy = true;
    try {
      final run = await _sweep();
      if (run != null) lastRun.value = run;
      return run;
    } finally {
      _busy = false;
    }
  }

  Future<CourierRun?> _sweep() async {
    if (!await _ensurePermission()) {
      return CourierRun.failed(
          'Storage permission refused — cannot read the stick. '
          'Grant it and replug.');
    }

    for (final root in _volumeRoots()) {
      final file = File('${root.path}/$payloadPath');
      String raw;
      try {
        if (!file.existsSync()) continue;
        raw = file.readAsStringSync();
      } catch (_) {
        // Unreadable volume — a stick that vanished mid-sweep, or a mount we
        // have no rights to. Neither is worth failing the whole run over.
        continue;
      }

      final payload = UsbPayload.parse(raw);
      if (!payload.ok) return CourierRun.failed(payload.error!);
      return _apply(payload, root);
    }
    return null; // No stick carrying a payload. Not an error.
  }

  Future<CourierRun> _apply(UsbPayload payload, Directory volume) async {
    final steps = <String>[];
    final alreadyDone = await _journalHas(payload.id);

    if (alreadyDone) {
      // Replugging the same stick must not re-apply settings the user has
      // since changed by hand on the TV. The scan still runs, because a fresh
      // report is the whole point of carrying the stick back.
      steps.add('Payload "${payload.id}" already applied — settings skipped');
    } else if (payload.settings.isEmpty) {
      steps.add('No settings in payload');
    } else {
      final s = SettingsService.instance;
      for (final e in payload.settings.entries) {
        switch (e.key) {
          case 'tmdbApiKey':
            await s.setTmdbApiKey(e.value);
          case 'youtubeApiKey':
            await s.setYoutubeApiKey(e.value);
          case 'sourceTemplate':
            await s.setSourceTemplate(e.value);
          case 'tvSourceTemplate':
            await s.setTvTemplate(e.value);
          case 'watchRegion':
            await s.setWatchRegion(e.value);
        }
        // Values are never logged. Two of these are API keys and one is the
        // playback source; the report goes home on a stick that gets handed
        // around, so it records that a field changed, never to what.
        steps.add('Set ${e.key}');
      }
      await _journalAdd(payload.id);
    }

    final out = await _writeBack(volume, payload.id, steps);
    steps.add(out == null
        ? 'Could not write the report back to the stick'
        : 'Report written to $out');

    return CourierRun(payload.id, steps, null);
  }

  /// Writes the device scan and a run journal into our own directory on the
  /// stick we just read from, falling back to internal storage if that volume
  /// has no app directory (which happens when the stick is mounted read-only).
  Future<String?> _writeBack(
      Directory volume, String payloadId, List<String> steps) async {
    try {
      final dir =
          await _appDirOn(volume) ?? await getApplicationDocumentsDirectory();

      final report = await SystemProbeService.instance.run();
      await File('${dir.path}/obsidian_device_scan.txt')
          .writeAsString(report.toReport());

      // What CHANGED since the stick was last here. The full scan says what
      // the device is; this says what somebody did to it between visits,
      // which is the thing that is otherwise impossible to reconstruct.
      final diff = await Sentinel.instance.captureAndDiff();
      final invariants = await Sentinel.instance.invariants();
      final b = StringBuffer()
        ..writeln('OBSIDIAN — SINCE LAST VISIT')
        ..writeln(DateTime.now().toIso8601String())
        ..writeln('=' * 60)
        ..writeln()
        ..writeln('MUST STAY TRUE');
      for (final i in invariants) {
        b.writeln('  [${i.holds ? "ok" : (i.critical ? "FAIL" : "warn")}] '
            '${i.name}');
        b.writeln('        ${i.detail}');
      }
      b
        ..writeln()
        ..writeln('=' * 60)
        ..writeln()
        ..writeln(Sentinel.instance.formatDiff(diff));
      await File('${dir.path}/obsidian_changes.txt').writeAsString(b.toString());

      // Append, never overwrite: every trip the stick makes is one more line,
      // so the history of what this TV has had done to it travels with it.
      final stamp = DateTime.now().toIso8601String();
      await File('${dir.path}/obsidian_journal.log').writeAsString(
        '$stamp  payload=$payloadId  ${steps.join(' | ')}\n',
        mode: FileMode.append,
      );
      return dir.path;
    } catch (_) {
      return null;
    }
  }

  Future<Directory?> _appDirOn(Directory volume) async {
    try {
      final dirs = await getExternalStorageDirectories();
      if (dirs == null) return null;
      for (final d in dirs) {
        if (d.path.startsWith(volume.path)) {
          if (!d.existsSync()) d.createSync(recursive: true);
          return d;
        }
      }
    } catch (_) {
      // Fall through to the caller's internal-storage fallback.
    }
    return null;
  }

  /// Removable volumes only. `emulated` is the built-in storage and `self` is
  /// a symlink to it; neither is ever the stick somebody just plugged in.
  List<Directory> _volumeRoots() {
    try {
      return Directory('/storage').listSync().whereType<Directory>().where((d) {
        final name = d.path.split('/').last;
        return name != 'emulated' && name != 'self';
      }).toList();
    } catch (_) {
      return const [];
    }
  }

  Future<bool> _ensurePermission() async {
    try {
      if (await _channel.invokeMethod<bool>('hasStoragePermission') ?? false) {
        return true;
      }
      return await _channel.invokeMethod<bool>('requestStoragePermission') ??
          false;
    } catch (_) {
      // Old APK without the channel method. Try the read anyway — the worst
      // case is the file read fails and the sweep finds nothing.
      return true;
    }
  }

  /// Applied payload ids live in internal storage, not on the stick, so that
  /// idempotency is a property of THIS TV. The same stick handed to a second
  /// device must still configure that one.
  Future<File> _journalFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/applied_payloads.txt');
  }

  Future<bool> _journalHas(String id) async {
    try {
      final f = await _journalFile();
      if (!f.existsSync()) return false;
      return f.readAsLinesSync().contains(id);
    } catch (_) {
      return false;
    }
  }

  Future<void> _journalAdd(String id) async {
    try {
      final f = await _journalFile();
      await f.writeAsString('$id\n', mode: FileMode.append);
    } catch (_) {
      // A journal we cannot write means the payload re-applies next plug-in.
      // Wasteful, not harmful — and better than failing the run outright.
    }
  }
}

class CourierRun {
  final String payloadId;
  final List<String> steps;
  final String? error;

  const CourierRun(this.payloadId, this.steps, this.error);
  const CourierRun.failed(String this.error)
      : payloadId = '',
        steps = const [];

  bool get ok => error == null;
}
