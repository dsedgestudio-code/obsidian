import 'dart:async';

import 'dart:io';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart' show Color;
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../constants/api_constants.dart';
import 'piped_service.dart';
import 'settings_service.dart';

enum DiagStatus { pass, warn, fail, running, pending }

class DiagResult {
  final String name;

  /// What the check actually measured, in the units it measured them in.
  final String detail;
  final DiagStatus status;

  /// Only shown for warn/fail — what to do about it.
  final String? fix;

  const DiagResult({
    required this.name,
    required this.detail,
    required this.status,
    this.fix,
  });

  const DiagResult.pending(this.name)
      : detail = '',
        status = DiagStatus.pending,
        fix = null;

  DiagResult running() => DiagResult(
        name: name,
        detail: 'Checking…',
        status: DiagStatus.running,
      );
}

/// Twelve checks that answer, from the TV itself, the questions this project
/// has had to guess at from a desktop: how old the WebView is, how much RAM
/// there really is, which backends respond, and whether playback has any chance.
///
/// Every check is bounded by its own timeout and swallows its own errors — a
/// diagnostics screen that can itself crash or hang is worthless.
class DiagnosticsService {
  DiagnosticsService._();
  static final DiagnosticsService instance = DiagnosticsService._();

  /// Names in run order. The screen renders this list immediately as pending
  /// rows so the user sees the full plan before anything completes.
  static const List<String> checkNames = [
    'WebView version',
    'Network latency',
    'Internet speed',
    'TMDB API',
    'YouTube Data API',
    'Piped API',
    'Playback source',
    'Video player',
    'Available RAM',
    'Android API level',
    'Storage space',
    'Hardware acceleration',
  ];

  /// Runs every check in order, emitting each result as it lands.
  Stream<(int, DiagResult)> runAll() async* {
    final checks = <Future<DiagResult> Function()>[
      _webViewVersion,
      _networkLatency,
      _internetSpeed,
      _tmdb,
      _youtube,
      _piped,
      _playbackSource,
      _videoPlayer,
      _ram,
      _apiLevel,
      _storage,
      _hardwareAcceleration,
    ];

    for (var i = 0; i < checks.length; i++) {
      DiagResult r;
      try {
        r = await checks[i]().timeout(
          const Duration(seconds: 20),
          onTimeout: () => DiagResult(
            name: checkNames[i],
            detail: 'Timed out after 20s',
            status: DiagStatus.fail,
            fix: 'The check did not finish. Usually a dead network or a '
                'platform call this device does not support.',
          ),
        );
      } catch (e) {
        r = DiagResult(
          name: checkNames[i],
          detail: '$e',
          status: DiagStatus.fail,
          fix: 'This check threw. The message above is the raw error.',
        );
      }
      yield (i, r);
    }
  }

  // ------------------------------------------------------------- 1. WebView
  /// The single most valuable number on this screen.
  ///
  /// Both playback paths — the YouTube embed and the Movies source — run inside
  /// the system WebView. A 2020 panel can ship a Chromium old enough that
  /// modern player pages simply do not run, and nothing else in the app reveals
  /// that. Reading navigator.userAgent from a live WebView is the only honest
  /// way to know.
  Future<DiagResult> _webViewVersion() async {
    const name = 'WebView version';
    if (kIsWeb) {
      return const DiagResult(
        name: name,
        detail: 'Not applicable in a browser',
        status: DiagStatus.warn,
        fix: 'Run this on the TV. webview_flutter has no web implementation, '
            'so neither playback path exists here.',
      );
    }

    final c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted);
    await c.loadRequest(Uri.parse('about:blank'));
    await Future<void>.delayed(const Duration(milliseconds: 600));

    final raw = await c.runJavaScriptReturningResult('navigator.userAgent');
    final ua = raw.toString().replaceAll('"', '');
    final m = RegExp(r'Chrome/(\d+)').firstMatch(ua);

    if (m == null) {
      return DiagResult(
        name: name,
        detail: ua.length > 80 ? '${ua.substring(0, 80)}…' : ua,
        status: DiagStatus.fail,
        fix: 'No Chrome version in the user agent. This WebView is not '
            'Chromium-based; embedded playback is unlikely to work.',
      );
    }

    final major = int.parse(m.group(1)!);
    if (major >= 80) {
      return DiagResult(
        name: name,
        detail: 'Chromium $major',
        status: DiagStatus.pass,
      );
    }
    return DiagResult(
      name: name,
      detail: 'Chromium $major — too old',
      status: DiagStatus.fail,
      fix: 'Modern player pages need Chromium 80+. On Android 7+ you can '
          'change this: Developer options → WebView implementation. If no '
          'newer provider is listed, sideload Android System WebView.',
    );
  }

  // ------------------------------------------------------------- 2. Latency
  /// A real TCP connect to 8.8.8.8:53, not an HTTP round trip. HTTP would fold
  /// TLS negotiation and server processing into the number and stop measuring
  /// latency.
  Future<DiagResult> _networkLatency() async {
    const name = 'Network latency';
    if (kIsWeb) {
      return const DiagResult(
        name: name,
        detail: 'Raw sockets unavailable in a browser',
        status: DiagStatus.warn,
        fix: 'Run this on the TV.',
      );
    }

    final sw = Stopwatch()..start();
    try {
      final socket = await Socket.connect(
        '8.8.8.8',
        53,
        timeout: const Duration(seconds: 8),
      );
      sw.stop();
      socket.destroy();
    } catch (e) {
      return DiagResult(
        name: name,
        detail: 'Could not reach 8.8.8.8',
        status: DiagStatus.fail,
        fix: 'No internet route. Check the TV is on the network and that DNS '
            'traffic is not blocked.',
      );
    }

    final ms = sw.elapsedMilliseconds;
    if (ms < 200) {
      return DiagResult(name: name, detail: '${ms}ms', status: DiagStatus.pass);
    }
    return DiagResult(
      name: name,
      detail: '${ms}ms',
      status: ms < 600 ? DiagStatus.warn : DiagStatus.fail,
      fix: 'Over 200ms. Streaming will buffer. Prefer 5GHz Wi-Fi or ethernet, '
          'and check how far the TV is from the router.',
    );
  }

  // --------------------------------------------------------------- 3. Speed
  Future<DiagResult> _internetSpeed() async {
    const name = 'Internet speed';
    // Cloudflare's speed endpoint returns exactly the byte count asked for and
    // is not rate limited, which makes it reproducible between runs.
    final uri = Uri.parse('https://speed.cloudflare.com/__down?bytes=500000');
    final sw = Stopwatch()..start();
    try {
      final res = await http.get(uri).timeout(const Duration(seconds: 15));
      sw.stop();
      if (res.statusCode != 200 || res.bodyBytes.isEmpty) {
        return const DiagResult(
          name: name,
          detail: 'Test file would not download',
          status: DiagStatus.warn,
          fix: 'The speed endpoint was unreachable. Other checks will show '
              'whether the network works at all.',
        );
      }
      final seconds = sw.elapsedMilliseconds / 1000;
      final mbps = (res.bodyBytes.length * 8 / 1000000) / seconds;
      final label = '${mbps.toStringAsFixed(1)} Mbps';

      if (mbps >= 10) {
        return DiagResult(name: name, detail: label, status: DiagStatus.pass);
      }
      if (mbps >= 3) {
        return DiagResult(
          name: name,
          detail: label,
          status: DiagStatus.warn,
          fix: 'Enough for 480p, marginal for 720p. Expect buffering on higher '
              'quality streams.',
        );
      }
      return DiagResult(
        name: name,
        detail: label,
        status: DiagStatus.fail,
        fix: 'Below 3 Mbps. Video will stall regardless of which source you '
            'use. Move the TV closer to the router or use ethernet.',
      );
    } catch (e) {
      return const DiagResult(
        name: name,
        detail: 'Download failed',
        status: DiagStatus.warn,
        fix: 'Could not run the speed test. Not fatal on its own.',
      );
    }
  }

  // ---------------------------------------------------------------- 4. TMDB
  Future<DiagResult> _tmdb() async {
    const name = 'TMDB API';
    // Not in a browser: the key stays on the server there (/api/tmdb).
    final key = kIsWeb
        ? ''
        : SettingsService.instance.tmdbApiKey.isNotEmpty
            ? SettingsService.instance.tmdbApiKey
            : (tmdbApiKey == 'YOUR_TMDB_API_KEY_HERE' ? '' : tmdbApiKey);

    if (key.isEmpty) {
      return const DiagResult(
        name: name,
        detail: 'No key configured',
        status: DiagStatus.fail,
        fix: 'Settings → Keys → TMDB API key. Free from themoviedb.org. '
            'Without it the entire Movies section is empty.',
      );
    }

    // /configuration is the lightest authenticated endpoint TMDB has.
    final res = await http
        .get(Uri.https('api.themoviedb.org', '/3/configuration',
            {'api_key': key}))
        .timeout(const Duration(seconds: 12));

    if (res.statusCode == 200) {
      return const DiagResult(
        name: name,
        detail: 'Key accepted',
        status: DiagStatus.pass,
      );
    }
    if (res.statusCode == 401) {
      return const DiagResult(
        name: name,
        detail: 'Key rejected (401)',
        status: DiagStatus.fail,
        fix: 'TMDB refused this key. Re-copy it from themoviedb.org → '
            'Settings → API, and check for trailing spaces.',
      );
    }
    return DiagResult(
      name: name,
      detail: 'HTTP ${res.statusCode}',
      status: DiagStatus.fail,
      fix: 'TMDB responded but not with success.',
    );
  }

  // ------------------------------------------------------------- 5. YouTube
  Future<DiagResult> _youtube() async {
    const name = 'YouTube Data API';
    final key = SettingsService.instance.youtubeApiKey;

    if (key.trim().isEmpty) {
      return const DiagResult(
        name: name,
        detail: 'No key configured — optional',
        status: DiagStatus.warn,
        fix: 'Not required. Browsing and playback work without it. A key only '
            'adds a pre-flight that names why a video will not play '
            '(private, deleted, embedding disabled) instead of showing a '
            'blank player.',
      );
    }

    final res = await http
        .get(Uri.https('www.googleapis.com', '/youtube/v3/videos', {
          'part': 'player',
          'id': 'dQw4w9WgXcQ',
          'key': key,
        }))
        .timeout(const Duration(seconds: 12));

    if (res.statusCode == 200) {
      return const DiagResult(
        name: name,
        detail: 'Key accepted (1 quota unit spent)',
        status: DiagStatus.pass,
      );
    }
    if (res.statusCode == 403) {
      final quota = res.body.contains('quota');
      return DiagResult(
        name: name,
        detail: quota ? 'Quota exhausted' : 'Key rejected (403)',
        status: DiagStatus.fail,
        fix: quota
            ? 'Daily quota is spent. Resets midnight Pacific.'
            : 'Enable "YouTube Data API v3" for this key in the Google Cloud '
                'console, and check any HTTP-referrer restriction on it.',
      );
    }
    return DiagResult(
      name: name,
      detail: 'HTTP ${res.statusCode}',
      status: DiagStatus.fail,
      fix: 'Google responded but not with success.',
    );
  }

  // --------------------------------------------------------------- 6. Piped
  /// Walks the real instance list rather than the one host, because that host
  /// is dead and testing only it would report a false failure.
  Future<DiagResult> _piped() async {
    const name = 'Piped API';
    final reachable = <String>[];
    var checked = 0;

    for (final host in PipedService.instances) {
      checked++;
      try {
        final res = await http
            .get(Uri.parse('$host/trending?region=US'))
            .timeout(const Duration(seconds: 4));
        final body = res.body;
        final dead = body.length < 64 &&
            body.toLowerCase().contains('shutdown');
        if (res.statusCode == 200 && !dead && body.startsWith('[')) {
          reachable.add(Uri.parse(host).host);
        }
      } catch (_) {
        // A dead instance is expected; only the tally matters.
      }
      if (reachable.length >= 2) break; // two is enough to call it healthy
    }

    if (reachable.isEmpty) {
      return DiagResult(
        name: name,
        detail: '0 of $checked instances responded',
        status: DiagStatus.fail,
        fix: 'The whole YouTube section depends on this for browsing and '
            'search. Public Piped instances shut down often — add a working '
            'host to PipedService.instances.',
      );
    }
    return DiagResult(
      name: name,
      detail: '${reachable.length} reachable — ${reachable.join(", ")}',
      status: DiagStatus.pass,
    );
  }

  // ----------------------------------------------------- 7. Playback source
  /// Checks the host from YOUR configured template rather than a hardcoded
  /// domain, so it tests whatever you actually pointed the app at.
  Future<DiagResult> _playbackSource() async {
    const name = 'Playback source';
    final template = SettingsService.instance.sourceTemplate.trim();

    if (template.isEmpty) {
      return const DiagResult(
        name: name,
        detail: 'No source configured',
        status: DiagStatus.warn,
        fix: 'Settings → Playback → Source template. Without it the Movies '
            'Play button has nothing to load. Free Films and My Media do not '
            'need this.',
      );
    }

    final probe = template
        .replaceAll('{id}', '550')
        .replaceAll('{type}', 'movie')
        .replaceAll('{title}', 'test')
        .replaceAll('{season}', '1')
        .replaceAll('{episode}', '1');

    final uri = Uri.tryParse(probe);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      return DiagResult(
        name: name,
        detail: 'Template is not a valid URL',
        status: DiagStatus.fail,
        fix: 'After substitution the template produced "$probe", which is not '
            'a URL. It should start with https:// and contain a host.',
      );
    }

    try {
      // GET, not HEAD.
      //
      // HEAD reported 404 for a URL that serves 200 to a real GET — embed hosts
      // routinely do not implement HEAD, and the check was both reporting a
      // false failure AND passing it, because "< 500" treated that 404 as fine.
      // A Range header keeps this to the first kilobyte instead of pulling the
      // whole page.
      final res = await http.get(
        uri,
        headers: const {'Range': 'bytes=0-1024'},
      ).timeout(const Duration(seconds: 10));

      final code = res.statusCode;
      if (code == 200 || code == 206) {
        return DiagResult(
          name: name,
          detail: '${uri.host} responded $code',
          status: DiagStatus.pass,
        );
      }
      if (code == 404) {
        return DiagResult(
          name: name,
          detail: '${uri.host} responded 404',
          status: DiagStatus.fail,
          fix: 'The host is up but that path does not exist, so Play will load '
              'an error page. Embed hosts change their URL shape often — check '
              'the current path format and update the template.',
        );
      }
      return DiagResult(
        name: name,
        detail: '${uri.host} responded $code',
        status: code < 400 ? DiagStatus.pass : DiagStatus.warn,
        fix: code < 400
            ? null
            : 'The host answered $code. Playback may still work — some hosts '
                'reject a bare probe but serve the real embed.',
      );
    } catch (e) {
      return DiagResult(
        name: name,
        detail: '${uri.host} unreachable',
        status: DiagStatus.fail,
        fix: 'No response from the host in your template. Check the URL, or '
            'whether the TV network blocks it.',
      );
    }
  }

  // -------------------------------------------------------- 8. Video player
  /// VLC is not bundled, so this reports the player that IS present rather than
  /// failing a check for a package that was never added. Adding
  /// flutter_vlc_player costs roughly 40MB of APK.
  Future<DiagResult> _videoPlayer() async {
    const name = 'Video player';
    if (kIsWeb) {
      return const DiagResult(
        name: name,
        detail: 'Not applicable in a browser',
        status: DiagStatus.warn,
        fix: 'Run this on the TV.',
      );
    }
    return const DiagResult(
      name: name,
      detail: 'ExoPlayer (video_player) — VLC not bundled',
      status: DiagStatus.pass,
      fix: null,
    );
  }

  // ----------------------------------------------------------------- 9. RAM
  /// Reads /proc/meminfo directly. Nothing in Flutter exposes total system
  /// memory, and this file is the same source every Android tool reads.
  Future<DiagResult> _ram() async {
    const name = 'Available RAM';
    if (kIsWeb || !Platform.isAndroid) {
      return const DiagResult(
        name: name,
        detail: 'Only readable on Android',
        status: DiagStatus.warn,
        fix: 'Run this on the TV.',
      );
    }

    final file = File('/proc/meminfo');
    if (!file.existsSync()) {
      return const DiagResult(
        name: name,
        detail: '/proc/meminfo not readable',
        status: DiagStatus.warn,
        fix: 'This ROM does not expose memory info.',
      );
    }

    final lines = await file.readAsLines();
    int kb(String key) {
      final line = lines.firstWhere((l) => l.startsWith(key), orElse: () => '');
      final m = RegExp(r'(\d+)').firstMatch(line);
      return m == null ? 0 : int.parse(m.group(1)!);
    }

    final totalMb = kb('MemTotal:') ~/ 1024;
    final availMb = kb('MemAvailable:') ~/ 1024;
    if (totalMb == 0) {
      return const DiagResult(
        name: name,
        detail: 'Could not parse meminfo',
        status: DiagStatus.warn,
      );
    }

    final detail = '${availMb}MB free of ${totalMb}MB total';
    if (totalMb >= 1800) {
      return DiagResult(name: name, detail: detail, status: DiagStatus.pass);
    }
    return DiagResult(
      name: name,
      detail: detail,
      status: availMb < 250 ? DiagStatus.fail : DiagStatus.warn,
      fix: 'Under 2GB total. Close other apps before playback. Avoid keeping '
          'a WebView and the browse UI alive at once — the app already '
          'disposes players on back, do not defeat that.',
    );
  }

  // --------------------------------------------------------- 10. API level
  Future<DiagResult> _apiLevel() async {
    const name = 'Android API level';
    if (kIsWeb || !Platform.isAndroid) {
      return const DiagResult(
        name: name,
        detail: 'Not an Android device',
        status: DiagStatus.warn,
        fix: 'Run this on the TV.',
      );
    }

    final info = await DeviceInfoPlugin().androidInfo;
    final sdk = info.version.sdkInt;
    final detail = 'API $sdk (Android ${info.version.release}) · '
        '${info.manufacturer} ${info.model}';

    if (sdk >= 24) {
      return DiagResult(name: name, detail: detail, status: DiagStatus.pass);
    }
    return DiagResult(
      name: name,
      detail: detail,
      status: DiagStatus.fail,
      fix: 'This build targets API 24+. Flutter itself no longer supports '
          'anything below it.',
    );
  }

  // ------------------------------------------------------------ 11. Storage
  Future<DiagResult> _storage() async {
    const name = 'Storage space';
    if (kIsWeb) {
      return const DiagResult(
        name: name,
        detail: 'Not applicable in a browser',
        status: DiagStatus.warn,
        fix: 'Run this on the TV.',
      );
    }

    final dir = await getApplicationSupportDirectory();

    // Dart exposes no free-space API, so ask the platform. `df -k` is present
    // on every Android build.
    try {
      final out = await Process.run('df', ['-k', dir.path]);
      final lines = out.stdout.toString().trim().split('\n');
      if (lines.length >= 2) {
        final cols =
            lines.last.split(RegExp(r'\s+')).where((c) => c.isNotEmpty).toList();
        // Layout varies by ROM; the available column is the 4th from the left
        // on the common busybox/toybox output.
        if (cols.length >= 4) {
          final availKb = int.tryParse(cols[3]) ?? 0;
          final mb = availKb ~/ 1024;
          final detail = '${(mb / 1024).toStringAsFixed(2)}GB free';
          if (mb > 500) {
            return DiagResult(
                name: name, detail: detail, status: DiagStatus.pass);
          }
          return DiagResult(
            name: name,
            detail: detail,
            status: mb > 200 ? DiagStatus.warn : DiagStatus.fail,
            fix: 'Low free space. Image and WebView caches need room; clear '
                'them in Settings → Storage, or uninstall unused apps.',
          );
        }
      }
      return DiagResult(
        name: name,
        detail: 'df output not parseable',
        status: DiagStatus.warn,
        fix: 'Could not read free space on this ROM. Check Settings → Storage '
            'on the TV itself.',
      );
    } catch (e) {
      return const DiagResult(
        name: name,
        detail: 'df unavailable',
        status: DiagStatus.warn,
        fix: 'This ROM does not allow running df.',
      );
    }
  }

  // ----------------------------------------------- 12. Hardware acceleration
  /// A proxy, and worth naming as one: there is no API that reports whether the
  /// WebView is GPU-composited. What this measures is whether a WebView can be
  /// created, configured and paint a page at all, and how long that takes.
  /// A software-rendered WebView is dramatically slower to first paint, so the
  /// timing is the signal.
  Future<DiagResult> _hardwareAcceleration() async {
    const name = 'Hardware acceleration';
    if (kIsWeb) {
      return const DiagResult(
        name: name,
        detail: 'Not applicable in a browser',
        status: DiagStatus.warn,
        fix: 'Run this on the TV.',
      );
    }

    final sw = Stopwatch()..start();
    final c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF000000));
    await c.loadRequest(Uri.parse(
      'data:text/html,<html><body style="background:%23000"></body></html>',
    ));
    await c.runJavaScriptReturningResult('1+1');
    sw.stop();

    final ms = sw.elapsedMilliseconds;
    final detail = 'WebView created and painted in ${ms}ms';
    if (ms < 1500) {
      return DiagResult(name: name, detail: detail, status: DiagStatus.pass);
    }
    return DiagResult(
      name: name,
      detail: detail,
      status: DiagStatus.warn,
      fix: 'Slow WebView startup often means software rendering. Confirm '
          'android:hardwareAccelerated="true" is set (it is in this build) '
          'and that the TV has no system-wide GPU rendering override in '
          'Developer options.',
    );
  }
}

/// Plain-text report for the clipboard.
String buildReport(List<DiagResult> results) {
  final b = StringBuffer()
    ..writeln('OBSIDIAN DIAGNOSTICS')
    ..writeln(DateTime.now().toIso8601String())
    ..writeln('=' * 46)
    ..writeln();

  for (final r in results) {
    if (r.status == DiagStatus.pending || r.status == DiagStatus.running) {
      continue;
    }
    final tag = switch (r.status) {
      DiagStatus.pass => 'PASS',
      DiagStatus.warn => 'WARN',
      DiagStatus.fail => 'FAIL',
      _ => '....',
    };
    b.writeln('[$tag] ${r.name}');
    b.writeln('       ${r.detail}');
    if (r.fix != null) {
      b.writeln('       FIX: ${r.fix!.replaceAll('\n', ' ')}');
    }
    b.writeln();
  }

  final pass = results.where((r) => r.status == DiagStatus.pass).length;
  final warn = results.where((r) => r.status == DiagStatus.warn).length;
  final fail = results.where((r) => r.status == DiagStatus.fail).length;

  b
    ..writeln('=' * 46)
    ..writeln('$pass passed · $warn warnings · $fail failed');
  return b.toString();
}

