import 'dart:async';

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
import '../services/my_list_service.dart';
import 'skeleton.dart';

/// The hero carousel.
///
/// It is handed items that were ALREADY fetched for the first row — the hero and
/// row 1 share one /trending/all/week response. It never fetches anything itself.
class HeroBanner extends StatefulWidget {
  final List<MediaItem> items;
  final void Function(MediaItem) onPlay;
  final void Function(MediaItem) onDetails;

  const HeroBanner({
    super.key,
    required this.items,
    required this.onPlay,
    required this.onDetails,
  });

  @override
  State<HeroBanner> createState() => _HeroBannerState();
}

class _HeroBannerState extends State<HeroBanner>
    with WidgetsBindingObserver {
  Timer? _timer;
  int _index = 0;

  /// Was 5 seconds. Every rotation decodes a 900px-wide backdrop and runs a
  /// 640ms cross-fade, which means two full-bleed images resident at once —
  /// the peak-memory moment on the whole home screen. On a panel that idles at
  /// 55°C and gets left on for hours, doing that twelve times a minute is
  /// thermal and memory load bought with nothing. At ten feet it also reads
  /// as calmer, not slower.
  static const Duration _rotation = Duration(seconds: 9);

  List<MediaItem> get _top => widget.items.take(5).toList();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  void _start() {
    _timer?.cancel();
    if (_top.length < 2) return;
    _timer = Timer.periodic(_rotation, (_) {
      if (!mounted) return;
      setState(() => _index = (_index + 1) % _top.length);
    });
  }

  /// A Dart Timer keeps firing while the app is paused — the engine is still
  /// alive. Left alone, this carousel decodes backdrops and cross-fades them
  /// behind whatever the user actually switched to, for as long as the app is
  /// in memory. Once Obsidian is the launcher, that is permanently.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _start();
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    if (_top.isEmpty) return const HeroSkeleton();

    final item = _top[_index];
    final gutter = Layout.gutter(w);

    return SizedBox(
      height: Layout.heroHeight(size),
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 640),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: _backdrop(item, upright: size.height > size.width),
          ),
          // Two scrims, not one. The vertical lift makes the lower third
          // readable; the horizontal one keeps the left column solid so title
          // and body never sit on a busy patch of the frame.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: AppColors.heroScrim,
                stops: [0.28, 0.68, 1.0],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  AppColors.black.withValues(alpha: 0.88),
                  AppColors.black.withValues(alpha: 0.30),
                  Colors.transparent,
                ],
                stops: const [0.0, 0.46, 0.78],
              ),
            ),
          ),
          Positioned(
            left: gutter,
            right: gutter,
            bottom: Layout.isCompact(w) ? 20 : 40,
            child: ConstrainedBox(
              // A measure, not the full width. Text running the whole width of
              // a TV is unreadable across a room.
              constraints: BoxConstraints(maxWidth: w * 0.56),
              child: _details(item, w),
            ),
          ),
        ],
      ),
    );
  }

  Widget _backdrop(MediaItem item, {required bool upright}) {
    final url = upright
        ? (tallHeroUrl(item.posterPath) ?? backdropUrl(item.backdropPath))
        : (backdropUrl(item.backdropPath) ?? posterUrl(item.posterPath));
    return SizedBox.expand(
      key: ValueKey(item.id),
      child: url == null
          ? const ColoredBox(color: AppColors.shimmerBase)
          : CachedNetworkImage(
              imageRenderMethodForWeb: ImageRenderMethodForWeb.HttpGet,
              imageUrl: url,
              fit: BoxFit.cover,
              // Faces sit high on a poster and the title block covers the
              // bottom, so what little is cropped comes off the bottom.
              alignment: upright ? Alignment.topCenter : Alignment.center,
              // Hero is the largest image in the app; cap its decode hardest.
              memCacheWidth: 900,
              placeholder: (_, __) => const ColoredBox(color: AppColors.shimmerBase),
              errorWidget: (_, __, ___) => const ColoredBox(color: AppColors.shimmerBase),
            ),
    );
  }

  Widget _details(MediaItem item, double w) {
    // Keyed so the whole text block crossfades with the backdrop instead of
    // swapping instantly under a still-fading image.
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 460),
      switchInCurve: Curves.easeOutCubic,
      child: Column(
        key: ValueKey(item.id),
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            item.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppText.heading(
              size: Layout.displayL(w),
              weight: 500,
              letterSpacing: 1.0,
              height: 1.04,
            ),
          ),
          const SizedBox(height: 14),
          // Meta as a tracked rule of text, not a row of chips. Chips are the
          // reflex; a single hairline-separated line is quieter and reads
          // better at distance.
          _metaLine(item, w),
          const SizedBox(height: 14),
          Text(
            item.overview,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: AppText.body(size: Layout.body(w), height: 1.55),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              _HeroButton(
                icon: Icons.play_arrow_rounded,
                label: 'Play',
                filled: true,
                // The home screen's entry point for the remote. Without this
                // nothing on the Home tab holds focus and the first D-pad
                // press does nothing at all.
                autofocus: true,
                onPressed: () => widget.onPlay(item),
              ),
              const SizedBox(width: 14),
              // Now actually toggles the list instead of quietly opening the
              // detail screen, which is what it used to do.
              _HeroButton(
                icon: MyListService.instance.contains(item)
                    ? Icons.check_rounded
                    : Icons.add_rounded,
                label: MyListService.instance.contains(item)
                    ? 'In List'
                    : 'My List',
                filled: false,
                onPressed: () => MyListService.instance.toggle(item),
              ),
            ],
          ),
          SizedBox(height: Layout.isCompact(w) ? 16 : 24),
          _progressRules(w),
        ],
      ),
    );
  }

  Widget _metaLine(MediaItem item, double w) {
    final parts = <String>[
      item.isTv ? 'SERIES' : 'FILM',
      if (item.year != null) item.year!,
      if (item.rating > 0) '★ ${item.rating.toStringAsFixed(1)}',
    ];
    return Row(
      children: [
        for (var i = 0; i < parts.length; i++) ...[
          if (i > 0)
            Container(
              width: 1,
              height: Layout.meta(w),
              margin: const EdgeInsets.symmetric(horizontal: 12),
              color: AppColors.white.withValues(alpha: 0.22),
            ),
          Text(
            parts[i],
            style: AppText.body(
              size: Layout.meta(w),
              weight: 700,
              letterSpacing: 2.0,
              color: i == 0 ? AppColors.red : AppColors.textSecondary,
            ),
          ),
        ],
      ],
    );
  }

  /// Carousel position as measured rules rather than dots — dots are the
  /// default; rules match the rule motif the rest of the app uses.
  Widget _progressRules(double w) {
    return Row(
      children: List.generate(_top.length, (i) {
        final active = i == _index;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 340),
          curve: Curves.easeOutCubic,
          margin: const EdgeInsets.only(right: 8),
          width: active ? 40 : 16,
          height: 2,
          color: active
              ? AppColors.red
              : AppColors.white.withValues(alpha: 0.22),
        );
      }),
    );
  }
}

class _HeroButton extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool filled;
  final bool autofocus;
  final VoidCallback onPressed;

  const _HeroButton({
    required this.icon,
    required this.label,
    required this.filled,
    required this.onPressed,
    this.autofocus = false,
  });

  @override
  State<_HeroButton> createState() => _HeroButtonState();
}

class _HeroButtonState extends State<_HeroButton>
    with FocusReveal<_HeroButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final filled = widget.filled;

    // Focus inverts the button rather than nudging its scale. On a remote you
    // need to spot the target from across a room in one glance, and a 6% scale
    // change does not survive that distance — a fill change does.
    final bg = _focused
        ? AppColors.red
        : (filled ? AppColors.white : Colors.transparent);
    final fg = _focused
        ? AppColors.white
        : (filled ? AppColors.black : AppColors.white);

    return FocusableActionDetector(
      autofocus: widget.autofocus,
      onFocusChange: revealOnFocus,
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      onShowHoverHighlight: (v) => setState(() => _focused = v),
      actions: {
        ActivateIntent:
            CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onPressed()),
      },
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 170),
          curve: Curves.easeOut,
          padding: EdgeInsets.symmetric(
            horizontal: Layout.isCompact(w) ? 18 : 26,
            vertical: Layout.isCompact(w) ? 11 : 15,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(
              color: _focused
                  ? AppColors.red
                  : (filled
                      ? AppColors.white
                      : AppColors.white.withValues(alpha: 0.42)),
              width: 1.5,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(widget.icon, size: Layout.body(w) * 1.35, color: fg),
              const SizedBox(width: 8),
              Text(
                widget.label.toUpperCase(),
                style: AppText.body(
                  size: Layout.meta(w),
                  weight: 700,
                  letterSpacing: 1.8,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
