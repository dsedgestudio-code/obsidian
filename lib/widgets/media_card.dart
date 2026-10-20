import 'package:cached_network_image/cached_network_image.dart';
import 'package:cached_network_image_platform_interface/cached_network_image_platform_interface.dart'
    show ImageRenderMethodForWeb;
import 'package:flutter/material.dart';

import '../constants/api_constants.dart';
import '../constants/app_colors.dart';
import '../constants/app_theme.dart';
import '../constants/layout.dart';
import 'focus_reveal.dart';
import '../models/media_item.dart';

// Sizes now come from Layout so the app scales from a dev browser window to a
// 1080p panel. The old 130x195 constants are the compact-breakpoint values.

/// A poster card. Fixed 130x195 poster box with the title beneath, so nothing
/// reflows when the image lands — a grid that jumps as posters load reads as
/// broken no matter how good the animation is.
class MediaCard extends StatefulWidget {
  final MediaItem item;
  final VoidCallback onSelect;

  /// Something must hold focus before a D-pad press does anything at all.
  /// The first card of the first row claims it.
  final bool autofocus;

  const MediaCard({
    super.key,
    required this.item,
    required this.onSelect,
    this.autofocus = false,
  });

  @override
  State<MediaCard> createState() => _MediaCardState();
}

class _MediaCardState extends State<MediaCard> with FocusReveal<MediaCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    return SizedBox(
      width: Layout.cardWidth(w),
      height: Layout.cardHeight(w),
      child: FocusableActionDetector(
        autofocus: widget.autofocus,
        // Hover must NOT reveal. A mouse moving across the grid would scroll
        // the view out from under the pointer; only the remote should steer.
        onFocusChange: revealOnFocus,
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        onShowHoverHighlight: (v) => setState(() => _focused = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => widget.onSelect(),
          ),
        },
        child: GestureDetector(
          onTap: widget.onSelect,
          child: AnimatedScale(
            // Snappy on purpose. A remote moves fast and the animation must not
            // lag behind the input.
            scale: _focused ? 1.08 : 1.0,
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOut,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _poster(),
                const SizedBox(height: 6),
                Expanded(
                  child: Text(
                    widget.item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.body(
                      size: 11,
                      height: 1.25,
                      color: _focused
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _poster() {
    final w = MediaQuery.sizeOf(context).width;
    return Container(
      width: Layout.cardWidth(w),
      height: Layout.posterHeight(w),
      decoration: BoxDecoration(
        color: AppColors.shimmerBase,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: _focused ? AppColors.white : Colors.transparent,
          width: 2,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (widget.item.posterPath != null)
            CachedNetworkImage(
              imageRenderMethodForWeb: ImageRenderMethodForWeb.HttpGet,
              imageUrl: posterUrl(widget.item.posterPath)!,
              fit: BoxFit.cover,
              // Cap the DECODE, not just the download. Without this every poster
              // is decoded at full source resolution into RAM we do not have.
              //
              // The multiplier is the REAL pixel ratio, not a hardcoded 2. This
              // panel reports 1.5, so decoding at 2x was pushing 78% more
              // pixels than the screen can show — 743KB per poster instead of
              // 418KB, against a 40MB image cache. Posters are the densest
              // thing on screen, so this is where that budget actually goes.
              memCacheWidth:
                  (Layout.cardWidth(w) * MediaQuery.devicePixelRatioOf(context))
                      .round(),
              fadeInDuration: const Duration(milliseconds: 200),
              placeholder: (_, __) => const ColoredBox(color: AppColors.shimmerBase),
              errorWidget: (_, __, ___) => const Icon(
                Icons.movie_outlined,
                color: AppColors.textSecondary,
                size: 28,
              ),
            ),
          if (widget.item.rating > 0)
            Positioned(top: 4, right: 4, child: _ratingBadge()),
        ],
      ),
    );
  }

  Widget _ratingBadge() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.black.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        widget.item.rating.toStringAsFixed(1),
        style: AppText.body(
          size: 9,
          weight: 600,
          color: AppColors.white,
        ),
      ),
    );
  }
}
