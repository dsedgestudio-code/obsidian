import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:obsidian/services/friendly_error.dart';
import 'package:obsidian/services/tmdb_service.dart';

void main() {
  const offline = 'No internet connection. Check your connection and try again.';

  test('a lost connection is one sentence, with no address', () {
    final e = http.ClientException('Failed to fetch',
        Uri.parse('https://obsidian.example/api/tmdb?path=/trending/all/week'));
    expect(friendlyError(e), offline);
    expect(friendlyError(TimeoutException('slow')), offline);
    expect(friendlyError('SocketException: Failed host lookup: api.themoviedb.org'),
        offline);
  });

  test("the app's own messages pass through, minus any address", () {
    expect(friendlyError(const TmdbException('That title is not on TMDB.')),
        'That title is not on TMDB.');
    expect(
        friendlyError(const TmdbException('Failed at https://x.example/a?b=c')),
        'Failed at');
  });

  test('anything else is a plain apology', () {
    expect(friendlyError(StateError('Bad state: no element')),
        'Something went wrong. Please try again.');
  });
}
