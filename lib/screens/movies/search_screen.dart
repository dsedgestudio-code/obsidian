import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cached_network_image_platform_interface/cached_network_image_platform_interface.dart'
    show ImageRenderMethodForWeb;
import 'package:flutter/material.dart';
import '../../widgets/tappable.dart';

import '../../constants/api_constants.dart';
import '../../constants/app_colors.dart';
import '../../constants/app_theme.dart';
import '../../constants/layout.dart';
import '../../constants/catalog.dart';
import '../../models/media_item.dart';
import '../../services/tmdb_service.dart';
import '../../widgets/skeleton.dart';
import 'detail_screen.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _controller = TextEditingController();
  Timer? _debounce;
  Future<List<MediaItem>>? _results;
  List<MediaItem> _local = const [];
  String _query = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  /// Two-stage search.
  ///
  /// Stage 1 is synchronous: the trigram index over everything already browsed
  /// answers on the keystroke itself, so the grid is never empty while you type
  /// and typos still match. Stage 2 is the network, 500ms later, merged in
  /// underneath the local hits.
  void _onChanged(String value) {
    final q = value.trim();
    setState(() {
      _query = q;
      _local = q.isEmpty
          ? const []
          : TmdbService.instance.index
              .search(q, limit: 24)
              .map((h) => h.value)
              .toList();
      if (q.isEmpty) _results = null;
    });

    _debounce?.cancel();
    if (q.isEmpty) return;
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      setState(() => _results = TmdbService.instance.search(q));
    });
  }

  void _runNow(String value) {
    _controller.text = value;
    _debounce?.cancel();
    setState(() {
      _query = value;
      _local = TmdbService.instance.index
          .search(value, limit: 24)
          .map((h) => h.value)
          .toList();
      _results = TmdbService.instance.search(value);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: TextField(
            controller: _controller,
            autofocus: true,
            onChanged: _onChanged,
            onSubmitted: _runNow,
            style: AppText.body(size: 14, color: AppColors.white),
            cursorColor: AppColors.red,
            decoration: InputDecoration(
              hintText: 'Search movies and series',
              hintStyle: AppText.body(size: 14),
              prefixIcon: const Icon(Icons.search, color: AppColors.textSecondary),
              filled: true,
              fillColor: AppColors.surface45.withValues(alpha: 0.18),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: AppColors.red, width: 1.5),
              ),
            ),
          ),
        ),
        Expanded(child: _body()),
      ],
    );
  }

  Widget _body() {
    if (_query.isEmpty) return _emptyState();

    // Local hits render immediately; the network future only ever ADDS to them.
    // There is no spinner-over-empty-screen state any more.
    if (_results == null) {
      return _local.isEmpty
          ? _message('Type to search.')
          : _grid(_local, remoteLoading: false);
    }

    return FutureBuilder<List<MediaItem>>(
      future: _results,
      builder: (context, snap) {
        final loading = snap.connectionState != ConnectionState.done;

        if (snap.hasError && _local.isEmpty) return _message('${snap.error}');

        final remote = snap.data ?? const <MediaItem>[];
        final merged = _merge(_local, remote, remoteLoading: loading);

        if (merged.isEmpty) {
          return loading
              ? const GridSkeleton()
              : _message('Nothing found for "$_query".');
        }
        return _grid(merged, remoteLoading: loading);
      },
    );
  }

  /// Local hits fill the gap before the network answers, then step aside.
  ///
  /// They used to be pinned above remote results permanently, which is how
  /// "how to make shampoo" returned Upma recipes: the local corpus is whatever
  /// happens to be cached, so a loose trigram match on a stale row outranked
  /// the actual search. Once real results exist, TMDB's own relevance ordering
  /// leads and local-only extras trail behind it.
  static List<MediaItem> _merge(
    List<MediaItem> local,
    List<MediaItem> remote, {
    required bool remoteLoading,
  }) {
    final seen = <String>{};
    final out = <MediaItem>[];

    // While the request is in flight, local is all there is, so it leads. The
    // moment the network answers, it does.
    final ordered = remoteLoading ? [local, remote] : [remote, local];

    for (final list in ordered) {
      for (final m in list) {
        if (seen.add('${m.mediaType}/${m.id}')) out.add(m);
      }
    }
    return out;
  }

  Widget _grid(List<MediaItem> items, {required bool remoteLoading}) {
    final w = MediaQuery.sizeOf(context).width;
    return Column(
      children: [
        if (remoteLoading)
          const LinearProgressIndicator(
            minHeight: 2,
            color: AppColors.red,
            backgroundColor: Colors.transparent,
          ),
        Expanded(
          child: GridView.builder(
            padding: EdgeInsets.fromLTRB(
                Layout.gutter(w), 8, Layout.gutter(w), 24),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: Layout.gridColumns(w),
              childAspectRatio: 0.52,
              crossAxisSpacing: Layout.rowGap(w),
              mainAxisSpacing: 16,
            ),
            itemCount: items.length,
            itemBuilder: (context, i) => PosterTile(
              item: items[i],
              onSelect: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => DetailScreen(item: items[i])),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _emptyState() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Popular searches',
              style: AppText.heading(size: 15, weight: 600)),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final term in popularSearches)
                GestureDetector(
                  onTap: () => _runNow(term),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.surface45.withValues(alpha: 0.20),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(term, style: AppText.body(size: 12)),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _message(String text) => Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Text(text,
              textAlign: TextAlign.center,
              style: AppText.body(size: 13, height: 1.5)),
        ),
      );
}

/// Grid tile for search and the genre catalogue.
class PosterTile extends StatelessWidget {
  final MediaItem item;
  final VoidCallback onSelect;

  const PosterTile({super.key, required this.item, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Tappable(
      radius: 6,
      onTap: onSelect,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: item.posterPath == null
                  ? const ColoredBox(color: AppColors.shimmerBase)
                  : CachedNetworkImage(
                      imageRenderMethodForWeb: ImageRenderMethodForWeb.HttpGet,
                      imageUrl: posterUrl(item.posterPath)!,
                      fit: BoxFit.cover,
                      width: double.infinity,
                      memCacheWidth: 320,
                      placeholder: (_, __) =>
                          const ColoredBox(color: AppColors.shimmerBase),
                      errorWidget: (_, __, ___) =>
                          const ColoredBox(color: AppColors.shimmerBase),
                    ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            item.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.body(size: 11, color: AppColors.white),
          ),
          Text(
            [
              item.year ?? '—',
              item.isTv ? 'TV' : 'Movie',
              if (item.rating > 0) '★ ${item.rating.toStringAsFixed(1)}',
            ].join('  ·  '),
            style: AppText.body(size: 9),
          ),
        ],
      ),
    );
  }
}
