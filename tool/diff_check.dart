// Run: dart --enable-asserts tool/diff_check.dart
//
// The diff is only useful if it stays quiet. Its whole job is to make one real
// change visible among a dozen that were always going to move, so the tests
// that matter are the ones proving noise stays OUT of `changed`.
import '../lib/services/snapshot_diff.dart';

void main() {
  // Shaped like the real probe output.
  Map<String, Object?> snap({
    required int availBytes,
    required String fingerprint,
    required List<String> packages,
    int accounts = 0,
    String home = 'com.cvte.tv.launcher.space',
  }) =>
      {
        'memory': {'availBytes': availBytes, 'totalBytes': 1040048128},
        'identity': {'fingerprint': fingerprint, 'sdkInt': 28},
        'launcher': {'currentHome': home},
        'deviceOwner': {'accountCount': accounts},
        'packages': {'userInstalled': packages},
        'proc': {'MemFree': '56 MB', 'thermalZone0': '55.2 C'},
      };

  final a = SnapshotFlattener.flatten(snap(
    availBytes: 397590528,
    fingerprint: 'google/shamu/shamu:7.1.1/N8I11B',
    packages: ['com.merlin.obsidian', 'com.cvte.wonder.cloud.service'],
  ));

  // --- Nothing meaningful changed, only the volatile readings ---------------
  final bJustNoise = SnapshotFlattener.flatten(snap(
    availBytes: 301000000, // moved
    fingerprint: 'google/shamu/shamu:7.1.1/N8I11B',
    packages: ['com.merlin.obsidian', 'com.cvte.wonder.cloud.service'],
  ));
  final quiet = SnapshotFlattener.diff(a, bJustNoise);
  assert(quiet.changed.isEmpty,
      'free memory leaked into changed: ${quiet.changed}');
  assert(quiet.volatile.isNotEmpty, 'memory change was dropped entirely');
  assert(quiet.isEmpty, 'diff not reported as quiet: ${quiet.changed}');

  // --- List order must not register as a change ----------------------------
  final bReordered = SnapshotFlattener.flatten(snap(
    availBytes: 397590528,
    fingerprint: 'google/shamu/shamu:7.1.1/N8I11B',
    // Same set, opposite order. PackageManager does not promise an order.
    packages: ['com.cvte.wonder.cloud.service', 'com.merlin.obsidian'],
  ));
  assert(SnapshotFlattener.diff(a, bReordered).isEmpty,
      'reordered package list reported as a change');

  // --- A real change must show, and show alone -----------------------------
  final bSurgery = SnapshotFlattener.flatten(snap(
    availBytes: 250000000,
    fingerprint: 'NVIDIA/darcy/darcy:9/PPR1', // the fingerprint swap
    packages: ['com.merlin.obsidian', 'com.cvte.wonder.cloud.service'],
  ));
  final real = SnapshotFlattener.diff(a, bSurgery);
  assert(real.changed.length == 1,
      'expected exactly one significant change, got ${real.changed}');
  assert(real.changed.single.key == 'identity.fingerprint',
      'wrong key surfaced: ${real.changed.single.key}');
  assert(real.changed.single.before!.contains('shamu'), 'before value lost');
  assert(real.changed.single.after!.contains('darcy'), 'after value lost');

  // --- The account window closing must be visible --------------------------
  final bSignedIn = SnapshotFlattener.flatten(snap(
    availBytes: 397590528,
    fingerprint: 'google/shamu/shamu:7.1.1/N8I11B',
    packages: ['com.merlin.obsidian', 'com.cvte.wonder.cloud.service'],
    accounts: 1,
  ));
  final signedIn = SnapshotFlattener.diff(a, bSignedIn);
  assert(signedIn.changed.any((c) => c.key == 'deviceOwner.accountCount'),
      'a Google sign-in would not have been noticed');

  // --- Added / removed -----------------------------------------------------
  final withExtra = SnapshotFlattener.flatten({
    ...snap(
      availBytes: 397590528,
      fingerprint: 'google/shamu/shamu:7.1.1/N8I11B',
      packages: ['com.merlin.obsidian', 'com.cvte.wonder.cloud.service'],
    ),
    'newSection': {'somethingNew': true},
  });
  final grew = SnapshotFlattener.diff(a, withExtra);
  assert(grew.added.length == 1 && grew.added.single.key == 'newSection.somethingNew',
      'new key not reported as added: ${grew.added}');
  assert(SnapshotFlattener.diff(withExtra, a).removed.length == 1,
      'dropped key not reported as removed');

  // --- Flatten shape -------------------------------------------------------
  assert(a['identity.sdkInt'] == '28', 'nested scalar not flattened');
  assert(a['packages.userInstalled']!.contains(', '), 'list not joined');
  assert(SnapshotFlattener.isVolatile('proc.MemFree'), 'MemFree not volatile');
  assert(SnapshotFlattener.isVolatile('memory.availBytes'),
      'availBytes not volatile');
  assert(!SnapshotFlattener.isVolatile('identity.fingerprint'),
      'fingerprint wrongly treated as volatile');

  print('ok: ${a.length} keys flattened, noise suppressed, '
      '${real.changed.length} real change surfaced');
}
