// Manual live check — NOT part of the default suite (it hits the network).
//   flutter test tool/yt_live_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:obsidian/services/piped_service.dart';
import 'package:obsidian/services/yt_repository.dart';

void main() {
  test('live: trending', () async {
    final t = await YtRepository.instance.trending();
    // ignore: avoid_print
    print('  trending: ${t.length} via ${YtRepository.instance.lastSource}');
    for (final v in t.take(3)) {
      // ignore: avoid_print
      print('   * ${v.title} | ${v.channelName} | ${v.durationLabel}');
    }
    expect(t, isNotEmpty);
  }, timeout: const Timeout(Duration(seconds: 90)));

  test('live: search returns relevant results', () async {
    final r = await YtRepository.instance.search('how to make shampoo');
    // ignore: avoid_print
    print('  search: ${r.length} via ${YtRepository.instance.lastSource}');
    for (final v in r.take(4)) {
      // ignore: avoid_print
      print('   * ${v.title}');
    }
    expect(r, isNotEmpty);
  }, timeout: const Timeout(Duration(seconds: 90)));

  test('live: streams resolve to playable mp4', () async {
    final st = await PipedService.instance.streams('dQw4w9WgXcQ');
    // ignore: avoid_print
    print('  streams: ${st.length} from ${PipedService.instance.currentHost}');
    for (final x in st.take(3)) {
      // ignore: avoid_print
      print('   * ${x.quality} audio=${x.hasAudio}');
    }
    expect(st, isNotEmpty);
    expect(st.every((s) => !s.url.contains('odycdn')), isTrue);
  }, timeout: const Timeout(Duration(seconds: 90)));
}
