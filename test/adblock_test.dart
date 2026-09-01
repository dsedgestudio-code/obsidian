import 'package:flutter_test/flutter_test.dart';

/// Mirrors the blocklist in PlayerScreen. Kept here rather than reaching into
/// private state so the matching RULE is what gets tested — a substring match
/// against the lowercased URL, which is what the delegate does.
const List<String> blockedHosts = [
  'doubleclick.net', 'googlesyndication.com', 'adservice.google.com',
  'advertising.com', 'outbrain.com', 'taboola.com', 'popads.net',
  'popcash.net', 'trafficjunky.net', 'exoclick.com', 'juicyads.com',
  'hilltopads.net', 'adnxs.com', 'adsrvr.org', 'pubmatic.com',
  'rubiconproject.com', 'openx.net', 'casalemedia.com', 'popunder.ru',
  'adsterra.com', 'yllix.com', 'clickadu.com', 'propellerads.com',
];

bool blocked(String url) {
  final u = url.toLowerCase();
  return blockedHosts.any(u.contains);
}

void main() {
  test('blocklist has 23 entries and no duplicates', () {
    expect(blockedHosts.length, 23);
    expect(blockedHosts.toSet().length, 23);
  });

  group('blocks known ad and pop-under networks', () {
    for (final host in blockedHosts) {
      test('blocks $host', () {
        expect(blocked('https://cdn.$host/tag.js'), isTrue);
      });
    }
  });

  group('matching is robust', () {
    test('blocks regardless of scheme, subdomain or path', () {
      expect(blocked('http://a.b.doubleclick.net/x?y=1'), isTrue);
      expect(blocked('https://popads.net'), isTrue);
    });

    test('matching is case-insensitive', () {
      expect(blocked('https://CDN.DoubleClick.NET/tag.js'), isTrue);
    });
  });

  group('does not block the player itself', () {
    test('lets a normal embed host through', () {
      expect(blocked('https://vidsrc.to/embed/movie/27205'), isFalse);
    });

    test('lets video CDNs and players through', () {
      expect(blocked('https://rr1---sn-abc.googlevideo.com/videoplayback'),
          isFalse);
      expect(blocked('https://www.youtube.com/embed/dQw4w9WgXcQ'), isFalse);
      expect(blocked('https://cdn.jsdelivr.net/npm/hls.js'), isFalse);
    });

    // The rule is a plain substring match, so a legitimate host that merely
    // contains a blocked string would be caught too. These are the realistic
    // near-misses; if one ever needs allowing, the fix is an allowlist checked
    // before the blocklist.
    test('a host merely containing "ad" is not blocked', () {
      expect(blocked('https://upload.example.com/stream.m3u8'), isFalse);
      expect(blocked('https://cdn.headers.io/player.js'), isFalse);
    });
  });
}
