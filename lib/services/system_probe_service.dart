import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// One-shot capability scan of the actual device.
///
/// Purpose: replace every assumption in the OS plan with a measured fact.
/// Can this app become Device Owner, or does the device need a factory reset
/// first? Does the panel hardware-decode H.264? Which launcher owns HOME? What
/// streaming apps exist to hand playback off to? None of that is knowable from
/// a desktop, and all of it changes what is worth building.
///
/// Everything here is a READ. Nothing changes device state, nothing is sent
/// anywhere. The output is a plain-text report you copy or save to a file.
class SystemProbeService {
  SystemProbeService._();
  static final SystemProbeService instance = SystemProbeService._();

  static const MethodChannel _channel = MethodChannel('obsidian/probe');

  /// Properties worth naming individually. A full `getprop` dump runs to
  /// thousands of lines; these are the ones that decide something.
  static const List<String> _props = [
    // SoC identity — decides GPU class and whether anyone has ever rooted it
    'ro.board.platform',
    'ro.hardware',
    'ro.hardware.chipname',
    'ro.chipname',
    'ro.mediatek.platform',
    'ro.arch',
    // Vendor
    'ro.product.brand',
    'ro.product.manufacturer',
    'ro.product.model',
    'ro.product.name',
    'ro.build.version.release',
    'ro.build.version.sdk',
    'ro.build.fingerprint',
    'ro.build.date',
    'ro.build.type',
    'ro.build.tags',
    // Security posture — whether privileged paths are even conceivable
    'ro.secure',
    'ro.debuggable',
    'ro.adb.secure',
    'ro.boot.verifiedbootstate',
    'ro.boot.flash.locked',
    'ro.oem_unlock_supported',
    'sys.oem_unlock_allowed',
    // Can this machine be REACHED by adb at all — the question everything
    // else now depends on.
    //
    // A television almost never exposes a USB *device* port; the ones on the
    // back are host ports, for sticks. So adb over USB is usually impossible
    // here regardless of settings, and adb over the network is the only way
    // in. A non-empty tcp port means it is already listening.
    'service.adb.tcp.port',
    'persist.adb.tcp.port',
    'sys.usb.config',
    'sys.usb.state',
    // Preflight for any later /system change: if verity is enforcing, a
    // modified system partition fails verification and the box will not boot.
    'ro.boot.veritymode',
    'ro.boot.verifiedboot',
    // TV specifics
    'ro.build.characteristics',
    'persist.sys.timezone',
  ];

  Future<ProbeReport> run() async {
    final native = await _native();
    final props = await _getProps();
    final proc = await _procInfo();
    final storage = await _storage();
    final selinux = await _selinux();
    final root = await _rootIndicators();

    return ProbeReport(
      native: native,
      props: props,
      proc: proc,
      storage: storage,
      selinux: selinux,
      rootIndicators: root,
    );
  }

  Future<Map<String, dynamic>> _native() async {
    if (kIsWeb || !Platform.isAndroid) {
      return {'unavailable': 'not running on Android'};
    }
    try {
      final r = await _channel.invokeMethod<Map<Object?, Object?>>('collect');
      return (r ?? {}).map((k, v) => MapEntry('$k', v));
    } catch (e) {
      return {'error': '$e'};
    }
  }

  /// `getprop` is readable by any app and is the single richest source of
  /// hardware truth on Android.
  Future<Map<String, String>> _getProps() async {
    if (kIsWeb || !Platform.isAndroid) return {};
    final out = <String, String>{};
    try {
      final r = await Process.run('getprop', const []);
      final text = r.stdout.toString();
      // Format is: [key]: [value]
      final re = RegExp(r'^\[([^\]]+)\]:\s*\[([^\]]*)\]$', multiLine: true);
      for (final m in re.allMatches(text)) {
        final key = m.group(1)!;
        if (_props.contains(key)) out[key] = m.group(2)!;
      }
    } catch (e) {
      out['_error'] = '$e';
    }
    return out;
  }

  Future<Map<String, String>> _procInfo() async {
    final out = <String, String>{};
    if (kIsWeb || !Platform.isAndroid) return out;

    // /proc/meminfo is the only reliable total-RAM source on Android.
    try {
      final lines = await File('/proc/meminfo').readAsLines();
      for (final key in ['MemTotal', 'MemAvailable', 'MemFree', 'SwapTotal']) {
        final line = lines.firstWhere((l) => l.startsWith('$key:'),
            orElse: () => '');
        final m = RegExp(r'(\d+)').firstMatch(line);
        if (m != null) {
          out[key] = '${(int.parse(m.group(1)!) / 1024).round()} MB';
        }
      }
    } catch (e) {
      out['meminfo'] = 'unreadable: $e';
    }

    // CPU. /proc/stat is SELinux-blocked to apps since Android 8, but cpuinfo
    // and the cpufreq nodes usually still read.
    try {
      final cpuinfo = await File('/proc/cpuinfo').readAsString();
      out['cpuCores'] = '${RegExp(r'^processor', multiLine: true).allMatches(cpuinfo).length}';
      final hw = RegExp(r'Hardware\s*:\s*(.+)').firstMatch(cpuinfo);
      if (hw != null) out['cpuHardware'] = hw.group(1)!.trim();
    } catch (e) {
      out['cpuinfo'] = 'unreadable';
    }

    try {
      final f = File('/sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq');
      if (f.existsSync()) {
        final khz = int.tryParse((await f.readAsString()).trim()) ?? 0;
        if (khz > 0) out['cpuMaxFreq'] = '${(khz / 1000000).toStringAsFixed(2)} GHz';
      }
    } catch (_) {}

    // Thermal, for the Sentinel dashboard's temperature panel.
    try {
      final zone = File('/sys/class/thermal/thermal_zone0/temp');
      if (zone.existsSync()) {
        final raw = int.tryParse((await zone.readAsString()).trim()) ?? 0;
        out['thermalZone0'] =
            raw > 1000 ? '${(raw / 1000).toStringAsFixed(1)} °C' : '$raw';
      } else {
        out['thermalZone0'] = 'not exposed';
      }
    } catch (e) {
      out['thermalZone0'] = 'unreadable';
    }

    return out;
  }

  Future<Map<String, String>> _storage() async {
    final out = <String, String>{};
    if (kIsWeb) return out;
    try {
      final dir = await getApplicationSupportDirectory();
      final r = await Process.run('df', ['-h', dir.path]);
      out['df'] = r.stdout.toString().trim();
    } catch (e) {
      out['df'] = 'unavailable';
    }
    // External roots matter for the Files browser and USB playback.
    try {
      final roots = Directory('/storage').listSync().map((e) => e.path).toList();
      out['storageRoots'] = roots.join(', ');
    } catch (e) {
      out['storageRoots'] = 'unreadable';
    }
    return out;
  }

  /// Enforcing vs permissive is the single best signal for whether privileged
  /// tricks have any chance on this ROM.
  Future<String> _selinux() async {
    if (kIsWeb || !Platform.isAndroid) return 'n/a';
    try {
      final f = File('/sys/fs/selinux/enforce');
      if (f.existsSync()) {
        return (await f.readAsString()).trim() == '1'
            ? 'enforcing'
            : 'PERMISSIVE';
      }
      final r = await Process.run('getenforce', const []);
      return r.stdout.toString().trim();
    } catch (e) {
      return 'unreadable';
    }
  }

  /// Presence of `su` would open every locked door in the OS plan, so it is
  /// worth knowing even though it is unlikely.
  Future<Map<String, bool>> _rootIndicators() async {
    final out = <String, bool>{};
    if (kIsWeb || !Platform.isAndroid) return out;
    const paths = [
      '/system/bin/su',
      '/system/xbin/su',
      '/sbin/su',
      '/su/bin/su',
      '/data/adb/magisk',
    ];
    for (final p in paths) {
      // existsSync THROWS FileSystemException on permission-denied instead of
      // returning false. /sbin is unreadable by apps, and this single unguarded
      // call killed the entire scan on the TV. Absent and forbidden both mean
      // "not usable by us", so both record as false.
      try {
        out[p] = File(p).existsSync() || Directory(p).existsSync();
      } catch (_) {
        out[p] = false;
      }
    }
    return out;
  }
}

/// The gathered facts, plus the verdicts that translate them into decisions.
class ProbeReport {
  final Map<String, dynamic> native;
  final Map<String, String> props;
  final Map<String, String> proc;
  final Map<String, String> storage;
  final String selinux;
  final Map<String, bool> rootIndicators;

  const ProbeReport({
    required this.native,
    required this.props,
    required this.proc,
    required this.storage,
    required this.selinux,
    required this.rootIndicators,
  });

  Map<String, dynamic> _sec(String key) {
    final v = native[key];
    if (v is Map) return v.map((k, val) => MapEntry('$k', val));
    return const {};
  }

  // ------------------------------------------------------------- verdicts
  /// Each verdict answers one OS-plan question with a yes/no and a reason,
  /// so the spec can stop hedging.
  List<Verdict> get verdicts {
    final owner = _sec('deviceOwner');
    final launcher = _sec('launcher');
    final codecs = _sec('codecs');
    final features = _sec('features');
    final memory = _sec('memory');
    final pkgs = _sec('packages');
    final notable = (pkgs['notable'] is Map)
        ? (pkgs['notable'] as Map).map((k, v) => MapEntry('$k', '$v'))
        : <String, String>{};

    final accounts = owner['accountCount'];
    final rooted = rootIndicators.values.any((v) => v);

    return [
      Verdict(
        'Device Owner provisioning',
        owner['alreadyDeviceOwner'] == true
            ? 'ALREADY DEVICE OWNER'
            : (accounts == 0
                ? 'POSSIBLE — no accounts on device'
                : (accounts == -1
                    ? 'UNKNOWN — could not read accounts'
                    : 'BLOCKED — $accounts account(s) present')),
        owner['alreadyDeviceOwner'] == true
            ? 'Full kiosk powers are available now.'
            : (accounts == 0
                ? 'Run: adb shell dpm set-device-owner '
                    'com.merlin.obsidian/.AdminReceiver'
                : 'Provisioning refuses once accounts exist. A factory reset '
                    'before setup is the only way in. Decide if that is '
                    'acceptable for this TV.'),
      ),
      Verdict(
        'Launcher replacement',
        (launcher['homeAppCount'] ?? 0) > 0 ? 'POSSIBLE' : 'UNKNOWN',
        'Current HOME: ${launcher['currentHome'] ?? 'unknown'}. '
            'Adding the HOME intent category makes Obsidian selectable. '
            'Keep the existing launcher installed as a fallback.',
      ),
      Verdict(
        'Hardware H.264 decode',
        codecs['h264'] == true ? 'YES' : 'NO — software only',
        codecs['h264'] == true
            ? 'Direct MP4 playback will be smooth.'
            : 'Every video will software-decode. Expect dropped frames; keep '
                'resolutions low.',
      ),
      Verdict(
        'Hardware HEVC / VP9',
        '${codecs['hevc'] == true ? 'HEVC yes' : 'HEVC no'} · '
            '${codecs['vp9'] == true ? 'VP9 yes' : 'VP9 no'}',
        'VP9 matters for YouTube quality; HEVC for 4K files.',
      ),
      Verdict(
        'App hand-off targets',
        notable.entries
                .where((e) => e.value == 'installed')
                .map((e) => e.key.split('.').last)
                .join(', ')
                .isEmpty
            ? 'NONE INSTALLED'
            : notable.entries
                .where((e) => e.value == 'installed')
                .map((e) => e.key)
                .join(', '),
        'Launching installed apps only works if they exist. Anything marked '
            'DISABLED can often be re-enabled from system settings.',
      ),
      Verdict(
        'Memory headroom',
        '${_mb(memory['totalBytes'])} total · '
            'app heap cap ${memory['appHeapMb']}MB '
            '(large: ${memory['largeHeapMb']}MB)',
        (memory['isLowRamDevice'] == true)
            ? 'Flagged as a LOW-RAM device by Android. Budget accordingly and '
                'set android:largeHeap="true".'
            : 'The heap cap, not free RAM, is what an image-heavy Flutter app '
                'hits first.',
      ),
      Verdict(
        'Leanback / TV identity',
        features['leanback'] == true ? 'REAL ANDROID TV' : 'NOT a TV build',
        features['leanback'] == true
            ? 'TV launcher rows and the banner apply.'
            : 'This is a phone/tablet Android build on a panel. Leanback '
                'niceties will not appear; the plain LAUNCHER category is what '
                'matters.',
      ),
      // Why the native apps die, which is a different question from whether
      // they are installed.
      Verdict(
        'Netflix viability (Widevine DRM)',
        () {
          final drm = _sec('drm');
          final wv = '${drm['widevine']}';
          if (wv.contains('NOT SUPPORTED')) return 'IMPOSSIBLE — no Widevine';
          final level = '${drm['securityLevel']}';
          if (level.contains('L1')) return 'L1 — best case';
          if (level.contains('L3')) return 'L3 — SD only, often refused';
          return wv;
        }(),
        'Netflix needs Widevine AND a per-model certification from Google. '
            'No Widevine, or L3 where the service wants L1, means it will '
            'never work on this panel regardless of app-side effort — that is '
            'a hardware verdict, not a bug. Use the Movies section instead.',
      ),
      Verdict(
        'YouTube app viability (Play Services)',
        () {
          final g = _sec('googleServices');
          final gms = (g['playServices'] is Map)
              ? (g['playServices'] as Map)
              : const {};
          if (gms['installed'] != true) return 'NO PLAY SERVICES';
          if (gms['enabled'] != true) return 'PLAY SERVICES DISABLED';
          return 'present · v${gms['versionName']}';
        }(),
        'The official YouTube app is a Play Services client. Absent, disabled '
            'or badly outdated GMS is a leading cause of it starting, running '
            'briefly, then dying. If GMS cannot be updated (no Play Store), '
            'the official app will keep degrading as the backend moves.',
      ),
      Verdict(
        'Privileged access',
        rooted ? 'ROOT PRESENT' : 'no root · SELinux $selinux',
        rooted
            ? 'Everything in the OS plan becomes possible.'
            : 'Reboot, screen-off and app-hiding need Device Owner (above), '
                'not root — but firmware-level changes stay out of reach.',
      ),
    ];
  }

  static String _mb(Object? bytes) {
    if (bytes is! num) return 'unknown';
    return '${(bytes / (1024 * 1024)).round()} MB';
  }

  // -------------------------------------------------------------- report
  String toReport() {
    final b = StringBuffer()
      ..writeln('OBSIDIAN — DEVICE CAPABILITY SCAN')
      ..writeln(DateTime.now().toIso8601String())
      ..writeln('=' * 60)
      ..writeln();

    b.writeln('## VERDICTS');
    b.writeln();
    for (final v in verdicts) {
      b
        ..writeln(v.question)
        ..writeln('   → ${v.answer}')
        ..writeln('     ${v.note}')
        ..writeln();
    }

    void section(String title, Map<String, dynamic> map) {
      b
        ..writeln('=' * 60)
        ..writeln('## ${title.toUpperCase()}')
        ..writeln();
      if (map.isEmpty) {
        b.writeln('   (nothing readable)');
      }
      map.forEach((k, v) => b.writeln('   $k: $v'));
      b.writeln();
    }

    section('identity', _sec('identity'));
    section('display', _sec('display'));
    section('memory', _sec('memory'));
    section('device owner', _sec('deviceOwner'));
    section('launcher', _sec('launcher'));
    section('features', _sec('features'));
    section('codecs', _sec('codecs'));
    section('webview', _sec('webview'));
    section('drm / widevine', _sec('drm'));
    section('google services', _sec('googleServices'));
    section('packages', _sec('packages'));
    section('build properties', props);
    section('proc / cpu / memory', proc);
    section('storage', storage);
    section('security', {
      'selinux': selinux,
      ...rootIndicators.map((k, v) => MapEntry(k, v ? 'PRESENT' : '-')),
    });

    if (native['probeError'] != null || native['error'] != null) {
      b
        ..writeln('=' * 60)
        ..writeln('## PROBE ERRORS')
        ..writeln('   ${native['probeError'] ?? native['error']}');
    }

    b
      ..writeln('=' * 60)
      ..writeln('END OF SCAN');
    return b.toString();
  }

  /// Writes the report where it can be pulled off the device without adb.
  Future<String?> saveToFile() async {
    try {
      final dirs = await getExternalStorageDirectories();
      final dir = (dirs != null && dirs.isNotEmpty)
          ? dirs.first
          : await getApplicationDocumentsDirectory();
      final f = File('${dir.path}/obsidian_device_scan.txt');
      await f.writeAsString(toReport());
      return f.path;
    } catch (e) {
      return null;
    }
  }
}

class Verdict {
  final String question;
  final String answer;
  final String note;
  const Verdict(this.question, this.answer, this.note);
}
