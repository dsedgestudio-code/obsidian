/// Deciding what is safe to switch off on somebody else's television.
///
/// Pure — no Flutter, no dart:io — so `tool/triage_check.dart` can prove the
/// protection rules hold without a device. That matters more here than
/// anywhere else in this project: a wrong answer does not show a bad pixel, it
/// leaves a TV that will not display a picture, in a house nobody is at.
///
/// ## The default is "do not touch"
///
/// Anything this file does not positively recognise lands in [Tier.review] and
/// is never pre-selected. Blanket-disabling unknown system packages is how
/// people brick set-top boxes, and 95 of this panel's 97 packages are system
/// packages nobody has audited.
///
/// ## Everything here is reversible
///
/// The optimizer emits `pm disable-user`, never `pm uninstall`. Disabling is
/// undone by `pm enable`, and a restore script is written alongside every
/// optimize script. Nothing is ever removed.
library;

enum Tier {
  /// Never offered. Switching it off risks the panel, the picture, or the way
  /// back in.
  protected,

  /// Recognised, dead on this specific box, and safe to switch off. Still
  /// requires the user to tick it.
  safe,

  /// Unrecognised. Listed for a human to judge, never pre-selected.
  review,
}

class TriageEntry {
  final String packageName;
  final String label;
  final bool system;
  final bool enabled;
  final Tier tier;

  /// Why this landed in this tier. Shown in the UI and written into the
  /// generated script as a comment, so the reasoning travels with the action.
  final String reason;

  /// An extra risk worth reading before ticking. Non-null only where the
  /// consequence is severe or non-obvious.
  final String? warning;

  const TriageEntry({
    required this.packageName,
    required this.label,
    required this.system,
    required this.enabled,
    required this.tier,
    required this.reason,
    this.warning,
  });
}

class PackageTriage {
  /// Exact package names that must never be disabled.
  static const Set<String> _protectedExact = {
    'android', // the framework itself
    'com.android.systemui', // status bar, navigation, the whole shell
    'com.android.settings',
    'com.android.phone',
    'com.android.shell', // adb's own host - disabling it locks you out
    'com.android.keychain',
    'com.android.certinstaller',
    'com.android.packageinstaller',
    'com.android.permissioncontroller',
    'com.android.documentsui',
    'com.android.externalstorage',
    'com.android.mtp',
    'com.android.webview',
    'com.google.android.webview',
    'com.android.captiveportallogin',
    'com.android.location.fused',
  };

  /// Prefixes that must never be disabled.
  static const List<String> _protectedPrefixes = [
    // Content providers back settings, contacts, media and downloads. Losing
    // one takes out every app that reads it.
    'com.android.providers.',
    'com.android.server.',
    'com.android.inputmethod.', // no IME means no text entry, anywhere
    'com.android.internal.',
    'com.android.systemui.',

    // The panel itself. On an Amlogic/Droidlogic TV board these are not
    // ordinary apps - they drive HDMI input, the tuner, display modes,
    // subtitles and the backlight. Disabling one is how a television stops
    // showing a picture. This is the single most important rule in the file.
    'com.droidlogic',
    'com.amlogic',
    'droidlogic.',
  ];

  /// Packages known to be dead ON THIS BOX, each with the evidence.
  ///
  /// The reasons are specific rather than generic because they were measured:
  /// the 2026-09-01 scan is what says the YouTube client is a 2019 build and
  /// the Netflix client is the phone one.
  static const Map<String, (String reason, String? warning)> _known = {
    'com.google.android.youtube.tv': (
      'YouTube TV client v2.07.02, a 2019 build. It cannot update because Play '
      'identifies this panel as a phone, and old clients get cut off '
      'server-side. This is the app that opens and then dies.',
      null,
    ),
    'com.netflix.mediaclient': (
      'The Netflix PHONE client, delivered because the spoofed fingerprint '
      'makes Play think this is a Nexus 6. It is touch-first on a panel with '
      'no touchscreen.',
      null,
    ),
    'com.android.vending': (
      'Play Store. Only needed to install or update apps, and on this device '
      'it serves phone builds anyway.',
      'Disable this and you cannot install or update anything from Play until '
      'you re-enable it. Leave it on if you still intend to try the '
      'fingerprint change, which needs Play working.',
    ),
    'com.google.android.gms': (
      'Play Services v16.0.89, from around 2019. Nothing Obsidian does needs '
      'it, and it wakes up and syncs in the background on a 992MB device.',
      'HIGHEST IMPACT AND HIGHEST RISK. Some vendor ROMs assume GMS is present '
      'and misbehave without it. Do this one on its own, reboot, and confirm '
      'the TV still works before touching anything else.',
    ),
    'com.cvte.wonder.cloud.service': (
      'A CVTE cloud service, one of only two user-installed packages on the '
      'device. Vendor telemetry or OTA; nothing on this TV depends on it.',
      null,
    ),
  };

  /// Classify the whole inventory.
  ///
  /// [currentHome] and [obsidianIsHome] exist for one rule: the launcher
  /// currently answering the HOME button is protected unless Obsidian has
  /// actually taken over. Disabling the only working launcher is the exact
  /// failure the whole safe-mode design was built to avoid, and it would be
  /// absurd to reintroduce it here.
  static List<TriageEntry> classify(
    List<Map<String, Object?>> inventory, {
    required String ourPackage,
    String? currentHome,
    required bool obsidianIsHome,
  }) {
    final out = <TriageEntry>[];

    for (final raw in inventory) {
      final pkg = raw['packageName'] as String? ?? '';
      if (pkg.isEmpty) continue;

      final label = (raw['label'] as String?)?.trim();
      final entry = _classifyOne(
        pkg: pkg,
        label: (label == null || label.isEmpty) ? pkg : label,
        system: raw['system'] == true,
        enabled: raw['enabled'] != false,
        ourPackage: ourPackage,
        currentHome: currentHome,
        obsidianIsHome: obsidianIsHome,
      );
      out.add(entry);
    }

    // Actionable first, then alphabetical inside each tier.
    const order = {Tier.safe: 0, Tier.review: 1, Tier.protected: 2};
    out.sort((a, b) {
      final t = order[a.tier]!.compareTo(order[b.tier]!);
      return t != 0 ? t : a.label.toLowerCase().compareTo(b.label.toLowerCase());
    });
    return out;
  }

  static TriageEntry _classifyOne({
    required String pkg,
    required String label,
    required bool system,
    required bool enabled,
    required String ourPackage,
    required String? currentHome,
    required bool obsidianIsHome,
  }) {
    TriageEntry protect(String reason) => TriageEntry(
          packageName: pkg,
          label: label,
          system: system,
          enabled: enabled,
          tier: Tier.protected,
          reason: reason,
        );

    if (pkg == ourPackage) {
      return protect('Obsidian itself.');
    }

    // Checked before the known-safe list on purpose: if the TV is still using
    // its own launcher, that launcher is the way back from everything else.
    if (currentHome != null && pkg == currentHome && !obsidianIsHome) {
      return protect(
          'This is the launcher the TV is using right now. It stays until '
          'Obsidian has actually taken over the HOME button.');
    }

    if (_protectedExact.contains(pkg)) {
      return protect('Core Android component.');
    }
    for (final prefix in _protectedPrefixes) {
      if (pkg.startsWith(prefix)) {
        return protect(prefix.startsWith('com.droidlogic') ||
                prefix.startsWith('com.amlogic') ||
                prefix.startsWith('droidlogic')
            ? 'Amlogic/Droidlogic panel driver. These run the display, HDMI '
                'input and tuner - not optional on a television.'
            : 'Core Android component.');
      }
    }

    final known = _known[pkg];
    if (known != null) {
      return TriageEntry(
        packageName: pkg,
        label: label,
        system: system,
        enabled: enabled,
        tier: Tier.safe,
        reason: known.$1,
        warning: known.$2,
      );
    }

    return TriageEntry(
      packageName: pkg,
      label: label,
      system: system,
      enabled: enabled,
      tier: Tier.review,
      reason: system
          ? 'System package, not recognised. Nobody has checked what depends '
              'on it, so it is not recommended either way.'
          : 'Installed app, not recognised.',
    );
  }

  /// The adb script. Every disable is `disable-user`, which is reversible;
  /// `uninstall` is never emitted.
  static String optimizeScript(List<TriageEntry> selected, {bool windows = false}) {
    final b = StringBuffer();
    _header(b, windows,
        'Disables the packages ticked in Obsidian. Reversible - run the '
        'restore script to undo.');

    for (final e in selected) {
      b.writeln();
      b.writeln('${_c(windows)} ${e.label}  (${e.packageName})');
      for (final line in _wrap(e.reason)) {
        b.writeln('${_c(windows)}   $line');
      }
      if (e.warning != null) {
        for (final line in _wrap('WARNING: ${e.warning!}')) {
          b.writeln('${_c(windows)}   $line');
        }
      }
      b.writeln('${_adb(windows)} shell pm disable-user --user 0 '
          '${e.packageName}');
    }

    b.writeln();
    b.writeln('${_c(windows)} Reboot so the freed memory is actually reclaimed.');
    b.writeln('${_c(windows)} ${_adb(windows)} reboot');
    _footer(b, windows);
    return b.toString();
  }

  static String restoreScript(List<TriageEntry> selected, {bool windows = false}) {
    final b = StringBuffer();
    _header(b, windows,
        'Undoes the optimize script. Run this if anything stops working.');
    b.writeln();
    for (final e in selected) {
      b.writeln('${_adb(windows)} shell pm enable ${e.packageName}');
    }
    b.writeln();
    b.writeln('${_c(windows)} ${_adb(windows)} reboot');
    _footer(b, windows);
    return b.toString();
  }

  static String _c(bool windows) => windows ? 'REM' : '#';

  /// The scripts call adb through a variable, never bare.
  ///
  /// adb ships with the Android SDK but is NOT on PATH on a normal Flutter
  /// install — it sits in platform-tools. A script that just says `adb` fails
  /// on its first line on the machine most likely to be running it.
  static String _adb(bool windows) => windows ? '%ADB%' : r'$ADB';

  static void _header(StringBuffer b, bool windows, String what) {
    if (windows) {
      b.writeln('@echo off');
      b.writeln('setlocal');
    } else {
      b.writeln('#!/bin/sh');
    }
    b.writeln('${_c(windows)} Generated by Obsidian.');
    b.writeln('${_c(windows)} $what');
    b.writeln(_c(windows));
    b.writeln('${_c(windows)} Nothing here uninstalls anything. disable-user is'
        ' undone by pm enable.');
    b.writeln(_c(windows));
    b.writeln('${_c(windows)} A television normally exposes USB HOST ports '
        'only - the sockets on the');
    b.writeln('${_c(windows)} back are for sticks, not for talking to a PC - so '
        'adb over a cable');
    b.writeln('${_c(windows)} usually cannot work here. Connect over the '
        'network instead:');
    b.writeln('${_c(windows)}     ${_adb(windows)} connect <tv-ip>:5555');
    b.writeln('${_c(windows)} The device scan reports whether the TV is already '
        'listening on 5555.');
    b.writeln();

    if (windows) {
      b.writeln(r'set "ADB=adb"');
      b.writeln(r'where adb >nul 2>nul || set '
          r'"ADB=%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe"');
    } else {
      b.writeln('ADB=adb');
      b.writeln('command -v adb >/dev/null 2>&1 || '
          r'ADB="$LOCALAPPDATA/Android/Sdk/platform-tools/adb.exe"');
    }

    b.writeln();
    b.writeln('${_c(windows)} Confirm the TV is actually connected before '
        'changing anything.');
    b.writeln('${_adb(windows)} devices');
    b.writeln();
  }

  /// A .bat run by double-click closes the window the instant it finishes,
  /// taking every error message with it.
  static void _footer(StringBuffer b, bool windows) {
    if (!windows) return;
    b.writeln();
    b.writeln('echo.');
    b.writeln('echo Done. Read the output above before closing.');
    b.writeln('pause');
  }

  /// Keeps generated comments readable in a plain text editor.
  static List<String> _wrap(String text, [int width = 72]) {
    final words = text.split(RegExp(r'\s+'));
    final lines = <String>[];
    var line = '';
    for (final w in words) {
      if (line.isEmpty) {
        line = w;
      } else if (line.length + 1 + w.length <= width) {
        line = '$line $w';
      } else {
        lines.add(line);
        line = w;
      }
    }
    if (line.isNotEmpty) lines.add(line);
    return lines;
  }
}
