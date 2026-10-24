/// What a person sees when something failed: plain words, never a web
/// address or an exception's name.
///
/// The app's own exceptions (TmdbException and the like) already carry
/// messages written for people, and pass through with any address removed.
/// A failure underneath them, from the network layer, reads like
/// "ClientException: Failed to fetch, uri=https://…", which explains nothing
/// and shows the request it was making; that becomes one sentence.
String friendlyError(Object? error) {
  final text = '$error';
  if (_offline.hasMatch(text)) {
    return 'No internet connection. Check your connection and try again.';
  }
  if (_written.hasMatch(error.runtimeType.toString())) {
    final clean = text.replaceAll(_address, '').trim();
    if (clean.isNotEmpty) return clean;
  }
  return 'Something went wrong. Please try again.';
}

/// How a lost connection shows up: the http package on Android and in a
/// browser, dart:io underneath it, and timeouts.
final _offline = RegExp(
  r'SocketException|ClientException|Failed host lookup|Failed to fetch|'
  r'XMLHttpRequest|Connection (refused|reset|closed|failed)|'
  r'Network is unreachable|TimeoutException|HandshakeException',
);

/// The app's own exception types, whose messages are written for people.
final _written = RegExp(
  r'^(Tmdb|Archive|Innertube|Piped|YoutubeData)Exception$',
);

final _address = RegExp(r'\s*https?://\S+');
