import 'package:cached_network_image/cached_network_image.dart';
import 'package:cached_network_image_platform_interface/cached_network_image_platform_interface.dart'
    show ImageRenderMethodForWeb;
import '../web_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../constants/yt_theme.dart';
import '../../models/yt_video.dart';

/// A YouTube video card: 16:9 thumbnail, duration badge, avatar, title, meta.
///
/// Taking focus starts resolving this video's stream URL in the background.
/// That is the single most important interaction in the section — it is why
/// pressing OK plays instantly instead of showing a spinner.
class YtVideoCard extends StatefulWidget {
  final YtVideo video;
  final VoidCallback onSelect;
  final VoidCallback? onChannel;
  final bool autofocus;

  const YtVideoCard({
    super.key,
    required this.video,
    required this.onSelect,
    this.onChannel,
    this.autofocus = false,
  });

  @override
  State<YtVideoCard> createState() => _YtVideoCardState();
}

class _YtVideoCardState extends State<YtVideoCard> {
  bool _focused = false;

  // Focus used to kick off a stream-URL prefetch here. With playback moved to
  // the embed there is no URL to resolve ahead of time, so focus now only
  // paints the focus ring — one less silent background request per card the
  // user merely scrolls past.
  void _onFocus(bool has) => setState(() => _focused = has);

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final s = ytScale(w);

    return FocusableActionDetector(
      autofocus: widget.autofocus,
      onShowFocusHighlight: _onFocus,
      onShowHoverHighlight: _onFocus,
      actions: {
        ActivateIntent:
            CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onSelect()),
      },
      child: GestureDetector(
        onTap: widget.onSelect,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _thumbnail(s),
            SizedBox(height: 10 * s),
            _meta(s),
          ],
        ),
      ),
    );
  }

  Widget _thumbnail(double s) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Container(
        decoration: BoxDecoration(
          color: YtColors.skeletonBase,
          borderRadius: BorderRadius.circular(8),
          // 2px white border on focus, per spec — the one focus signal used
          // everywhere in this section so it is never ambiguous on a TV.
          border: Border.all(
            color: _focused ? YtColors.focus : Colors.transparent,
            width: 2,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // In the browser, straight from YouTube's image host: Piped's
            // image proxy answers 502 (checked 2026-10-19), and the video id
            // is all the URL needs.
            if (kIsWeb)
              webImage(
                  'https://i.ytimg.com/vi/${widget.video.videoId}/hqdefault.jpg',
                  error: const Icon(Icons.videocam_off_outlined,
                      color: YtColors.textSecondary))
            else if (widget.video.thumbnailUrl.isNotEmpty)
              CachedNetworkImage(
                imageRenderMethodForWeb: ImageRenderMethodForWeb.HttpGet,
                imageUrl: widget.video.thumbnailUrl,
                fit: BoxFit.cover,
                // Cap the decode, not just the download — a grid of full-res
                // thumbnails is the fastest way to exhaust 1GB.
                memCacheWidth: 640,
                fadeInDuration: const Duration(milliseconds: 180),
                placeholder: (_, __) =>
                    const ColoredBox(color: YtColors.skeletonBase),
                errorWidget: (_, __, ___) => const Icon(
                  Icons.videocam_off_outlined,
                  color: YtColors.textSecondary,
                ),
              ),
            Positioned(
              right: 6,
              bottom: 6,
              child: _durationBadge(s),
            ),
          ],
        ),
      ),
    );
  }

  Widget _durationBadge(double s) {
    final live = widget.video.isLive;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 5 * s, vertical: 2.5 * s),
      decoration: BoxDecoration(
        color: live ? YtColors.accent : YtColors.durationBadge,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(widget.video.durationLabel, style: YtText.duration(s)),
    );
  }

  Widget _meta(double s) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _avatar(s),
        SizedBox(width: 12 * s),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.video.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: YtText.title(s),
              ),
              SizedBox(height: 4 * s),
              if (widget.video.channelName.isNotEmpty)
                Text(
                  widget.video.channelName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: YtText.meta(s),
                ),
              if (widget.video.subtitle.isNotEmpty)
                Text(
                  widget.video.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: YtText.meta(s),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// Piped does not return a per-video avatar URL, so this is the channel
  /// initial rather than a broken image request. It still routes to the channel
  /// screen, which is the job the spec gives it.
  Widget _avatar(double s) {
    final initial = widget.video.channelName.isEmpty
        ? '?'
        : widget.video.channelName.characters.first.toUpperCase();
    final size = 32.0 * s;

    return GestureDetector(
      onTap: widget.onChannel,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: Color(0xFF303030),
          shape: BoxShape.circle,
        ),
        child: Text(
          initial,
          style: YtText.title(s).copyWith(fontSize: 14 * s),
        ),
      ),
    );
  }
}
