import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'launcher_service.dart';
import 'package_triage.dart';

/// Freeing up a television.
///
/// ## What an app can and cannot do here
///
/// Android will not let one app disable another. `pm disable-user` needs the
/// shell uid, which means adb — and adb means a cable and a laptop. There is
/// no version of this that a stick alone can perform.
///
/// So Obsidian does the half it CAN do, which is the half that actually needs
/// judgement: read every package, classify it against what the device scan
/// found, and write out an exact, commented, reversible script. The cable
/// moment then becomes "run this one file" instead of "improvise on a TV in
/// somebody's living room".
///
/// If Device Owner is ever provisioned, the same selection can be applied
/// directly with `setApplicationHidden` and the script becomes optional.
///
/// ## Measurement, not vibes
///
/// Per-app memory is unavailable on API 28 — since API 26 the running-process
/// APIs return only your own process. Rather than invent a number, this
/// records free RAM before and after so the claim can be checked.
class OptimizerService {
  OptimizerService._();
  static final OptimizerService instance = OptimizerService._();

  static const MethodChannel _channel = MethodChannel('obsidian/probe');
  static const String ourPackage = 'com.merlin.obsidian';

  Future<List<TriageEntry>> triage() async {
    if (kIsWeb) return const [];

    final raw = await _channel.invokeMethod<List<Object?>>('inventory');
    if (raw == null) return const [];

    final inventory = raw
        .whereType<Map<Object?, Object?>>()
        .map((m) => m.map((k, v) => MapEntry(k.toString(), v)))
        .toList();

    // The launcher question is asked live, not assumed: whether the TV's own
    // launcher may be touched depends on whether Obsidian has actually taken
    // over HOME right now.
    final home = await LauncherService.instance.currentHome();
    final isOurs = await LauncherService.instance.isDefaultHome();

    return PackageTriage.classify(
      inventory,
      ourPackage: ourPackage,
      currentHome: home,
      obsidianIsHome: isOurs,
    );
  }

  /// Free RAM right now, in megabytes. Null when it cannot be read.
  Future<int?> freeRamMb() async {
    if (kIsWeb) return null;
    try {
      final m = await _channel.invokeMethod<Map<Object?, Object?>>('memory');
      final avail = m?['availBytes'];
      if (avail is int) return avail ~/ (1024 * 1024);
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Writes optimize/restore scripts for [selected] onto the USB stick if one
  /// is plugged in, otherwise into internal storage. Returns where they went.
  ///
  /// Both scripts are written together, always. A disable script without its
  /// matching restore is a trap, and the moment you need the restore is
  /// exactly the moment the TV is in no state to generate one.
  Future<String?> writeScripts(List<TriageEntry> selected) async {
    if (kIsWeb || selected.isEmpty) return null;
    try {
      final dir = await _scriptDir();
      final before = await freeRamMb();

      await File('${dir.path}/obsidian_optimize.sh')
          .writeAsString(PackageTriage.optimizeScript(selected));
      await File('${dir.path}/obsidian_optimize.bat')
          .writeAsString(PackageTriage.optimizeScript(selected, windows: true));
      await File('${dir.path}/obsidian_restore.sh')
          .writeAsString(PackageTriage.restoreScript(selected));
      await File('${dir.path}/obsidian_restore.bat')
          .writeAsString(PackageTriage.restoreScript(selected, windows: true));

      // Appended to the same journal the courier writes, so what was disabled
      // travels home on the stick alongside the scan that justified it.
      await File('${dir.path}/obsidian_journal.log').writeAsString(
        '${DateTime.now().toIso8601String()}  optimize-planned  '
        'freeRamMb=${before ?? "?"}  '
        'packages=${selected.map((e) => e.packageName).join(",")}\n',
        mode: FileMode.append,
      );
      return dir.path;
    } catch (_) {
      return null;
    }
  }

  /// Prefers the removable volume so the scripts leave with the stick.
  Future<Directory> _scriptDir() async {
    try {
      final dirs = await getExternalStorageDirectories();
      if (dirs != null) {
        for (final d in dirs) {
          if (!d.path.startsWith('/storage/emulated')) {
            if (!d.existsSync()) d.createSync(recursive: true);
            return d;
          }
        }
      }
    } catch (_) {
      // Fall through.
    }
    return getApplicationDocumentsDirectory();
  }
}
