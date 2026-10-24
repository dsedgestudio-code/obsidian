import 'dart:async';
import '../../widgets/web_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cached_network_image_platform_interface/cached_network_image_platform_interface.dart'
    show ImageRenderMethodForWeb;
import 'package:flutter/material.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_theme.dart';
import '../../services/archive_service.dart';
import '../../widgets/skeleton.dart';
import 'obsidian_player.dart';
import '../../services/friendly_error.dart';

const Color kArchiveGold = Color(0xFFE0A32E);

/// Free films from the Internet Archive, played in Obsidian's own player.
class ArchiveScreen extends StatefulWidget {
  const ArchiveScreen({super.key});

  @override
  State<ArchiveScreen> createState() => _ArchiveScreenState();
}

class _ArchiveScreenState extends State<ArchiveScreen> {
  final _controller = TextEditingController();
  Timer? _debounce;
  ArchiveShelf _shelf = ArchiveShelf.noir;
  Future<List<ArchiveFilm>>? _search;
  List<ArchiveFilm> _local = const [];

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    final q = value.trim();
    if (q.isEmpty) {
      setState(() {
        _search = null;
        _local = const [];
      });
      return;
    }
    // Instant pass over every shelf already browsed.
    setState(() {
      _local = ArchiveService.instance.index
          .search(q, limit: 40)
          .map((h) => h.value)
          .toList();
    });
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      setState(() => _search = ArchiveService.instance.search(q));
    });
  }

  /// Same rule as the Movies search: local hits cover the wait, then the real
  /// results lead once they arrive. Pinning cached rows above a live query is
  /// what made unrelated titles outrank the actual search.
  static List<ArchiveFilm> _merge(
    List<ArchiveFilm> local,
    List<ArchiveFilm> remote, {
    required bool remoteLoading,
  }) {
    final seen = <String>{};
    final out = <ArchiveFilm>[];
    for (final list in (remoteLoading ? [local, remote] : [remote, local])) {
      for (final f in list) {
        if (seen.add(f.identifier)) out.add(f);
      }
    }
    return out;
  }

  /// Resolving the stream is one /metadata call, so it happens on select rather
  /// than for every card in the grid.
  Future<void> _play(ArchiveFilm film) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          const Center(child: CircularProgressIndicator(color: kArchiveGold)),
    );
    try {
      final url = await ArchiveService.instance.streamUrl(film.identifier);
      if (!mounted) return;
      Navigator.of(context).pop();
      if (url == null) {
        _toast('No playable MP4 in this item.');
        return;
      }
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ObsidianPlayer(
          url: url,
          title: film.title,
          subtitle: film.year == null ? '' : 'Internet Archive · ${film.year}',
        ),
      ));
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop();
      _toast(friendlyError(e));
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      backgroundColor: AppColors.surface65,
      content:
          Text(message, style: AppText.body(size: 12, color: AppColors.white)),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final future =
        _search ?? ArchiveService.instance.shelf(_shelf);

    return Scaffold(
      backgroundColor: AppColors.black,
      body: SafeArea(
        child: Column(
          children: [
            _header(),
            if (_search == null) _shelfChips(),
            Expanded(
              child: FutureBuilder<List<ArchiveFilm>>(
                future: future,
                builder: (context, snap) {
                  final loading =
                      snap.connectionState != ConnectionState.done;
                  final remote = snap.data ?? const <ArchiveFilm>[];
                  // Local trigram hits render while the archive query is still
                  // in flight, so the grid is never blank while typing.
                  final merged = _merge(_local, remote, remoteLoading: loading);

                  if (merged.isEmpty) {
                    if (loading) return const GridSkeleton(aspectRatio: 0.72);
                    if (snap.hasError) return _message(friendlyError(snap.error));
                    return _message('Nothing found.');
                  }
                  return _grid(merged);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header() => Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 20, 8),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.arrow_back, color: AppColors.white),
              onPressed: () => Navigator.of(context).pop(),
            ),
            const Icon(Icons.auto_stories_rounded,
                color: kArchiveGold, size: 22),
            const SizedBox(width: 8),
            Text('Free Films',
                style:
                    AppText.heading(size: 17, weight: 600, letterSpacing: 1)),
            const SizedBox(width: 18),
            Expanded(
              child: SizedBox(
                height: 38,
                child: TextField(
                  controller: _controller,
                  onChanged: _onChanged,
                  style: AppText.body(size: 13, color: AppColors.white),
                  cursorColor: kArchiveGold,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Search the archive',
                    hintStyle: AppText.body(size: 13),
                    prefixIcon: const Icon(Icons.search,
                        size: 18, color: AppColors.textSecondary),
                    filled: true,
                    fillColor: AppColors.white.withValues(alpha: 0.07),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(19),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(19),
                      borderSide:
                          const BorderSide(color: kArchiveGold, width: 1.5),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );

  Widget _shelfChips() => SizedBox(
        height: 34,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          children: [
            for (final s in ArchiveShelf.values)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: GestureDetector(
                  onTap: () => setState(() => _shelf = s),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: s == _shelf
                          ? kArchiveGold
                          : AppColors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      s.label,
                      style: AppText.body(
                        size: 11,
                        weight: s == _shelf ? 700 : 500,
                        color: s == _shelf
                            ? AppColors.black
                            : AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );

  Widget _grid(List<ArchiveFilm> items) {
    return LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth > 900
          ? 5
          : constraints.maxWidth > 620
              ? 4
              : 3;
      return GridView.builder(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          childAspectRatio: 0.72,
          crossAxisSpacing: 12,
          mainAxisSpacing: 16,
        ),
        itemCount: items.length,
        itemBuilder: (context, i) =>
            _FilmCard(film: items[i], onSelect: () => _play(items[i])),
      );
    });
  }

  Widget _message(String text) => Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Text(text,
              textAlign: TextAlign.center,
              style: AppText.body(size: 13, height: 1.6)),
        ),
      );
}

class _FilmCard extends StatefulWidget {
  final ArchiveFilm film;
  final VoidCallback onSelect;

  const _FilmCard({required this.film, required this.onSelect});

  @override
  State<_FilmCard> createState() => _FilmCardState();
}

class _FilmCardState extends State<_FilmCard> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return FocusableActionDetector(
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      onShowHoverHighlight: (v) => setState(() => _focused = v),
      actions: {
        ActivateIntent:
            CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onSelect()),
      },
      child: GestureDetector(
        onTap: widget.onSelect,
        child: AnimatedScale(
          scale: _focused ? 1.06 : 1.0,
          duration: const Duration(milliseconds: 150),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: AppColors.shimmerBase,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: _focused ? kArchiveGold : Colors.transparent,
                      width: 2,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: kIsWeb
                      ? webImage(widget.film.thumbnail,
                          error: const Icon(Icons.movie_outlined,
                              color: AppColors.textSecondary))
                      : CachedNetworkImage(
                    imageRenderMethodForWeb: ImageRenderMethodForWeb.HttpGet,
                    imageUrl: widget.film.thumbnail,
                    fit: BoxFit.cover,
                    memCacheWidth: 320,
                    placeholder: (_, __) =>
                        const ColoredBox(color: AppColors.shimmerBase),
                    errorWidget: (_, __, ___) => const Icon(
                        Icons.movie_outlined,
                        color: AppColors.textSecondary),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                widget.film.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.body(
                    size: 10.5, height: 1.3, color: AppColors.white),
              ),
              if (widget.film.year != null)
                Text(widget.film.year!, style: AppText.body(size: 9)),
            ],
          ),
        ),
      ),
    );
  }
}

