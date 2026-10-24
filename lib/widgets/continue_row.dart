import 'package:cached_network_image/cached_network_image.dart';
import 'package:cached_network_image_platform_interface/cached_network_image_platform_interface.dart'
    show ImageRenderMethodForWeb;
import 'package:flutter/material.dart';

import '../constants/api_constants.dart';
import '../constants/app_colors.dart';
import '../constants/app_theme.dart';
import '../constants/layout.dart';
import '../screens/movies/detail_screen.dart';
import '../services/watch_history_service.dart';
import 'content_row.dart';
import 'focus_reveal.dart';

/// Continue Watching, at the top of Movies home. Absent until something has
/// been played.
///
/// Cards are landscape, not posters: the row reads as "in progress" at a
/// glance next to the catalogue rows, and the backdrop is a frame from the
/// thing itself rather than its marketing.
class ContinueRow extends StatelessWidget {
  const ContinueRow({super.key});

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final gutter = Layout.gutter(w);
    return ListenableBuilder(
      listenable: WatchHistoryService.instance,
      builder: (context, _) {
        final entries = WatchHistoryService.instance.entries;
        if (entries.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The same chapter mark as every other row.
            Padding(
              padding: EdgeInsets.fromLTRB(
                gutter,
                Layout.sectionGap(w),
                gutter,
                14,
              ),
              child: Row(
                children: [
                  Container(width: 22, height: 2, color: AppColors.red),
                  const SizedBox(width: 14),
                  Text(
                    'Continue Watching',
                    style: AppText.heading(
                      size: Layout.sectionLabel(w),
                      weight: 500,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: _ContinueCard.height(w),
              child: RowArrows(
                builder: (scroll) => ListView.separated(
                  controller: scroll,
                  scrollDirection: Axis.horizontal,
                  clipBehavior: Clip.none,
                  padding: EdgeInsets.symmetric(horizontal: gutter),
                  itemCount: entries.length,
                  separatorBuilder: (_, __) =>
                      SizedBox(width: Layout.rowGap(w)),
                  itemBuilder: (context, i) => _ContinueCard(
                    key: ValueKey(
                      '${entries[i].item.mediaType}/${entries[i].item.id}',
                    ),
                    entry: entries[i],
                    onRemove: () => _remove(context, i, entries[i]),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Removal is immediate, with Undo, rather than behind a confirmation: it
  /// is cheap to put back and a dialog is a stop on the way to watching.
  static void _remove(BuildContext context, int index, WatchEntry entry) {
    final history = WatchHistoryService.instance;
    history.remove(entry);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: const Color(0xFF161616),
          behavior: SnackBarBehavior.floating,
          // A snack bar with an action stays up until closed unless told
          // otherwise; this one should go by itself.
          persist: false,
          duration: const Duration(seconds: 5),
          showCloseIcon: true,
          closeIconColor: AppColors.textSecondary,
          content: Text(
            '${entry.item.title} removed from Continue Watching',
            style: AppText.body(size: 12.5, color: AppColors.white),
          ),
          action: SnackBarAction(
            label: 'UNDO',
            textColor: AppColors.red,
            onPressed: () => history.restore(index, entry),
          ),
        ),
      );
  }
}

class _ContinueCard extends StatefulWidget {
  final WatchEntry entry;
  final VoidCallback onRemove;

  const _ContinueCard({super.key, required this.entry, required this.onRemove});

  static double width(double w) => Layout.cardWidth(w) * 1.62;
  static double imageHeight(double w) => width(w) * 9 / 16;

  /// Image, then a title line and a meta line.
  static double height(double w) => imageHeight(w) + 8 + 44 * Layout.scale(w);

  @override
  State<_ContinueCard> createState() => _ContinueCardState();
}

class _ContinueCardState extends State<_ContinueCard>
    with FocusReveal<_ContinueCard> {
  bool _focused = false;
  bool _hover = false;

  void _open() =>
      Navigator.of(context).push(DetailScreen.route(widget.entry.item));

  /// "S2 · E5" for a series, "FILM" otherwise, then time left where known.
  String get _meta {
    final e = widget.entry;
    final where = e.season != null
        ? 'S${e.season} · E${e.episode ?? 1}'
        : (e.item.isTv ? 'SERIES' : 'FILM');
    final left = e.seconds == null || e.duration == null
        ? null
        : ((e.duration! - e.seconds!) / 60).ceil();
    return left != null && left > 0 ? '$where   ·   $left MIN LEFT' : where;
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final item = widget.entry.item;
    final fraction = widget.entry.fraction;
    final url = backdropUrl(item.backdropPath) ?? posterUrl(item.posterPath);
    final cardW = _ContinueCard.width(w);

    return SizedBox(
      width: cardW,
      child: FocusableActionDetector(
        onFocusChange: revealOnFocus,
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        onShowHoverHighlight: (v) => setState(() => _hover = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) => _open(),
          ),
        },
        child: GestureDetector(
          onTap: _open,
          onLongPress: widget.onRemove,
          child: AnimatedScale(
            scale: _focused || _hover ? 1.05 : 1.0,
            duration: const Duration(milliseconds: 150),
            curve: Curves.easeOut,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: cardW,
                  height: _ContinueCard.imageHeight(w),
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: AppColors.shimmerBase,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  foregroundDecoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: _focused || _hover
                          ? AppColors.white
                          : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (url != null)
                        CachedNetworkImage(
                          imageRenderMethodForWeb:
                              ImageRenderMethodForWeb.HttpGet,
                          imageUrl: url,
                          fit: BoxFit.cover,
                          memCacheWidth:
                              (cardW * MediaQuery.devicePixelRatioOf(context))
                                  .round(),
                          fadeInDuration: const Duration(milliseconds: 200),
                          placeholder: (_, __) =>
                              const ColoredBox(color: AppColors.shimmerBase),
                          errorWidget: (_, __, ___) => const Icon(
                            Icons.movie_outlined,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      // Only where the player reported a real position. A
                      // bar guessed from nothing would be decoration.
                      if (fraction != null)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          height: 3,
                          child: ColoredBox(
                            color: AppColors.white.withValues(alpha: 0.22),
                            child: FractionallySizedBox(
                              alignment: Alignment.centerLeft,
                              widthFactor: fraction,
                              child: const ColoredBox(color: AppColors.red),
                            ),
                          ),
                        ),
                      if (_hover)
                        Positioned(
                          top: 6,
                          right: 6,
                          child: _RemoveButton(onPressed: widget.onRemove),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  item.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body(
                    size: Layout.cardTitle(w),
                    weight: 600,
                    color: _focused || _hover
                        ? AppColors.textPrimary
                        : AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  _meta,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body(
                    size: Layout.meta(w) * 0.82,
                    weight: 700,
                    letterSpacing: 1.6,
                    color: AppColors.red,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shown on mouse hover. Touch removes with a long press instead.
class _RemoveButton extends StatelessWidget {
  final VoidCallback onPressed;
  const _RemoveButton({required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Remove from Continue Watching',
      child: GestureDetector(
        onTap: onPressed,
        child: Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: AppColors.black.withValues(alpha: 0.78),
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.white.withValues(alpha: 0.35)),
          ),
          child: const Icon(
            Icons.close_rounded,
            size: 16,
            color: AppColors.white,
          ),
        ),
      ),
    );
  }
}
