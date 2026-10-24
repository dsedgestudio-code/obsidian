import 'package:flutter/material.dart';

import '../../constants/yt_theme.dart';
import '../../models/yt_video.dart';
import '../../services/yt_repository.dart';
import '../../widgets/youtube/yt_chrome.dart';
import '../../widgets/youtube/yt_video_card.dart';
import 'youtube_channel_screen.dart';
import 'youtube_player_screen.dart';
import 'youtube_search_screen.dart';
import '../../services/friendly_error.dart';

class YoutubeHomeScreen extends StatefulWidget {
  const YoutubeHomeScreen({super.key});

  @override
  State<YoutubeHomeScreen> createState() => _YoutubeHomeScreenState();
}

class _YoutubeHomeScreenState extends State<YoutubeHomeScreen> {
  static const _filters = [
    'All', 'Videos', 'Music', 'Gaming', 'News', 'Sports', 'Technology',
  ];

  String _filter = 'All';
  late Future<List<YtVideo>> _future;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = YtRepository.instance.trending();
  }

  /// "All" is the unfiltered trending feed; every other chip is a search, which
  /// is how the real app behaves and avoids inventing a category taxonomy that
  /// neither backend actually exposes.
  void _selectFilter(String f) {
    setState(() {
      _filter = f;
      _future = f == 'All'
          ? YtRepository.instance.trending()
          : YtRepository.instance.search(f);
    });
  }

  void _open(YtVideo v) => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => YoutubePlayerScreen(video: v)),
      );

  void _openChannel(YtVideo v) {
    if (v.channelId.isEmpty) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => YoutubeChannelScreen(
        channelId: v.channelId,
        fallbackName: v.channelName,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: YtColors.background,
      body: SafeArea(
        child: Column(
          children: [
            YtTopBar(
              onBack: () => Navigator.of(context).pop(),
              onSearch: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const YoutubeSearchScreen()),
              ),
            ),
            YtFilterChipRow(
              options: _filters,
              selected: _filter,
              onSelected: _selectFilter,
            ),
            Expanded(
              child: FutureBuilder<List<YtVideo>>(
                future: _future,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const YtCardSkeleton();
                  }
                  if (snap.hasError) {
                    return YtErrorState(
                      message: friendlyError(snap.error),
                      onRetry: () => setState(_load),
                    );
                  }
                  final items = snap.data ?? const <YtVideo>[];
                  if (items.isEmpty) {
                    return YtErrorState(
                      message: 'Both backends returned nothing for this feed.',
                      onRetry: () => setState(_load),
                    );
                  }
                  return YtVideoGrid(
                    videos: items,
                    onSelect: _open,
                    onChannel: _openChannel,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shared grid used by home, search and the channel screen so a card looks
/// identical everywhere, per spec.
class YtVideoGrid extends StatelessWidget {
  final List<YtVideo> videos;
  final void Function(YtVideo) onSelect;
  final void Function(YtVideo)? onChannel;
  final Widget? header;

  const YtVideoGrid({
    super.key,
    required this.videos,
    required this.onSelect,
    this.onChannel,
    this.header,
  });

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final s = ytScale(w);

    return CustomScrollView(
      slivers: [
        if (header != null) SliverToBoxAdapter(child: header!),
        SliverPadding(
          padding: EdgeInsets.all(16 * s),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: ytGridColumns(w),
              crossAxisSpacing: 16 * s,
              mainAxisSpacing: 22 * s,
              childAspectRatio: 16 / 12.6,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, i) => YtVideoCard(
                video: videos[i],
                autofocus: i == 0,
                onSelect: () => onSelect(videos[i]),
                onChannel:
                    onChannel == null ? null : () => onChannel!(videos[i]),
              ),
              childCount: videos.length,
            ),
          ),
        ),
      ],
    );
  }
}
