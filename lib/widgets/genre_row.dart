import 'package:cached_network_image/cached_network_image.dart';
import 'package:cached_network_image_platform_interface/cached_network_image_platform_interface.dart'
    show ImageRenderMethodForWeb;
import 'package:flutter/material.dart';

import '../constants/api_constants.dart';
import '../constants/app_colors.dart';
import '../constants/app_theme.dart';
import '../constants/catalog.dart';
import '../constants/layout.dart';
import '../models/media_item.dart';
import '../screens/movies/genre_screen.dart';
import '../services/tmdb_service.dart';
import 'content_row.dart';
import 'focus_reveal.dart';

/// Browse by Genre: a row of picture tiles on Movies home.
///
/// Each tile shows a frame from that genre's most popular title. The art
/// comes from the same request the genre's own screen opens with, so it is
/// fetched once and opening the genre afterwards costs nothing.
class GenreRow extends StatelessWidget {
  const GenreRow({super.key});

  /// (label, first-page path, screen to open).
  static final List<(String, String, GenreScreen)> _genres = [
    for (final (label, movieId, tvId) in browseGenres)
      (
        label,
        '/discover/movie?with_genres=$movieId&sort_by=popularity.desc',
        GenreScreen.genre(label, movieId, tvId),
      ),
    (
      'Anime',
      '/discover/tv?with_genres=16&with_origin_country=JP&sort_by=popularity.desc',
      GenreScreen.anime,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final gutter = Layout.gutter(w);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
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
                'Browse by Genre',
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
          height: _GenreTile.height(w),
          child: RowArrows(
            builder: (scroll) => ListView.separated(
              controller: scroll,
              scrollDirection: Axis.horizontal,
              // A focused tile grows; it must not be cut by the row's edges.
              clipBehavior: Clip.none,
              padding: EdgeInsets.symmetric(horizontal: gutter),
              itemCount: _genres.length,
              separatorBuilder: (_, __) => SizedBox(width: Layout.rowGap(w)),
              itemBuilder: (context, i) {
                final (label, path, screen) = _genres[i];
                return _GenreTile(label: label, path: path, screen: screen);
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _GenreTile extends StatefulWidget {
  final String label;
  final String path;
  final GenreScreen screen;

  const _GenreTile({
    required this.label,
    required this.path,
    required this.screen,
  });

  static double width(double w) => Layout.cardWidth(w) * 1.25;
  static double height(double w) => width(w) * 9 / 16;

  @override
  State<_GenreTile> createState() => _GenreTileState();
}

class _GenreTileState extends State<_GenreTile> with FocusReveal<_GenreTile> {
  /// Artwork already on another tile. The same blockbuster tops Action and
  /// Adventure; the second tile takes its next title instead.
  static final Set<String> _claimed = {};

  late final Future<String?> _art = TmdbService.instance
      .list(widget.path, fallbackType: 'movie')
      .then(_pick, onError: (_) => null);

  bool _on = false;

  String? _pick(List<MediaItem> items) {
    for (final item in items) {
      final b = item.backdropPath;
      if (b != null && _claimed.add(b)) return b;
    }
    return null;
  }

  void _open() => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => widget.screen));

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final tileW = _GenreTile.width(w);

    return FocusableActionDetector(
      onFocusChange: revealOnFocus,
      onShowFocusHighlight: (v) => setState(() => _on = v),
      onShowHoverHighlight: (v) => setState(() => _on = v),
      mouseCursor: SystemMouseCursors.click,
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => _open(),
        ),
      },
      child: GestureDetector(
        onTap: _open,
        child: AnimatedScale(
          scale: _on ? 1.05 : 1.0,
          duration: const Duration(milliseconds: 150),
          curve: Curves.easeOut,
          child: Container(
            width: tileW,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: AppColors.shimmerBase,
              borderRadius: BorderRadius.circular(6),
            ),
            foregroundDecoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: _on
                    ? AppColors.white
                    : AppColors.white.withValues(alpha: 0.08),
                width: _on ? 2 : 1,
              ),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                FutureBuilder<String?>(
                  future: _art,
                  builder: (context, snap) => snap.data == null
                      ? const SizedBox.shrink()
                      : CachedNetworkImage(
                          imageRenderMethodForWeb:
                              ImageRenderMethodForWeb.HttpGet,
                          imageUrl: backdropUrl(snap.data)!,
                          fit: BoxFit.cover,
                          memCacheWidth:
                              (tileW * MediaQuery.devicePixelRatioOf(context))
                                  .round(),
                          fadeInDuration: const Duration(milliseconds: 250),
                          errorWidget: (_, __, ___) => const SizedBox.shrink(),
                        ),
                ),
                // Darkest at the bottom left, where the name sits; lifts a
                // little on focus so the picture comes forward.
                AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomLeft,
                      end: Alignment.topRight,
                      colors: [
                        AppColors.black.withValues(alpha: _on ? 0.78 : 0.9),
                        AppColors.black.withValues(alpha: _on ? 0.15 : 0.45),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: 12,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 150),
                        width: _on ? 28 : 16,
                        height: 2,
                        color: AppColors.red,
                      ),
                      const SizedBox(height: 7),
                      Text(
                        widget.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.heading(
                          size: Layout.sectionLabel(w) * 0.92,
                          weight: 600,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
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
