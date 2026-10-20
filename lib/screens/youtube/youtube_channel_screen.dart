import 'package:cached_network_image/cached_network_image.dart';
import 'package:cached_network_image_platform_interface/cached_network_image_platform_interface.dart'
    show ImageRenderMethodForWeb;
import '../../widgets/web_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

import '../../constants/yt_theme.dart';
import '../../models/yt_video.dart';
import '../../services/yt_repository.dart';
import '../../widgets/youtube/yt_chrome.dart';
import 'youtube_home_screen.dart';
import 'youtube_player_screen.dart';

class YoutubeChannelScreen extends StatefulWidget {
  final String channelId;
  final String fallbackName;

  const YoutubeChannelScreen({
    super.key,
    required this.channelId,
    this.fallbackName = '',
  });

  @override
  State<YoutubeChannelScreen> createState() => _YoutubeChannelScreenState();
}

class _YoutubeChannelScreenState extends State<YoutubeChannelScreen> {
  late Future<YtChannel> _future;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    _future = YtRepository.instance.channel(widget.channelId);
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
              title: widget.fallbackName,
            ),
            Expanded(
              child: FutureBuilder<YtChannel>(
                future: _future,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const _ChannelSkeleton();
                  }
                  if (snap.hasError) {
                    return YtErrorState(
                      message: '${snap.error}\n\n'
                          'Channel pages come from Piped only, so this fails '
                          'when no instance is reachable.',
                      onRetry: () => setState(_load),
                    );
                  }
                  return _content(snap.data!);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content(YtChannel ch) {
    final s = ytScale(MediaQuery.sizeOf(context).width);

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (ch.bannerUrl.isNotEmpty)
          SizedBox(
            height: 180 * s,
            width: double.infinity,
            child: kIsWeb
                ? webImage(ch.bannerUrl,
                    error: const ColoredBox(color: YtColors.skeletonBase))
                : CachedNetworkImage(
              imageRenderMethodForWeb: ImageRenderMethodForWeb.HttpGet,
              imageUrl: ch.bannerUrl,
              fit: BoxFit.cover,
              memCacheWidth: 1280,
              placeholder: (_, __) =>
                  const ColoredBox(color: YtColors.skeletonBase),
              errorWidget: (_, __, ___) =>
                  const ColoredBox(color: YtColors.skeletonBase),
            ),
          ),
        Padding(
          padding: EdgeInsets.fromLTRB(16 * s, 16 * s, 16 * s, 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _avatar(ch, s),
              SizedBox(width: 16 * s),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ch.name.isEmpty ? widget.fallbackName : ch.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: YtText.heading(s, size: 20, weight: 700),
                    ),
                    if (ch.subscriberCount.isNotEmpty)
                      Text(ch.subscriberCount,
                          style: YtText.meta(s).copyWith(fontSize: 14 * s)),
                  ],
                ),
              ),
              // Decorative per spec — there is no account to subscribe with,
              // so it is styled as disabled rather than pretending to work.
              _subscribeButton(s),
            ],
          ),
        ),
        SizedBox(height: 16 * s),
        YtFilterChipRow(
          options: const ['Videos', 'About'],
          selected: _tab == 0 ? 'Videos' : 'About',
          onSelected: (v) => setState(() => _tab = v == 'Videos' ? 0 : 1),
        ),
      ],
    );

    if (_tab == 1) {
      return SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            header,
            Padding(
              padding: EdgeInsets.all(16 * s),
              child: Text(
                ch.description.isEmpty
                    ? 'This channel has no description.'
                    : ch.description,
                style: YtText.body(s, size: 14),
              ),
            ),
          ],
        ),
      );
    }

    if (ch.videos.isEmpty) {
      return SingleChildScrollView(
        child: Column(children: [
          header,
          Padding(
            padding: EdgeInsets.all(32 * s),
            child: Text('No videos returned for this channel.',
                style: YtText.body(s)),
          ),
        ]),
      );
    }

    return YtVideoGrid(
      videos: ch.videos,
      header: header,
      onSelect: (v) => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => YoutubePlayerScreen(video: v)),
      ),
    );
  }

  Widget _avatar(YtChannel ch, double s) {
    final size = 72.0 * s;
    if (ch.avatarUrl.isEmpty) {
      return Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration:
            const BoxDecoration(color: Color(0xFF303030), shape: BoxShape.circle),
        child: Text(
          (ch.name.isEmpty ? widget.fallbackName : ch.name).isEmpty
              ? '?'
              : (ch.name.isEmpty ? widget.fallbackName : ch.name)
                  .characters
                  .first
                  .toUpperCase(),
          style: YtText.heading(s, size: 26, weight: 500),
        ),
      );
    }
    return ClipOval(
      child: kIsWeb
          ? webImage(ch.avatarUrl,
              width: size,
              height: size,
              error: const ColoredBox(color: YtColors.skeletonBase))
          : CachedNetworkImage(
        imageRenderMethodForWeb: ImageRenderMethodForWeb.HttpGet,
        imageUrl: ch.avatarUrl,
        width: size,
        height: size,
        fit: BoxFit.cover,
        memCacheWidth: 200,
        placeholder: (_, __) => const ColoredBox(color: YtColors.skeletonBase),
        errorWidget: (_, __, ___) =>
            const ColoredBox(color: YtColors.skeletonBase),
      ),
    );
  }

  Widget _subscribeButton(double s) => Container(
        padding: EdgeInsets.symmetric(horizontal: 16 * s, vertical: 8 * s),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: YtColors.chipBorder),
        ),
        child: Text('Subscribe', style: YtText.meta(s)),
      );
}

class _ChannelSkeleton extends StatelessWidget {
  const _ChannelSkeleton();

  @override
  Widget build(BuildContext context) {
    final s = ytScale(MediaQuery.sizeOf(context).width);
    return Shimmer.fromColors(
      baseColor: YtColors.skeletonBase,
      highlightColor: YtColors.skeletonHighlight,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(height: 180 * s, color: YtColors.skeletonBase),
          Padding(
            padding: EdgeInsets.all(16 * s),
            child: Row(children: [
              Container(
                width: 72 * s,
                height: 72 * s,
                decoration: const BoxDecoration(
                    color: YtColors.skeletonBase, shape: BoxShape.circle),
              ),
              SizedBox(width: 16 * s),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(height: 18 * s, width: 200 * s, color: YtColors.skeletonBase),
                    SizedBox(height: 8 * s),
                    Container(height: 12 * s, width: 130 * s, color: YtColors.skeletonBase),
                  ],
                ),
              ),
            ]),
          ),
          const Expanded(child: YtCardSkeleton(count: 4)),
        ],
      ),
    );
  }
}
