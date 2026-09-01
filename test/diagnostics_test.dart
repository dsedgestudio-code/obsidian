import 'package:flutter_test/flutter_test.dart';
import 'package:obsidian/services/diagnostics_service.dart';

DiagResult r(String n, DiagStatus s, {String d = 'x', String? fix}) =>
    DiagResult(name: n, detail: d, status: s, fix: fix);

void main() {
  test('exposes exactly twelve checks', () {
    expect(DiagnosticsService.checkNames.length, 12);
  });

  test('check names are unique', () {
    final n = DiagnosticsService.checkNames;
    expect(n.length, n.toSet().length);
  });

  group('report', () {
    test('tallies pass, warn and fail', () {
      final report = buildReport([
        r('A', DiagStatus.pass),
        r('B', DiagStatus.pass),
        r('C', DiagStatus.warn),
        r('D', DiagStatus.fail),
      ]);
      expect(report.contains('2 passed · 1 warnings · 1 failed'), isTrue);
    });

    test('includes the fix text for anything not passing', () {
      final report = buildReport([
        r('WebView version', DiagStatus.fail,
            d: 'Chromium 60', fix: 'Update the WebView provider.'),
      ]);
      expect(report.contains('[FAIL] WebView version'), isTrue);
      expect(report.contains('Chromium 60'), isTrue);
      expect(report.contains('FIX: Update the WebView provider.'), isTrue);
    });

    // A report generated mid-run must not print half-finished rows as results.
    test('omits pending and running rows', () {
      final report = buildReport([
        r('Done', DiagStatus.pass),
        const DiagResult.pending('Not started'),
        r('In flight', DiagStatus.running),
      ]);
      expect(report.contains('Done'), isTrue);
      expect(report.contains('Not started'), isFalse);
      expect(report.contains('In flight'), isFalse);
    });

    test('a fix spanning lines is flattened so the report stays scannable', () {
      final report = buildReport([
        r('X', DiagStatus.warn, fix: 'line one\nline two'),
      ]);
      expect(report.contains('FIX: line one line two'), isTrue);
    });
  });

  group('pending state', () {
    test('starts with no detail and no fix', () {
      const p = DiagResult.pending('WebView version');
      expect(p.status, DiagStatus.pending);
      expect(p.detail, '');
      expect(p.fix, isNull);
    });

    test('running() keeps the name and shows progress', () {
      final run = const DiagResult.pending('TMDB API').running();
      expect(run.name, 'TMDB API');
      expect(run.status, DiagStatus.running);
      expect(run.detail.isNotEmpty, isTrue);
    });
  });
}
