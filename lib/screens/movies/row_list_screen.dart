import 'package:flutter/material.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_theme.dart';
import '../../models/media_item.dart';
import '../../services/tmdb_service.dart';
import '../../widgets/content_row.dart';
import '../../widgets/hero_banner.dart';
import '../../web/title_links.dart';
import 'detail_screen.dart';
import 'genre_screen.dart';
import '../../services/friendly_error.dart';

/// Home, Series and Movies are the same screen with different row lists and a
/// hero on one of them. Three near-identical files would be the same file three
/// times; the spec's separate screens are these three [RowSpec] lists.
class RowListScreen extends StatelessWidget {
  final List<RowSpec> rows;
  final RowSpec? heroSource;

  /// Sits under the hero (or at the top without one). Home's genre chips.
  final Widget? header;

  const RowListScreen({
    super.key,
    required this.rows,
    this.heroSource,
    this.header,
  });

  @override
  Widget build(BuildContext context) {
    // Rows fetch when they are BUILT, and cacheExtent decides how far ahead of
    // the viewport the builder builds. ~2 rows of lookahead is what stops the
    // user ever seeing shimmer while scrolling. Lower this and shimmer comes
    // back; that is the failure mode to watch for on the TV.
    const lookahead = 520.0;

    return ListView.builder(
      cacheExtent: lookahead,
      padding: const EdgeInsets.only(bottom: 24),
      itemCount:
          rows.length + (heroSource != null ? 1 : 0) + (header != null ? 1 : 0),
      itemBuilder: (context, i) {
        if (heroSource != null) {
          if (i == 0) return _Hero(spec: heroSource!);
          i -= 1;
        }
        if (header != null) {
          if (i == 0) return header!;
          i -= 1;
        }
        return ContentRow(
          spec: rows[i],
          // With a hero on screen the hero's Play button already claims focus,
          // so the first row must not fight it for the same first frame.
          autofocusFirst: i == 0 && heroSource == null,
          onSelect: (item) => _openDetail(context, item),
          onSeeAll: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) =>
                  GenreScreen(title: rows[i].label, tabs: [rows[i]]),
            ),
          ),
        );
      },
    );
  }
}

void _openDetail(BuildContext context, MediaItem item) {
  Navigator.of(context).push(
    PageRouteBuilder(
      settings: RouteSettings(name: TitleLinks.path(item.mediaType, item.id)),
      transitionDuration: const Duration(milliseconds: 300),
      reverseTransitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (_, __, ___) => DetailScreen(item: item),
      transitionsBuilder: (_, anim, __, child) => SlideTransition(
        position: Tween(
          begin: const Offset(1, 0),
          end: Offset.zero,
        ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
        child: child,
      ),
    ),
  );
}

/// The hero shares row 1's fetch rather than making its own.
///
/// Both ask TmdbService for the same path in the same frame; the service's
/// in-flight map collapses that into a single request. So the hero costs zero
/// calls of its own, and it is populated on the first frame the user sees.
class _Hero extends StatefulWidget {
  final RowSpec spec;
  const _Hero({required this.spec});

  @override
  State<_Hero> createState() => _HeroState();
}

class _HeroState extends State<_Hero> {
  late final Future<List<MediaItem>> _future;

  @override
  void initState() {
    super.initState();
    _future = TmdbService.instance.list(
      widget.spec.path,
      fallbackType: widget.spec.fallbackType,
    );
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height * 0.40;
    return FutureBuilder<List<MediaItem>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return SizedBox(
            height: height,
            child: const ColoredBox(color: AppColors.shimmerBase),
          );
        }
        if (snap.hasError) {
          return SizedBox(
            height: height,
            child: _HeroError(error: friendlyError(snap.error)),
          );
        }
        return HeroBanner(
          items: snap.data ?? const [],
          onPlay: (item) => _openDetail(context, item),
          onDetails: (item) => _openDetail(context, item),
        );
      },
    );
  }
}

class _HeroError extends StatelessWidget {
  final String error;
  const _HeroError({required this.error});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.shimmerBase,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.wifi_off_rounded,
                color: AppColors.textSecondary,
                size: 30,
              ),
              const SizedBox(height: 10),
              Text(
                error,
                textAlign: TextAlign.center,
                style: AppText.body(size: 12, height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
