import 'package:flutter/material.dart';
import 'tappable.dart';

import '../constants/app_colors.dart';
import '../constants/app_theme.dart';
import '../constants/layout.dart';
import '../models/media_item.dart';
import '../services/tmdb_service.dart';
import 'media_card.dart';
import 'skeleton.dart';
import '../services/friendly_error.dart';

/// Declarative description of one row. The [path] doubles as the cache key, so
/// it must be a constant string per row — that is why these live in row_specs.dart
/// rather than being built inline.
class RowSpec {
  final String label;
  final String path;
  final String? fallbackType;

  const RowSpec(this.label, this.path, {this.fallbackType});
}

/// A row fetches on its first build, and never again.
///
/// It does NOT wait to be visible. The parent ListView.builder carries a
/// cacheExtent of roughly two rows, so the builder constructs rows before they
/// scroll on screen and this fetch fires early. That lookahead is the whole
/// prefetch mechanism — no visibility detector, no scroll listener.
class ContentRow extends StatefulWidget {
  final RowSpec spec;
  final void Function(MediaItem) onSelect;

  /// True for the first row on screen. Its first card takes initial focus, so
  /// the very first press of the D-pad has somewhere to go.
  final bool autofocusFirst;

  /// Tapping the header opens the full catalogue. Null = plain header.
  final VoidCallback? onSeeAll;

  const ContentRow({
    super.key,
    required this.spec,
    required this.onSelect,
    this.autofocusFirst = false,
    this.onSeeAll,
  });

  @override
  State<ContentRow> createState() => _ContentRowState();
}

class _ContentRowState extends State<ContentRow> {
  late final Future<List<MediaItem>> _future;

  @override
  void initState() {
    super.initState();
    // Fires once for the life of this widget. The service caches by path, so
    // even a rebuilt row hits the map rather than the network.
    _future = TmdbService.instance.list(
      widget.spec.path,
      fallbackType: widget.spec.fallbackType,
    );
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final gutter = Layout.gutter(w);
    final gap = Layout.rowGap(w);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // A row header is a chapter mark, not a caption. Playfair at real size
        // with a red rule leading into it — the same device the launcher and
        // splash use, so the whole app speaks one language.
        Tappable(
          onTap: widget.onSeeAll,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              gutter,
              Layout.sectionGap(w),
              gutter,
              14,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(width: 22, height: 2, color: AppColors.red),
                const SizedBox(width: 14),
                Flexible(
                  child: Text(
                    widget.spec.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.heading(
                      size: Layout.sectionLabel(w),
                      weight: 500,
                      letterSpacing: 0.8,
                    ),
                  ),
                ),
                if (widget.onSeeAll != null)
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.textSecondary,
                    size: 24,
                  ),
              ],
            ),
          ),
        ),
        SizedBox(
          height: Layout.cardHeight(w),
          child: FutureBuilder<List<MediaItem>>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const RowSkeleton();
              }
              if (snap.hasError) {
                // With no API key the fetch throws on the first microtask, so
                // the shimmer never gets a frame and the row looks dead rather
                // than loading. Keep the skeleton visible underneath and put the
                // reason on top of it — that way the loading design is what you
                // see before setup, instead of a wall of error text.
                return Stack(
                  children: [
                    const RowSkeleton(),
                    Positioned.fill(
                      child: ColoredBox(
                        color: AppColors.black.withValues(alpha: 0.72),
                        child: _RowMessage(message: friendlyError(snap.error)),
                      ),
                    ),
                  ],
                );
              }
              final items = snap.data ?? const [];
              if (items.isEmpty) {
                return const _RowMessage(message: 'Nothing here.');
              }
              return RowArrows(
                builder: (scroll) => ListView.separated(
                  controller: scroll,
                  scrollDirection: Axis.horizontal,
                  // A focused card grows; the row must not cut it.
                  clipBehavior: Clip.none,
                  padding: EdgeInsets.symmetric(horizontal: gutter),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => SizedBox(width: gap),
                  itemBuilder: (context, i) => MediaCard(
                    item: items[i],
                    autofocus: widget.autofocusFirst && i == 0,
                    onSelect: () => widget.onSelect(items[i]),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

// Row skeleton now lives in skeleton.dart, shared with the hero, grids and
// the detail screen so every loading state in the app is the same vocabulary.

class _RowMessage extends StatelessWidget {
  final String message;
  const _RowMessage({required this.message});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          message,
          style: AppText.body(size: 12, color: AppColors.textSecondary),
        ),
      ),
    );
  }
}

/// A horizontal row with left/right arrows for a mouse, shown only while
/// there is more that way. Every row on Home uses it.
///
/// Pure affordance: the D-pad still drives focus directly, so nothing here is
/// required to use a row on a remote.
class RowArrows extends StatefulWidget {
  final Widget Function(ScrollController scroll) builder;

  /// For a row its owner also scrolls (the episode strip jumps to the
  /// selected episode). Left to the owner to dispose.
  final ScrollController? controller;

  const RowArrows({super.key, required this.builder, this.controller});

  @override
  State<RowArrows> createState() => _RowArrowsState();
}

class _RowArrowsState extends State<RowArrows> {
  late final ScrollController _scroll = widget.controller ?? ScrollController();
  bool _canLeft = false;
  bool _canRight = false;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_update);
  }

  @override
  void dispose() {
    _scroll.removeListener(_update);
    if (widget.controller == null) _scroll.dispose();
    super.dispose();
  }

  void _update() {
    if (!_scroll.hasClients) return;
    final left = _scroll.offset > 4;
    final right = _scroll.offset < _scroll.position.maxScrollExtent - 4;
    if (left != _canLeft || right != _canRight) {
      setState(() {
        _canLeft = left;
        _canRight = right;
      });
    }
  }

  /// Page by roughly a screenful, so a click moves a meaningful distance
  /// instead of nudging one card.
  void _page(int direction) {
    if (!_scroll.hasClients) return;
    final delta = _scroll.position.viewportDimension * 0.8 * direction;
    _scroll.animateTo(
      (_scroll.offset + delta).clamp(0.0, _scroll.position.maxScrollExtent),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Whether there is more to the right is only known after layout.
    WidgetsBinding.instance.addPostFrameCallback((_) => _update());
    return Stack(
      children: [
        widget.builder(_scroll),
        if (_canLeft) _ScrollArrow(left: true, onTap: () => _page(-1)),
        if (_canRight) _ScrollArrow(left: false, onTap: () => _page(1)),
      ],
    );
  }
}

/// Left/right pager for a row. Sits over the edge of the list with a fade so it
/// reads as "there is more this way" rather than as a floating button.
class _ScrollArrow extends StatefulWidget {
  final bool left;
  final VoidCallback onTap;

  const _ScrollArrow({required this.left, required this.onTap});

  @override
  State<_ScrollArrow> createState() => _ScrollArrowState();
}

class _ScrollArrowState extends State<_ScrollArrow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: widget.left ? 0 : null,
      right: widget.left ? null : 0,
      top: 0,
      bottom: 0,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 44,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: widget.left
                    ? Alignment.centerLeft
                    : Alignment.centerRight,
                end: widget.left ? Alignment.centerRight : Alignment.centerLeft,
                colors: [
                  AppColors.black.withValues(alpha: _hover ? 0.92 : 0.75),
                  AppColors.black.withValues(alpha: 0.0),
                ],
              ),
            ),
            child: Icon(
              widget.left
                  ? Icons.chevron_left_rounded
                  : Icons.chevron_right_rounded,
              color: _hover ? AppColors.white : AppColors.textSecondary,
              size: 30,
            ),
          ),
        ),
      ),
    );
  }
}
