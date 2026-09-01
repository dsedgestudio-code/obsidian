import 'package:flutter_test/flutter_test.dart';
import 'package:obsidian/services/trigram_index.dart';

void main() {
  group('trigram generation', () {
    test('pads like pg_trgm so short words still index', () {
      expect(TrigramIndex.trigramsOf('cat'), {'  c', ' ca', 'cat', 'at '});
    });

    test('a single character still produces trigrams', () {
      expect(TrigramIndex.trigramsOf('a'), {'  a', ' a '});
    });

    test('punctuation and case are normalised away', () {
      expect(
        TrigramIndex.trigramsOf('Spider-Man!'),
        TrigramIndex.trigramsOf('spider man'),
      );
    });

    test('empty and symbol-only input yields nothing', () {
      expect(TrigramIndex.trigramsOf(''), isEmpty);
      expect(TrigramIndex.trigramsOf('   '), isEmpty);
      expect(TrigramIndex.trigramsOf('!!!'), isEmpty);
    });
  });

  group('search behaviour', () {
    late TrigramIndex<String> ix;

    setUp(() {
      ix = TrigramIndex<String>();
      for (final t in [
        'Interstellar',
        'The Interview',
        'Inception',
        'Breaking Bad',
        'Better Call Saul',
        'The Dark Knight',
        'Night of the Living Dead',
      ]) {
        ix.add(t, t, t);
      }
    });

    test('exact title ranks first', () {
      expect(ix.search('Interstellar').first.value, 'Interstellar');
    });

    // The whole reason trigrams exist here rather than contains().
    test('tolerates a typo that contains() would miss', () {
      final hits = ix.search('intersteler');
      expect(hits, isNotEmpty);
      expect(hits.first.value, 'Interstellar');
      expect('Interstellar'.toLowerCase().contains('intersteler'), isFalse);
    });

    test('tolerates a transposition', () {
      expect(ix.search('Incepiton').first.value, 'Inception');
    });

    test('matches a word from the middle of a title', () {
      expect(ix.search('living').first.value, 'Night of the Living Dead');
    });

    test('scores are ordered descending', () {
      final hits = ix.search('the');
      for (var i = 1; i < hits.length; i++) {
        expect(hits[i - 1].score >= hits[i].score, isTrue);
      }
    });

    test('nonsense returns nothing rather than everything', () {
      expect(ix.search('zzzqqqxxx'), isEmpty);
    });

    test('empty query returns nothing', () {
      expect(ix.search(''), isEmpty);
      expect(ix.search('  '), isEmpty);
    });

    test('limit is respected', () {
      expect(ix.search('the', limit: 2).length, lessThanOrEqualTo(2));
    });
  });

  group('indexing', () {
    test('re-adding the same key does not duplicate', () {
      final ix = TrigramIndex<String>();
      ix.add('k', 'Interstellar', 'a');
      ix.add('k', 'Interstellar', 'b');
      expect(ix.length, 1);
      expect(ix.search('interstellar').single.value, 'a');
    });

    test('items with no indexable text are skipped, not stored', () {
      final ix = TrigramIndex<String>();
      ix.add('k', '!!!', 'x');
      expect(ix.length, 0);
    });

    test('clear empties everything', () {
      final ix = TrigramIndex<String>();
      ix.add('k', 'Interstellar', 'a');
      ix.clear();
      expect(ix.length, 0);
      expect(ix.gramCount, 0);
      expect(ix.search('interstellar'), isEmpty);
    });
  });

  // Not an assertion about being "fast" — a measurement, so the claim is a
  // number instead of an adjective. Threshold is deliberately loose; it exists
  // to catch an accidental O(n^2), not to police milliseconds.
  test('benchmark: 5000 titles', () {
    final ix = TrigramIndex<String>();
    final sw = Stopwatch()..start();
    for (var i = 0; i < 5000; i++) {
      ix.add('id$i', 'Movie Title Number $i The Return', 'v$i');
    }
    final buildMs = sw.elapsedMilliseconds;

    sw.reset();
    for (var i = 0; i < 100; i++) {
      ix.search('movie titel numbr $i');
    }
    final searchUs = sw.elapsedMicroseconds / 100;

    // ignore: avoid_print
    print('  index build: ${buildMs}ms for ${ix.length} docs '
        '(${ix.gramCount} distinct trigrams)');
    // ignore: avoid_print
    print('  search: ${searchUs.toStringAsFixed(0)}us per query');

    expect(ix.length, 5000);
    expect(buildMs, lessThan(5000));
  });

  // The realistic figure. The corpus above is worst-case on purpose: every doc
  // shares nearly every trigram, so one query touches all 5000 posting entries.
  // Real titles are far more distinct, which is the case the index is for.
  test('benchmark: 5000 varied titles', () {
    const words = [
      'shadow', 'crimson', 'iron', 'last', 'silent', 'winter', 'ghost',
      'saint', 'velvet', 'hollow', 'ember', 'north', 'quiet', 'savage',
      'amber', 'tide', 'raven', 'stone', 'fever', 'orchid', 'marrow',
      'glass', 'cobalt', 'wren',
    ];
    final ix = TrigramIndex<String>();
    final sw = Stopwatch()..start();
    for (var i = 0; i < 5000; i++) {
      final a = words[i % words.length];
      final b = words[(i * 7) % words.length];
      final c = words[(i * 13) % words.length];
      ix.add('id$i', '$a $b $c ${1900 + (i % 125)}', 'v$i');
    }
    final buildMs = sw.elapsedMilliseconds;

    sw.reset();
    for (var i = 0; i < 200; i++) {
      ix.search('crimsom shadwo');
    }
    final searchUs = sw.elapsedMicroseconds / 200;

    // ignore: avoid_print
    print('  varied build:  ${buildMs}ms for ${ix.length} docs '
        '(${ix.gramCount} distinct trigrams)');
    // ignore: avoid_print
    print('  varied search: ${searchUs.toStringAsFixed(0)}us per query');

    expect(ix.search('crimsom shadwo'), isNotEmpty,
        reason: 'a double-typo query should still match');
  });
}
