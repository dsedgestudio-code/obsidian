import 'package:flutter/material.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_theme.dart';
import '../../constants/catalog.dart';
import '../../constants/layout.dart';
import '../../models/media_item.dart';
import '../../services/tmdb_service.dart';
import '../../widgets/content_row.dart';
import '../../widgets/skeleton.dart';
import '../../widgets/top_bar.dart';
import 'detail_screen.dart';
import 'search_screen.dart';

/// The full, paginated catalogue behind a row or a genre chip.
///
/// Each tab is a [RowSpec] — the same thing a row is — so "see all" on any
/// row and a genre chip are one screen. Page 1 reuses the row's own path, so
/// opening it from a row that already loaded costs no call.
class GenreScreen extends StatefulWidget {
  final String title;

  /// One tab per spec; the toggle only shows when there is more than one.
  final List<RowSpec> tabs;

  const GenreScreen({super.key, required this.title, required this.tabs});

  /// A genre chip. TV numbers genres differently, and has no Horror or
  /// Romance at all, so [tvId] can be null.
  factory GenreScreen.genre(String label, int movieId, int? tvId) =>
      GenreScreen(
        title: label,
        tabs: [
          RowSpec(
            'Movies',
            '/discover/movie?with_genres=$movieId&sort_by=popularity.desc',
            fallbackType: 'movie',
          ),
          if (tvId != null)
            RowSpec(
              'TV Shows',
              '/discover/tv?with_genres=$tvId&sort_by=popularity.desc',
              fallbackType: 'tv',
            ),
        ],
      );

  /// Anime as two tabs rather than one merged list: merging two independently
  /// paginated endpoints by popularity is fiddly and buys very little.
  static const anime = GenreScreen(
    title: 'Anime',
    tabs: [
      RowSpec(
        'TV Shows',
        '/discover/tv?with_genres=16&with_origin_country=JP&sort_by=popularity.desc',
        fallbackType: 'tv',
      ),
      RowSpec(
        'Movies',
        '/discover/movie?with_genres=16&with_origin_country=JP&sort_by=popularity.desc',
        fallbackType: 'movie',
      ),
    ],
  );

  @override
  State<GenreScreen> createState() => _GenreScreenState();
}

class _GenreScreenState extends State<GenreScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final spec = widget.tabs[_tab];
    return Scaffold(
      backgroundColor: AppColors.black,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 20, 0),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back, color: AppColors.white),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  Expanded(
                    child: Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.heading(size: 20, weight: 600),
                    ),
                  ),
                ],
              ),
            ),
            if (widget.tabs.length > 1)
              Padding(
                padding: EdgeInsets.fromLTRB(Layout.gutter(w), 6, 0, 10),
                child: Row(
                  children: [
                    for (var i = 0; i < widget.tabs.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ProviderChip(
                          label: widget.tabs[i].label,
                          selected: i == _tab,
                          enabled: true,
                          onSelected: () => setState(() => _tab = i),
                        ),
                      ),
                  ],
                ),
              ),
            // Keyed by path so switching tabs starts that tab's list fresh.
            Expanded(
              child: _Catalog(key: ValueKey(spec.path), spec: spec),
            ),
          ],
        ),
      ),
    );
  }
}

class _Catalog extends StatefulWidget {
  final RowSpec spec;
  const _Catalog({super.key, required this.spec});

  @override
  State<_Catalog> createState() => _CatalogState();
}

class _CatalogState extends State<_Catalog> {
  final List<MediaItem> _items = [];
  final Set<String> _seen = {};
  int _page = 0;
  bool _loading = false;
  bool _done = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadMore();
  }

  /// Page 1 is the bare path — the exact cache key the row used.
  String _pathFor(int page) {
    final p = widget.spec.path;
    if (page == 1) return p;
    return '$p${p.contains('?') ? '&' : '?'}page=$page';
  }

  Future<void> _loadMore() async {
    if (_loading || _done) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final next = _page + 1;
      final items = await TmdbService.instance.list(
        _pathFor(next),
        fallbackType: widget.spec.fallbackType,
      );
      if (!mounted) return;
      setState(() {
        _page = next;
        // Popularity shifts between page requests, so a title can appear on
        // two pages. Drop the repeat rather than show it twice.
        for (final m in items) {
          if (_seen.add('${m.mediaType}/${m.id}')) _items.add(m);
        }
        // ponytail: an all-posterless page reads as the end; use total_pages
        // from the response if that ever cuts a catalogue short.
        _done = items.isEmpty || next >= 500; // TMDB rejects page > 500
      });
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) {
      if (_error != null) return _retry(_error!);
      if (_loading) return const GridSkeleton();
      return Center(
        child: Text('Nothing here.', style: AppText.body(size: 13)),
      );
    }

    final w = MediaQuery.sizeOf(context).width;
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: EdgeInsets.fromLTRB(
            Layout.gutter(w),
            8,
            Layout.gutter(w),
            16,
          ),
          sliver: SliverGrid.builder(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: Layout.gridColumns(w),
              childAspectRatio: 0.52,
              crossAxisSpacing: Layout.rowGap(w),
              mainAxisSpacing: 16,
            ),
            itemCount: _items.length,
            itemBuilder: (context, i) {
              // Reaching the last 4 fetches the next page. Deferred a frame
              // because _loadMore calls setState, which build must not.
              if (i >= _items.length - 4 &&
                  !_loading &&
                  !_done &&
                  _error == null) {
                WidgetsBinding.instance.addPostFrameCallback(
                  (_) => _loadMore(),
                );
              }
              final item = _items[i];
              return PosterTile(
                item: item,
                onSelect: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => DetailScreen(item: item)),
                ),
              );
            },
          ),
        ),
        SliverToBoxAdapter(
          child: _error != null
              ? _retry(_error!)
              : _loading
              ? const Padding(
                  padding: EdgeInsets.all(20),
                  child: Center(
                    child: CircularProgressIndicator(color: AppColors.red),
                  ),
                )
              : const SizedBox(height: 24),
        ),
      ],
    );
  }

  Widget _retry(String message) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppText.body(size: 12.5, height: 1.5),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: _loadMore,
            child: Text(
              'Retry',
              style: AppText.body(size: 13, weight: 700, color: AppColors.red),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Genre chips for Home: every genre, then Anime.
class GenreChipBar extends StatelessWidget {
  const GenreChipBar({super.key});

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    void open(Widget screen) =>
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

    return Padding(
      padding: EdgeInsets.only(top: Layout.sectionGap(w)),
      child: SizedBox(
        height: 30,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: EdgeInsets.symmetric(horizontal: Layout.gutter(w)),
          children: [
            for (final (label, movieId, tvId) in browseGenres)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ProviderChip(
                  label: label,
                  selected: false,
                  enabled: true,
                  onSelected: () =>
                      open(GenreScreen.genre(label, movieId, tvId)),
                ),
              ),
            ProviderChip(
              label: 'Anime',
              selected: false,
              enabled: true,
              onSelected: () => open(GenreScreen.anime),
            ),
          ],
        ),
      ),
    );
  }
}
