import 'package:flutter_test/flutter_test.dart';
import 'package:obsidian/services/archive_service.dart';

void main() {
  group('ArchiveFilm.tryParse', () {
    // Archive returns some fields as bare strings and others as single-element
    // arrays, inconsistently, for the same field across items.
    test('reads a field given as a plain string', () {
      final f = ArchiveFilm.tryParse({
        'identifier': '20000LeaguesUndertheSea',
        'title': '20,000 Leagues Under the Sea',
        'year': '1916',
      });
      expect(f!.title, '20,000 Leagues Under the Sea');
      expect(f.year, '1916');
    });

    test('reads the same field given as a single-element list', () {
      final f = ArchiveFilm.tryParse({
        'identifier': 'nosferatu',
        'title': ['Nosferatu'],
        'year': ['1922'],
      });
      expect(f!.title, 'Nosferatu');
      expect(f.year, '1922');
    });

    test('falls back to the identifier when there is no title', () {
      final f = ArchiveFilm.tryParse({'identifier': 'some_item'});
      expect(f!.title, 'some_item');
      expect(f.year, isNull);
    });

    test('rejects an item with no identifier — it could not be played', () {
      expect(ArchiveFilm.tryParse({'title': 'Orphan'}), isNull);
      expect(ArchiveFilm.tryParse({'identifier': ''}), isNull);
    });

    test('builds a thumbnail URL with no extra API call', () {
      final f = ArchiveFilm.tryParse({'identifier': 'metropolis'});
      expect(f!.thumbnail, 'https://archive.org/services/img/metropolis');
    });
  });

  group('ArchiveShelf queries', () {
    // Verified against the live API. Without mediatype the search returns
    // sub-collection FOLDERS (SciFi_Horror, silent_films) instead of films —
    // that was a real shipped bug.
    test('every shelf filters to mediatype movies', () {
      for (final s in ArchiveShelf.values) {
        expect(s.query.contains('mediatype:(movies)'), isTrue, reason: s.label);
      }
    });

    // Collection ids are case sensitive: film_noir returns 0 results,
    // Film_Noir returns 1663.
    test('uses the verified case-sensitive collection ids', () {
      expect(ArchiveShelf.noir.query.contains('Film_Noir'), isTrue);
      expect(ArchiveShelf.sciFiHorror.query.contains('SciFi_Horror'), isTrue);
      expect(ArchiveShelf.comedy.query.contains('Comedy_Films'), isTrue);
    });

    test('no two shelves share a query, so caches cannot collide', () {
      final queries = ArchiveShelf.values.map((s) => s.query).toList();
      expect(queries.length, queries.toSet().length);
    });

    test('every shelf has a label', () {
      for (final s in ArchiveShelf.values) {
        expect(s.label.isNotEmpty, isTrue);
      }
    });
  });

  group('field coercion regressions', () {
    // Archive returns `year` as an INT, not a string. _firstString only handled
    // String and List, so year was null on every single result.
    test('reads year given as an int', () {
      final f = ArchiveFilm.tryParse({
        'identifier': 'suddenly',
        'title': 'Suddenly',
        'year': 1954,
      });
      expect(f!.year, '1954');
    });

    test('reads year given as an int inside a list', () {
      final f = ArchiveFilm.tryParse({
        'identifier': 'x',
        'year': [1954],
      });
      expect(f!.year, '1954');
    });

    test('empty list yields no year rather than a crash', () {
      final f = ArchiveFilm.tryParse({'identifier': 'x', 'year': []});
      expect(f!.year, isNull);
    });
  });

  group('in-flight dedupe must not deadlock', () {
    // whenComplete(() => map.remove(k)) returns the removed value — the future
    // itself — and whenComplete awaits whatever the callback returns, so the
    // future awaited itself and never completed. Every shelf hung forever.
    test('a callback returning the future deadlocks; a block body does not',
        () async {
      final inFlight = <String, Future<int>>{};

      Future<int> work() async {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        return 42;
      }

      Future<int> arrowBody(String k) {
        final f = work().whenComplete(() => inFlight.remove(k));
        inFlight[k] = f;
        return f;
      }

      Future<int> blockBody(String k) {
        final f = work().whenComplete(() {
          inFlight.remove(k);
        });
        inFlight[k] = f;
        return f;
      }

      expect(
        await blockBody('ok').timeout(const Duration(seconds: 1),
            onTimeout: () => -1),
        42,
      );
      expect(
        await arrowBody('bad').timeout(const Duration(milliseconds: 300),
            onTimeout: () => -1),
        -1,
        reason: 'If this stops deadlocking, Dart changed and the guard in '
            'ArchiveService._get can be simplified.',
      );
    });
  });
}
