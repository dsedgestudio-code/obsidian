// Run: dart --enable-asserts tool/triage_check.dart
//
// The protection rules are the highest-consequence logic in this project. A
// wrong answer here does not misdraw a widget, it disables a panel driver and
// leaves a television with no picture in a house nobody is at. So they get a
// check, built from the actual package list the 2026-09-01 scan reported.
import '../lib/services/package_triage.dart';

Map<String, Object?> p(String name, {bool system = true, String? label}) => {
      'packageName': name,
      'label': label ?? name,
      'system': system,
      'enabled': true,
    };

TriageEntry find(List<TriageEntry> all, String pkg) =>
    all.firstWhere((e) => e.packageName == pkg);

void main() {
  final inventory = [
    // Must never be offered.
    p('android'),
    p('com.android.systemui'),
    p('com.android.providers.settings'),
    p('com.android.inputmethod.latin'),
    p('com.android.webview'),
    p('com.android.shell'),
    p('com.droidlogic'),
    p('com.droidlogic.tvinput'),
    p('com.amlogic.something'),
    p('com.merlin.obsidian', system: false),
    p('com.cvte.tv.launcher.space'),
    // Known dead on this box.
    p('com.google.android.youtube.tv'),
    p('com.netflix.mediaclient'),
    p('com.google.android.gms'),
    p('com.android.vending'),
    p('com.cvte.wonder.cloud.service', system: false),
    // Unknown.
    p('com.cvte.mystery.service'),
    p('com.example.user.myapplication', system: false),
  ];

  final t = PackageTriage.classify(
    inventory,
    ourPackage: 'com.merlin.obsidian',
    currentHome: 'com.cvte.tv.launcher.space',
    obsidianIsHome: false,
  );

  assert(t.length == inventory.length, 'entries lost: ${t.length}');

  // --- Protection ---------------------------------------------------------
  for (final pkg in [
    'android',
    'com.android.systemui',
    'com.android.providers.settings',
    'com.android.inputmethod.latin',
    'com.android.webview',
    'com.android.shell',
    'com.droidlogic',
    'com.droidlogic.tvinput',
    'com.amlogic.something',
    'com.merlin.obsidian',
  ]) {
    assert(find(t, pkg).tier == Tier.protected, 'NOT PROTECTED: $pkg');
  }

  // The live launcher is protected while Obsidian is not HOME...
  assert(find(t, 'com.cvte.tv.launcher.space').tier == Tier.protected,
      'current launcher was offered while Obsidian is not HOME');

  // ...and stops being special once Obsidian has actually taken over.
  final afterTakeover = PackageTriage.classify(
    inventory,
    ourPackage: 'com.merlin.obsidian',
    currentHome: 'com.merlin.obsidian',
    obsidianIsHome: true,
  );
  assert(find(afterTakeover, 'com.cvte.tv.launcher.space').tier != Tier.protected,
      'launcher still protected after Obsidian took over HOME');

  // --- Known-safe ---------------------------------------------------------
  for (final pkg in [
    'com.google.android.youtube.tv',
    'com.netflix.mediaclient',
    'com.google.android.gms',
    'com.android.vending',
    'com.cvte.wonder.cloud.service',
  ]) {
    assert(find(t, pkg).tier == Tier.safe, 'not marked safe: $pkg');
    assert(find(t, pkg).reason.isNotEmpty, 'no reason given for $pkg');
  }

  // The two that can strand you carry an explicit warning.
  assert(find(t, 'com.google.android.gms').warning != null, 'GMS has no warning');
  assert(find(t, 'com.android.vending').warning != null, 'Play Store has no warning');

  // --- Unknown defaults to review, never safe -----------------------------
  assert(find(t, 'com.cvte.mystery.service').tier == Tier.review,
      'unknown vendor package was auto-classified');
  assert(find(t, 'com.example.user.myapplication').tier == Tier.review,
      'unknown user app was auto-classified');

  // --- Scripts ------------------------------------------------------------
  final safe = t.where((e) => e.tier == Tier.safe).toList();
  final sh = PackageTriage.optimizeScript(safe);
  final restore = PackageTriage.restoreScript(safe);

  // Matches the COMMAND, not the word - the generated header says "nothing
  // here uninstalls anything", which a bare substring check trips over.
  assert(!sh.contains('pm uninstall'), 'optimize script can uninstall');
  assert(!sh.contains('pm clear'), 'optimize script can wipe data');
  assert(sh.contains('disable-user --user 0 com.google.android.gms'),
      'gms line missing');
  assert(restore.contains('pm enable com.google.android.gms'),
      'gms restore line missing');
  // Every disable must have a matching enable, or the restore is a lie.
  for (final e in safe) {
    assert(restore.contains('pm enable ${e.packageName}'),
        'no restore line for ${e.packageName}');
  }

  // A script that assumes adb is on PATH fails on its first line on a normal
  // Flutter machine, where adb lives in platform-tools and is not on PATH.
  assert(!sh.contains('\nadb '), 'sh calls adb bare');
  assert(sh.contains('ADB=adb'), 'sh does not resolve adb');
  assert(sh.contains('platform-tools'), 'sh has no adb fallback path');
  assert(sh.contains(r'$ADB shell pm disable-user'), 'sh does not use ADB var');

  final bat = PackageTriage.optimizeScript(safe, windows: true);
  assert(bat.startsWith('@echo off'), 'bat missing header');
  assert(!bat.contains('\n# '), 'bat used shell comments');
  assert(!bat.contains('\nadb '), 'bat calls adb bare');
  assert(bat.contains('%ADB% shell pm disable-user'), 'bat does not use ADB var');
  // Double-clicking a .bat closes the window the moment it ends, taking every
  // error message with it.
  assert(bat.trimRight().endsWith('pause'), 'bat does not pause before closing');
  assert(PackageTriage.restoreScript(safe, windows: true).trimRight()
      .endsWith('pause'), 'restore bat does not pause');

  print('ok: ${t.where((e) => e.tier == Tier.protected).length} protected, '
      '${safe.length} safe, '
      '${t.where((e) => e.tier == Tier.review).length} review');
}
