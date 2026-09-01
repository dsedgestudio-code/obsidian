import 'package:flutter_test/flutter_test.dart';

/// Mirrors the merge rule shared by the Movies and Free Films search screens.
/// The RULE is what matters and what regressed, so it is tested directly.
List<String> merge(
  List<String> local,
  List<String> remote, {
  required bool remoteLoading,
}) {
  final seen = <String>{};
  final out = <String>[];
  for (final list in (remoteLoading ? [local, remote] : [remote, local])) {
    for (final m in list) {
      if (seen.add(m)) out.add(m);
    }
  }
  return out;
}

void main() {
  group('search result ordering', () {
    // The Upma bug: cached rows loosely matching "how to make" were pinned
    // above the real results for "how to make shampoo".
    test('remote leads once the network has answered', () {
      final r = merge(
        ['Upma Recipe', 'How To Make Toast'],
        ['Homemade Shampoo', 'Natural Shampoo'],
        remoteLoading: false,
      );
      expect(r.first, 'Homemade Shampoo');
      expect(r.take(2), ['Homemade Shampoo', 'Natural Shampoo']);
    });

    test('local leads only while the request is still in flight', () {
      final r = merge(['Cached'], ['Fresh'], remoteLoading: true);
      expect(r.first, 'Cached');
    });

    test('local extras survive behind the remote results', () {
      final r = merge(['OnlyLocal'], ['A', 'B'], remoteLoading: false);
      expect(r, ['A', 'B', 'OnlyLocal']);
    });

    test('duplicates appear once, at their best position', () {
      final r = merge(['Shared', 'L'], ['Shared', 'R'], remoteLoading: false);
      expect(r, ['Shared', 'R', 'L']);
      expect(r.where((e) => e == 'Shared').length, 1);
    });

    test('empty remote falls back to local rather than showing nothing', () {
      expect(merge(['L1', 'L2'], const [], remoteLoading: false), ['L1', 'L2']);
    });

    test('empty local yields plain remote order', () {
      expect(merge(const [], ['R1', 'R2'], remoteLoading: false), ['R1', 'R2']);
    });

    test('both empty yields empty', () {
      expect(merge(const [], const [], remoteLoading: false), isEmpty);
    });
  });
}
