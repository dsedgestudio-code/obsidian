/// An inverted trigram index with Dice-coefficient scoring.
///
/// What this is actually for, so nobody mistakes it later: at the few thousand
/// titles this app caches in a session, a plain `contains()` scan is already
/// sub-millisecond. Trigrams are NOT here to beat that on speed. They are here
/// for two things `contains()` cannot do:
///
///   1. Typo tolerance — "intersteler" still finds Interstellar.
///   2. Ranking — results come back ordered by similarity, not by array order.
///
/// The real latency win is answering from memory at all instead of waiting on a
/// network round trip, which is why the search screens query this first and
/// merge remote results in when they arrive. On YouTube that also avoids
/// spending 100 quota units on a query the cache could already answer.
///
/// Scheme is pg_trgm's: lowercase, strip to alphanumerics, split on words, pad
/// each word with two leading spaces and one trailing, then take every 3-char
/// window. Padding is what makes short words and prefixes match.
class TrigramIndex<T> {
  final Map<String, List<int>> _postings = {};
  final List<T> _values = [];
  final List<int> _gramCounts = [];
  final Map<String, int> _idsByKey = {};

  int get length => _values.length;
  int get gramCount => _postings.length;

  bool containsKey(String key) => _idsByKey.containsKey(key);

  void clear() {
    _postings.clear();
    _values.clear();
    _gramCounts.clear();
    _idsByKey.clear();
  }

  /// [key] dedupes — the same title indexed from two different rows is one doc.
  /// Re-adding a known key is a no-op rather than a duplicate posting.
  void add(String key, String text, T value) {
    if (_idsByKey.containsKey(key)) return;
    final grams = trigramsOf(text);
    if (grams.isEmpty) return;

    final id = _values.length;
    _values.add(value);
    _gramCounts.add(grams.length);
    _idsByKey[key] = id;

    for (final g in grams) {
      (_postings[g] ??= <int>[]).add(id);
    }
  }

  void addAll(Iterable<T> items, {
    required String Function(T) key,
    required String Function(T) text,
  }) {
    for (final item in items) {
      add(key(item), text(item), item);
    }
  }

  /// Returns matches ordered best-first.
  ///
  /// [minScore] of 0.18 is deliberately loose: it lets a short query match a
  /// long title (a 3-word query against a 10-word title can only ever score so
  /// high under Dice), while still cutting the tail of one-trigram coincidences.
  List<TrigramHit<T>> search(
    String query, {
    int limit = 30,
    double minScore = 0.18,
  }) {
    final qGrams = trigramsOf(query);
    if (qGrams.isEmpty) return const [];

    // Count shared trigrams per document in one pass over the postings.
    final shared = <int, int>{};
    for (final g in qGrams) {
      final posting = _postings[g];
      if (posting == null) continue;
      for (final id in posting) {
        shared[id] = (shared[id] ?? 0) + 1;
      }
    }
    if (shared.isEmpty) return const [];

    final hits = <TrigramHit<T>>[];
    shared.forEach((id, count) {
      // Dice coefficient: 2|A∩B| / (|A|+|B|). Symmetric and length-normalised,
      // so a long title cannot win just by having more trigrams.
      final score = (2 * count) / (qGrams.length + _gramCounts[id]);
      if (score >= minScore) {
        hits.add(TrigramHit<T>(_values[id], score));
      }
    });

    hits.sort((a, b) => b.score.compareTo(a.score));
    return hits.length > limit ? hits.sublist(0, limit) : hits;
  }

  /// Exposed for tests and for callers that want to size a corpus.
  static Set<String> trigramsOf(String input) {
    final normalised = input
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim();
    if (normalised.isEmpty) return const {};

    final out = <String>{};
    for (final word in normalised.split(' ')) {
      if (word.isEmpty) continue;
      // pg_trgm pads with two leading and one trailing space, which is what
      // makes a 1- or 2-character word produce usable trigrams at all.
      final padded = '  $word ';
      for (var i = 0; i + 3 <= padded.length; i++) {
        out.add(padded.substring(i, i + 3));
      }
    }
    return out;
  }
}

class TrigramHit<T> {
  final T value;
  final double score;
  const TrigramHit(this.value, this.score);
}
