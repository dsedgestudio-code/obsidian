import 'package:flutter_test/flutter_test.dart';
import 'package:obsidian/models/yt_video.dart';
import 'package:obsidian/services/piped_service.dart';
import 'package:obsidian/services/youtube_data_service.dart';

YtVideo v(String id) => YtVideo(
      videoId: id,
      title: 't',
      thumbnailUrl: '',
      channelName: '',
      channelId: '',
      viewCount: '',
      uploadedDate: '',
      durationSeconds: 0,
    );

void main() {
  group('duration formatting', () {
    test('under an hour is m:ss', () {
      expect(
        YtVideo(
          videoId: 'a', title: '', thumbnailUrl: '', channelName: '',
          channelId: '', viewCount: '', uploadedDate: '', durationSeconds: 754,
        ).durationLabel,
        '12:34',
      );
    });

    test('over an hour is h:mm:ss', () {
      expect(
        YtVideo(
          videoId: 'a', title: '', thumbnailUrl: '', channelName: '',
          channelId: '', viewCount: '', uploadedDate: '', durationSeconds: 3723,
        ).durationLabel,
        '1:02:03',
      );
    });

    test('zero duration means live, not 0:00', () {
      expect(v('a').durationLabel, 'LIVE');
      expect(v('a').isLive, isTrue);
    });
  });

  group('view count compaction', () {
    test('compacts large integers the way YouTube does', () {
      expect(YtVideo.compactViews(1500000), '1.5M views');
      expect(YtVideo.compactViews(2300), '2.3K views');
      expect(YtVideo.compactViews(950), '950 views');
      expect(YtVideo.compactViews(1200000000), '1.2B views');
    });

    test('passes through a string that already says views', () {
      expect(YtVideo.compactViews('1.2M views'), '1.2M views');
    });

    test('null and negative yield empty, not a crash', () {
      expect(YtVideo.compactViews(null), '');
      expect(YtVideo.compactViews(-5), '');
    });
  });

  group('id extraction', () {
    // Piped returns paths, not ids: "/watch?v=ID" and "/channel/ID".
    test('pulls a video id out of a watch path', () {
      expect(YtVideo.idFromPath('/watch?v=dQw4w9WgXcQ', prefix: 'v='),
          'dQw4w9WgXcQ');
    });

    test('stops at a trailing query parameter', () {
      expect(YtVideo.idFromPath('/watch?v=abc123&t=30s', prefix: 'v='), 'abc123');
    });

    test('pulls a channel id', () {
      expect(YtVideo.idFromPath('/channel/UC_x5XG1OV2P6uZZ5FSM9Ttw',
          prefix: '/channel/'), 'UC_x5XG1OV2P6uZZ5FSM9Ttw');
    });

    test('non-string input yields empty', () {
      expect(YtVideo.idFromPath(null, prefix: 'v='), '');
      expect(YtVideo.idFromPath(42, prefix: 'v='), '');
    });
  });

  group('Piped video parsing', () {
    test('parses a stream item', () {
      final parsed = PipedService.parseVideo({
        'type': 'stream',
        'url': '/watch?v=abc123',
        'title': 'A video',
        'thumbnail': 'https://t/1.jpg',
        'uploaderName': 'Chan',
        'uploaderUrl': '/channel/UC123',
        'views': 1500000,
        'duration': 754,
      });
      expect(parsed!.videoId, 'abc123');
      expect(parsed.channelId, 'UC123');
      expect(parsed.viewCount, '1.5M views');
      expect(parsed.durationLabel, '12:34');
    });

    // Piped mixes playlists and channels into the same arrays. Letting one
    // through would put an unplayable card in a video grid.
    test('rejects non-stream types', () {
      expect(PipedService.parseVideo({'type': 'playlist', 'url': '/p?list=1'}),
          isNull);
      expect(PipedService.parseVideo({'type': 'channel', 'url': '/channel/UC1'}),
          isNull);
    });

    test('rejects an item with no video id', () {
      expect(PipedService.parseVideo({'type': 'stream', 'title': 'x'}), isNull);
    });
  });

  group('embed URL construction', () {
    // The embed URL is built from the videoId we already hold — the Data API
    // call is a pre-flight that catches unplayable videos, not the source of
    // this URL. If the shape below drifts, every video opens a blank iframe.
    test('builds the autoplay embed URL', () {
      const e = YtEmbed(videoId: 'dQw4w9WgXcQ', embedHtml: '', verified: true);
      expect(
        e.playerUrl,
        'https://www.youtube.com/embed/dQw4w9WgXcQ'
            '?autoplay=1&playsinline=1&rel=0',
      );
    });

    test('autoplay is always requested', () {
      const e = YtEmbed(videoId: 'abc', embedHtml: '', verified: false);
      expect(e.playerUrl.contains('autoplay=1'), isTrue);
    });

    // verified=false means no API key was configured and the pre-flight was
    // skipped. Playback must still work in that state — refusing to play over a
    // missing optional check would break a path that needs no key at all.
    test('an unverified embed still yields a playable URL', () {
      const e = YtEmbed(videoId: 'abc', embedHtml: '', verified: false);
      expect(e.playerUrl.startsWith('https://www.youtube.com/embed/'), isTrue);
    });

    test('rel=0 keeps the end screen on the same channel', () {
      const e = YtEmbed(videoId: 'abc', embedHtml: '', verified: true);
      expect(e.playerUrl.contains('rel=0'), isTrue);
    });
  });
}
