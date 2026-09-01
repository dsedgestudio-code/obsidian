/// Comparing two device snapshots.
///
/// Pure — no Flutter, no dart:io — so `tool/diff_check.dart` can exercise it
/// with no device. See [Sentinel] for where snapshots come from.
///
/// ## The whole problem is noise
///
/// A device snapshot is a few hundred values and a dozen of them change every
/// single time it is taken: free memory, the thermal reading, uptime, the
/// current CPU frequency. A naive diff reports those every run, and a report
/// that always says "17 things changed" is one nobody reads — which means the
/// one line that mattered goes unread with it.
///
/// So values that are expected to move are separated out rather than mixed in.
/// [SnapshotDiff.changed] is then short enough to be worth reading, and short
/// enough that a single unexpected entry is obvious.
library;

class Change {
  final String key;
  final String? before;
  final String? after;
  const Change(this.key, this.before, this.after);

  @override
  String toString() => '$key: ${before ?? "-"} -> ${after ?? "-"}';
}

class SnapshotDiff {
  /// Stable values that differ. This is the list worth reading.
  final List<Change> changed;

  /// Values that were always going to move. Kept, not discarded — free RAM
  /// going the wrong way after an optimize run is exactly what you want to
  /// see — but never mixed into [changed].
  final List<Change> volatile;

  final List<Change> added;
  final List<Change> removed;

  const SnapshotDiff({
    required this.changed,
    required this.volatile,
    required this.added,
    required this.removed,
  });

  bool get isEmpty =>
      changed.isEmpty && added.isEmpty && removed.isEmpty;

  int get significantCount => changed.length + added.length + removed.length;
}

class SnapshotFlattener {
  /// Substrings marking a value as expected-to-vary. Matched case-insensitively
  /// against the flattened key.
  static const List<String> volatileMarkers = [
    'availbytes',
    'freebytes',
    'memavailable',
    'memfree',
    'lowmemory',
    'thermal',
    'uptime',
    'timestamp',
    'cpumaxfreq',
    'cpucurfreq',
    'used',
    'avail',
    'buffers',
    'cached',
  ];

  static bool isVolatile(String key) {
    final k = key.toLowerCase();
    return volatileMarkers.any(k.contains);
  }

  /// Nested maps and lists to a flat `dotted.key -> string` map.
  ///
  /// Lists of primitives collapse to one sorted, joined value rather than
  /// becoming indexed keys. A package list that comes back in a different
  /// order would otherwise report every entry as changed, when nothing did;
  /// sorted-and-joined means one line appears only if the SET actually
  /// differs, which is the question being asked.
  static Map<String, String> flatten(Object? node, [String prefix = '']) {
    final out = <String, String>{};

    void walk(Object? n, String path) {
      if (n is Map) {
        for (final e in n.entries) {
          final key = path.isEmpty ? '${e.key}' : '$path.${e.key}';
          walk(e.value, key);
        }
        return;
      }
      if (n is List) {
        final allPrimitive =
            n.every((e) => e == null || e is String || e is num || e is bool);
        if (allPrimitive) {
          final items = n.map((e) => '$e').toList()..sort();
          out[path] = items.join(', ');
        } else {
          for (var i = 0; i < n.length; i++) {
            walk(n[i], '$path[$i]');
          }
        }
        return;
      }
      out[path] = '$n';
    }

    walk(node, prefix);
    return out;
  }

  static SnapshotDiff diff(
      Map<String, String> before, Map<String, String> after) {
    final changed = <Change>[];
    final volatile = <Change>[];
    final added = <Change>[];
    final removed = <Change>[];

    for (final key in after.keys) {
      if (!before.containsKey(key)) {
        added.add(Change(key, null, after[key]));
      } else if (before[key] != after[key]) {
        final c = Change(key, before[key], after[key]);
        (isVolatile(key) ? volatile : changed).add(c);
      }
    }
    for (final key in before.keys) {
      if (!after.containsKey(key)) {
        removed.add(Change(key, before[key], null));
      }
    }

    for (final list in [changed, volatile, added, removed]) {
      list.sort((a, b) => a.key.compareTo(b.key));
    }

    return SnapshotDiff(
      changed: changed,
      volatile: volatile,
      added: added,
      removed: removed,
    );
  }
}
