import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'launcher_service.dart';
import 'safe_mode.dart';
import 'snapshot_diff.dart';
import 'system_probe_service.dart';

/// What Obsidian knows about the machine it is living on, and what changed.
///
/// The device is going to be worked on by somebody standing in front of it,
/// possibly over several visits, possibly with a laptop and possibly without.
/// Sentinel is the part that answers "did that actually do anything" after the
/// fact, from the device itself, instead of from memory.
///
/// Three jobs:
///
///   snapshot   the full probe output, kept on disk with a timestamp
///   diff       this snapshot against the previous one, noise removed
///   invariants a handful of safety checks that need no history at all
///
/// Snapshots live in internal storage so they survive the stick being pulled,
/// and are copied out to the stick by the courier so they travel home.
class Sentinel {
  Sentinel._();
  static final Sentinel instance = Sentinel._();

  /// Enough history to see a change and the state before it, without letting
  /// a few hundred values per snapshot grow without bound on a device with
  /// 2.8GB free and no one watching it.
  static const int keep = 8;

  Future<Directory> _dir() async {
    final base = await getApplicationSupportDirectory();
    final d = Directory('${base.path}/snapshots');
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  /// Newest first.
  Future<List<File>> _files() async {
    try {
      final d = await _dir();
      final files = d
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.json'))
          .toList()
        ..sort((a, b) => b.path.compareTo(a.path));
      return files;
    } catch (_) {
      return const [];
    }
  }

  /// Takes a snapshot and stores it. Returns the flattened form.
  Future<Map<String, String>> capture() async {
    final report = await SystemProbeService.instance.run();
    final raw = <String, Object?>{
      'native': report.native,
      'props': report.props,
      'proc': report.proc,
      'storage': report.storage,
      'selinux': report.selinux,
      'rootIndicators': report.rootIndicators,
    };

    try {
      final d = await _dir();
      // Sortable filename, so ordering by name is ordering by time and no
      // parsing is needed to find the previous one.
      final stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .replaceAll('.', '-');
      await File('${d.path}/$stamp.json').writeAsString(jsonEncode(raw));
      await _prune();
    } catch (_) {
      // A snapshot we cannot store is still a snapshot we can diff nothing
      // against; the caller gets the flattened data either way.
    }

    return SnapshotFlattener.flatten(raw);
  }

  Future<void> _prune() async {
    final files = await _files();
    for (final f in files.skip(keep)) {
      try {
        f.deleteSync();
      } catch (_) {
        // Next prune will retry.
      }
    }
  }

  /// The most recent STORED snapshot before [skip] newest ones.
  Future<Map<String, String>?> stored({int skip = 0}) async {
    final files = await _files();
    if (files.length <= skip) return null;
    try {
      final raw = jsonDecode(files[skip].readAsStringSync());
      return SnapshotFlattener.flatten(raw);
    } catch (_) {
      return null;
    }
  }

  /// Capture now and diff against the previous stored snapshot.
  ///
  /// Null means there is no previous one — the first run on a device produces
  /// a baseline and nothing to compare it to, which is not a failure.
  Future<SnapshotDiff?> captureAndDiff() async {
    // Read the previous BEFORE capturing, or capture() writes the file that
    // then gets read back as its own "previous" and every diff is empty.
    final previous = await stored();
    final now = await capture();
    if (previous == null) return null;
    return SnapshotFlattener.diff(previous, now);
  }

  Future<int> snapshotCount() async => (await _files()).length;

  /// Safety checks that need no baseline and no configuration.
  ///
  /// Deliberately short. These are the four things that, if wrong, either lock
  /// somebody out of a television or close a door permanently — not a general
  /// health dashboard, which is what Diagnostics already is.
  Future<List<Invariant>> invariants() async {
    final out = <Invariant>[];

    // 1. There is always a way back.
    final others = await LauncherService.instance.otherHomeApps();
    final weAreHome = await LauncherService.instance.isDefaultHome();
    out.add(Invariant(
      'A launcher other than Obsidian exists',
      others.isNotEmpty,
      others.isEmpty
          ? 'NOTHING to fall back on. If Obsidian fails to start, the TV has no '
              'home screen. Re-enable the TV\'s own launcher before anything '
              'else.'
          : '${others.length} available: ${others.join(", ")}',
      critical: weAreHome,
    ));

    // 2. The door that shuts for good.
    final report = await SystemProbeService.instance.run();
    final owner = report.native['deviceOwner'];
    final accounts = (owner is Map) ? owner['accountCount'] : null;
    final already = (owner is Map) && owner['alreadyDeviceOwner'] == true;
    out.add(Invariant(
      'Device Owner still possible',
      already || accounts == 0,
      already
          ? 'Already provisioned.'
          : accounts == 0
              ? 'No accounts on the device, so provisioning will still be '
                  'accepted. It stops being accepted the moment anyone signs '
                  'into Google here, and a factory reset is the only way back.'
              : '$accounts account(s) present. Device Owner can no longer be '
                  'set without a factory reset.',
      critical: true,
    ));

    // 3. Not quietly failing to start.
    out.add(Invariant(
      'Not in a start-up failure loop',
      SafeMode.instance.strikes == 0,
      SafeMode.instance.strikes == 0
          ? 'Last start was clean.'
          : '${SafeMode.instance.strikes} failed start(s) recorded. At '
              '${SafeMode.threshold} Obsidian gives up the home screen by '
              'itself.',
    ));

    // 4. Room to actually run.
    final mem = report.native['memory'];
    final avail = (mem is Map) ? mem['availBytes'] : null;
    final availMb = avail is int ? avail ~/ (1024 * 1024) : null;
    out.add(Invariant(
      'Free memory above 150MB',
      availMb != null && availMb >= 150,
      availMb == null
          ? 'Could not read available memory.'
          : '$availMb MB free of ${((mem as Map)['totalBytes'] as int? ?? 0) ~/ (1024 * 1024)} MB. '
              'The per-app heap cap is what usually bites first, but below '
              '150MB free the low-memory killer starts taking the launcher.',
    ));

    return out;
  }

  /// Human-readable, for the screen and for the file that goes home on the
  /// stick.
  String formatDiff(SnapshotDiff? d) {
    if (d == null) {
      return 'First snapshot on this device — nothing to compare against yet.\n'
          'Take another one after making a change and this will show what moved.';
    }
    final b = StringBuffer();
    if (d.isEmpty) {
      b.writeln('No significant change since the last snapshot.');
    } else {
      if (d.changed.isNotEmpty) {
        b.writeln('CHANGED (${d.changed.length})');
        for (final c in d.changed) {
          b.writeln('  ${c.key}');
          b.writeln('      was: ${c.before}');
          b.writeln('      now: ${c.after}');
        }
      }
      if (d.added.isNotEmpty) {
        b.writeln();
        b.writeln('APPEARED (${d.added.length})');
        for (final c in d.added) {
          b.writeln('  ${c.key} = ${c.after}');
        }
      }
      if (d.removed.isNotEmpty) {
        b.writeln();
        b.writeln('GONE (${d.removed.length})');
        for (final c in d.removed) {
          b.writeln('  ${c.key} (was ${c.before})');
        }
      }
    }
    if (d.volatile.isNotEmpty) {
      b.writeln();
      b.writeln('Expected to vary (${d.volatile.length}) — memory, thermals, '
          'uptime:');
      for (final c in d.volatile) {
        b.writeln('  ${c.key}: ${c.before} -> ${c.after}');
      }
    }
    return b.toString();
  }
}

class Invariant {
  final String name;
  final bool holds;
  final String detail;

  /// A failure here is not a warning — it means somebody is locked out of a
  /// television, or a door has shut permanently.
  final bool critical;

  const Invariant(this.name, this.holds, this.detail,
      {this.critical = false});
}
