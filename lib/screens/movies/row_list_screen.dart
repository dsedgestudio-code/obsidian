import 'package:flutter/material.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_theme.dart';
import '../../models/media_item.dart';
import '../../services/tmdb_service.dart';
import '../../widgets/content_row.dart';
import '../../widgets/hero_banner.dart';
import 'detail_screen.dart';

/// Home, Series and Movies are the same screen with different row lists and a
/// hero on one of them. Three near-identical files would be the same file three
/// times; the spec's separate screens are these three [RowSpec] lists.
class RowListScreen extends StatelessWidget {
  final List<RowSpec> rows;
  final RowSpec? heroSource;

  const RowListScreen({super.key, required this.rows, this.heroSource});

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
      itemCount: rows.length + (heroSource != null ? 1 : 0) + 1,
      itemBuilder: (context, i) {
        if (heroSource != null) {
          if (i == 0) return _Hero(spec: heroSource!);
          i -= 1;
        }
        if (i < rows.length) {
          return ContentRow(
            spec: rows[i],
            onSelect: (item) => _openDetail(context, item),
          );
        }
        return const _ComingSoonRow();
      },
    );
  }
}

void _openDetail(BuildContext context, MediaItem item) {
  Navigator.of(context).push(
    PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 300),
      reverseTransitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (_, __, ___) => DetailScreen(item: item),
      transitionsBuilder: (_, anim, __, child) => SlideTransition(
        position: Tween(begin: const Offset(1, 0), end: Offset.zero)
            .animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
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
    _future = TmdbService.instance
        .list(widget.spec.path, fallbackType: widget.spec.fallbackType);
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
          return SizedBox(height: height, child: _HeroError(error: '${snap.error}'));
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
              const Icon(Icons.wifi_off_rounded,
                  color: AppColors.textSecondary, size: 30),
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

/// Decorative. No API call — these are provider names, not fetched data.
class _ComingSoonRow extends StatelessWidget {
  const _ComingSoonRow();

  static const _names = ['NETFLIX', 'PRIME', 'DISNEY+', 'APPLE TV+', 'HBO'];

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 10),
          child: Text(
            'More OTT Apps Coming Soon',
            style: AppText.heading(size: 17, weight: 600, letterSpacing: 0.3),
          ),
        ),
        SizedBox(
          height: 62,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: _names.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) => Container(
              width: 108,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.surface45.withValues(alpha: 0.20),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                    color: AppColors.white.withValues(alpha: 0.07)),
              ),
              child: Text(
                _names[i],
                style: AppText.body(
                  size: 10,
                  weight: 700,
                  letterSpacing: 1.5,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
