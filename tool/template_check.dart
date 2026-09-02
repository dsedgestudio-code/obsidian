// Run: dart --enable-asserts tool/template_check.dart
//
// Checks the compiled-in source templates actually produce sane URLs.
//
// This exists because of a one-character bug that shipped: the TV template was
// written `{season}{episode}` with no separator, so Season 1 Episode 4 became
// ".../14" and Season 1 Episode 12 became ".../112". Every episode would have
// resolved to the wrong place, and on a TV in another house the symptom would
// have been "the episode picker is broken again" with no way to see why.
//
// The substitution logic itself lives in SettingsService, which needs Flutter.
// It is duplicated here deliberately and kept trivial: this checks the SHAPE of
// the templates, which is the part a human types and therefore the part that
// gets typos.
import '../lib/constants/api_constants.dart';

String sub(String t,
        {int id = 1396, String type = 'tv', int s = 1, int e = 1,
        String lang = 'hi', String title = 'Test'}) =>
    t
        .replaceAll('{id}', '$id')
        .replaceAll('{type}', type)
        .replaceAll('{season}', '$s')
        .replaceAll('{episode}', '$e')
        .replaceAll('{lang}', lang)
        .replaceAll('{title}', Uri.encodeComponent(title));

void main() {
  var checked = 0;

  void wellFormed(String label, String url) {
    assert(!url.contains('{') && !url.contains('}'),
        '$label left an unsubstituted placeholder: $url');
    final uri = Uri.tryParse(url);
    if (uri == null) throw StateError('$label is not a parseable URL: $url');
    assert(uri.scheme == 'https', '$label is not https: $url');
    assert(uri.host.isNotEmpty, '$label has no host: $url');
    // A doubled slash in the path means a placeholder resolved to an empty
    // string somewhere.
    assert(!uri.path.contains('//'), '$label has an empty path segment: $url');
    checked++;
  }

  if (defaultSourceTemplate.trim().isNotEmpty) {
    wellFormed('movie template', sub(defaultSourceTemplate, type: 'movie'));
  }

  if (defaultTvSourceTemplate.trim().isNotEmpty) {
    assert(defaultTvSourceTemplate.contains('{season}') &&
        defaultTvSourceTemplate.contains('{episode}'),
        'TV template has no {season}/{episode} — every series plays its pilot');

    // THE bug. Two different episodes must produce two different URLs, and
    // neither may be a prefix collision of the other. `{season}{episode}` gives
    // S1E4 -> "14" and S1E12 -> "112"; both parse, both are wrong, and nothing
    // else in the app would ever notice.
    final s1e4 = sub(defaultTvSourceTemplate, s: 1, e: 4);
    final s1e12 = sub(defaultTvSourceTemplate, s: 1, e: 12);
    final s2e1 = sub(defaultTvSourceTemplate, s: 2, e: 1);
    final s14e1 = sub(defaultTvSourceTemplate, s: 14, e: 1);

    wellFormed('tv template', s1e4);
    assert(s1e4 != s1e12 && s1e4 != s2e1, 'episodes collide');
    // S1E4 and S14E1 are the giveaway: with no separator both render "141".
    assert(sub(defaultTvSourceTemplate, s: 1, e: 41) != s14e1,
        'season and episode are not separated — S1E41 and S14E1 produce the '
        'same URL. Put a "/" between {season} and {episode}.');

    checked++;
  }

  // Not a failure, just worth stating: the audio picker is inert without it.
  final hasLang = defaultSourceTemplate.contains('{lang}') ||
      defaultTvSourceTemplate.contains('{lang}');

  print('ok: $checked template(s) well-formed, '
      '{lang} ${hasLang ? "present" : "ABSENT (audio picker will be inert)"}');
}
