/// A video, normalised from either backend.
///
/// Piped and Innertube describe the same video in completely different shapes,
/// so both parsers land here and every screen above this line stays unaware of
/// which source answered.
class YtVideo {
  final String videoId;
  final String title;
  final String thumbnailUrl;
  final String channelName;
  final String channelId;
  final String viewCount;
  final String uploadedDate;
  final int durationSeconds;

  const YtVideo({
    required this.videoId,
    required this.title,
    required this.thumbnailUrl,
    required this.channelName,
    required this.channelId,
    required this.viewCount,
    required this.uploadedDate,
    required this.durationSeconds,
  });

  bool get isLive => durationSeconds <= 0;

  /// mm:ss, or h:mm:ss past an hour. Live videos have no duration badge.
  String get durationLabel {
    if (isLive) return 'LIVE';
    final h = durationSeconds ~/ 3600;
    final m = (durationSeconds % 3600) ~/ 60;
    final s = durationSeconds % 60;
    final mm = m.toString().padLeft(h > 0 ? 2 : 1, '0');
    final ss = s.toString().padLeft(2, '0');
    return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
  }

  /// "1.2M views · 3 years ago", with either half omitted when unknown rather
  /// than rendering a dangling separator.
  String get subtitle {
    final parts = [
      if (viewCount.isNotEmpty) viewCount,
      if (uploadedDate.isNotEmpty) uploadedDate,
    ];
    return parts.join('  ·  ');
  }

  /// YouTube reports counts as raw integers and Piped sometimes as strings.
  /// Compact them the way the real app does.
  static String compactViews(Object? raw) {
    if (raw == null) return '';
    if (raw is String) {
      return raw.toLowerCase().contains('view') ? raw : '$raw views';
    }
    if (raw is! num) return '';
    final n = raw.toInt();
    if (n < 0) return '';
    if (n >= 1000000000) return '${(n / 1000000000).toStringAsFixed(1)}B views';
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M views';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}K views';
    return '$n views';
  }

  /// Piped hands back epoch millis; render it the way YouTube does.
  static String relativeFromMillis(Object? millis) {
    if (millis is! num || millis <= 0) return '';
    final then = DateTime.fromMillisecondsSinceEpoch(millis.toInt());
    final d = DateTime.now().difference(then);
    if (d.inDays >= 365) {
      final y = d.inDays ~/ 365;
      return '$y year${y == 1 ? '' : 's'} ago';
    }
    if (d.inDays >= 30) {
      final m = d.inDays ~/ 30;
      return '$m month${m == 1 ? '' : 's'} ago';
    }
    if (d.inDays >= 1) {
      return '${d.inDays} day${d.inDays == 1 ? '' : 's'} ago';
    }
    if (d.inHours >= 1) {
      return '${d.inHours} hour${d.inHours == 1 ? '' : 's'} ago';
    }
    return '${d.inMinutes} minutes ago';
  }

  /// Strips the leading slash form Piped uses: "/watch?v=ID" and "/channel/ID".
  static String idFromPath(Object? path, {required String prefix}) {
    if (path is! String) return '';
    final i = path.indexOf(prefix);
    if (i == -1) return path;
    return path.substring(i + prefix.length).split('&').first;
  }
}

class YtChannel {
  final String channelId;
  final String name;
  final String bannerUrl;
  final String avatarUrl;
  final String subscriberCount;
  final String description;
  final List<YtVideo> videos;

  const YtChannel({
    required this.channelId,
    required this.name,
    required this.bannerUrl,
    required this.avatarUrl,
    required this.subscriberCount,
    required this.description,
    required this.videos,
  });
}

