import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../constants/app_colors.dart';
import '../constants/app_theme.dart';
import '../constants/layout.dart';
import '../constants/yt_theme.dart';
import '../models/media_item.dart';
import '../services/archive_service.dart';
import '../services/tmdb_service.dart';
import '../models/yt_video.dart';
import '../services/yt_repository.dart';
import '../widgets/marquee_item.dart';
import '../widgets/section_splash.dart';
import 'archive/archive_screen.dart';
import 'archive/my_media_screen.dart';
import 'movies/diagnostics_screen.dart';
import 'movies/movies_shell.dart';
import 'movies/row_specs.dart';
import 'youtube/youtube_home_screen.dart';

/// The launcher, as a marquee rather than a grid of four squares.
///
/// Four equal tiles is the shape that says "we had four things and a Row".
/// A vertical marquee has a subject: the focused line owns the screen at poster
/// scale while the rest recede, which is what a 10-foot interface actually
/// needs — one unmistakable answer to "where am I".
class LauncherScreen extends StatefulWidget {
  const LauncherScreen({super.key});

  @override
  State<LauncherScreen> createState() => _LauncherScreenState();
}

class _LauncherScreenState extends State<LauncherScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  final _keys = List.generate(4, (_) => GlobalKey<MarqueeItemState>());

  @override
  void initState() {
    super.initState();
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _openYouTube() => _push(SectionSplash(
        title: 'YOUTUBE',
        tagline: 'EVERYTHING WORTH WATCHING',
        accent: YtColors.accent,
        icon: Icons.play_circle_fill_rounded,
        warmup: YtRepository.instance
            .trending()
            .catchError((_) => <YtVideo>[]),
        destination: const YoutubeHomeScreen(),
      ));

  void _openMovies() => _push(SectionSplash(
        title: 'MOVIES',
        tagline: 'FILMS AND SERIES',
        accent: AppColors.red,
        icon: Icons.local_movies_rounded,
        warmup: TmdbService.instance
            .list(trendingAll.path, fallbackType: trendingAll.fallbackType)
            .catchError((_) => <MediaItem>[]),
        destination: const MoviesShell(),
      ));

  void _openArchive() => _push(SectionSplash(
        title: 'FREE FILMS',
        tagline: 'PUBLIC DOMAIN CINEMA',
        accent: kArchiveGold,
        icon: Icons.auto_stories_rounded,
        warmup: ArchiveService.instance
            .shelf(ArchiveShelf.noir)
            .catchError((_) => <ArchiveFilm>[]),
        destination: const ArchiveScreen(),
      ));

  void _openMyMedia() => _push(const SectionSplash(
        title: 'MY MEDIA',
        tagline: 'FILMS YOU ALREADY OWN',
        accent: kMediaBlue,
        icon: Icons.folder_open_rounded,
        destination: MyMediaScreen(),
      ));

  void _push(Widget page) => Navigator.of(context).push(slideRoute(page));

  /// No section splash: diagnostics is a tool, not a destination.
  void _openDiagnostics() => Navigator.of(context)
      .push(slideRoute(const DiagnosticsScreen()));

  /// The displayed numerals are real: 1-4 on the remote's keypad jump straight
  /// to a section. That is what earns them a place on screen instead of being
  /// decorative index labels.
  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    const digits = [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
    ];
    // 0 opens diagnostics, alongside 1-4 for the sections.
    if (event.logicalKey == LogicalKeyboardKey.digit0) {
      _openDiagnostics();
      return KeyEventResult.handled;
    }

    final i = digits.indexOf(event.logicalKey);
    if (i == -1) return KeyEventResult.ignored;
    _keys[i].currentState?.activateItem();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final gutter = Layout.gutter(w);

    final entries = <(String, String, Color, VoidCallback)>[
      ('YouTube', 'BROWSE  ·  SEARCH  ·  WATCH', YtColors.accent, _openYouTube),
      ('Movies', 'TRENDING  ·  SERIES  ·  ORIGINALS', AppColors.red, _openMovies),
      ('Free Films', 'NOIR  ·  SCI-FI  ·  SILENT ERA', kArchiveGold, _openArchive),
      ('My Media', 'USB  ·  LOCAL FILES', kMediaBlue, _openMyMedia),
    ];

    return Scaffold(
      backgroundColor: AppColors.black,
      body: Focus(
        onKeyEvent: _onKey,
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: gutter),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(height: Layout.isCompact(w) ? 18 : 40),
                _masthead(w),
                const Spacer(),
                FocusTraversalGroup(
                  policy: OrderedTraversalPolicy(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < entries.length; i++)
                        _stagger(
                          i,
                          MarqueeItem(
                            key: _keys[i],
                            ordinal: i + 1,
                            title: entries[i].$1,
                            description: entries[i].$2,
                            accent: entries[i].$3,
                            autofocus: i == 0,
                            onSelect: entries[i].$4,
                          ),
                        ),
                    ],
                  ),
                ),
                const Spacer(),
                _footer(w),
                SizedBox(height: Layout.isCompact(w) ? 12 : 26),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _masthead(double w) {
    return Row(
      children: [
        Text(
          'OBSIDIAN',
          style: AppText.heading(
            size: Layout.sectionLabel(w),
            weight: 500,
            letterSpacing: Layout.isCompact(w) ? 5 : 9,
          ),
        ),
        const SizedBox(width: 18),
        Expanded(
          child: Container(
              height: 1, color: AppColors.white.withValues(alpha: 0.12)),
        ),
        const SizedBox(width: 18),
        Text(
          'YOUR WORLD. YOUR SCREEN.',
          style: AppText.body(
            size: Layout.meta(w) * 0.86,
            weight: 600,
            letterSpacing: 2.6,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }

  /// Names the shortcuts the numerals imply, so the affordance is discoverable
  /// rather than a secret, and carries the diagnostics entry.
  ///
  /// Diagnostics lives here rather than only inside Movies → Settings because
  /// it checks the WHOLE app — WebView, RAM, every backend. Reaching it by
  /// entering one section to diagnose the others was backwards.
  Widget _footer(double w) {
    return Row(
      children: [
        Container(width: 26, height: 1, color: AppColors.red),
        const SizedBox(width: 12),
        Text(
          'PRESS 1-4 TO JUMP   ·   OK TO OPEN',
          style: AppText.body(
            size: Layout.meta(w) * 0.86,
            weight: 600,
            letterSpacing: 2.4,
            color: AppColors.textSecondary,
          ),
        ),
        const Spacer(),
        _FooterAction(
          icon: Icons.monitor_heart_rounded,
          label: 'DIAGNOSTICS',
          shortcut: '0',
          onPressed: _openDiagnostics,
        ),
      ],
    );
  }

  /// Rows arrive one after another. One authored moment on entry, then the
  /// screen is still — no looping ambient motion to burn GPU on a launcher.
  Widget _stagger(int index, Widget child) {
    final start = (index * 0.11).clamp(0.0, 1.0);
    final anim = CurvedAnimation(
      parent: _c,
      curve: Interval(start, (start + 0.5).clamp(0.0, 1.0),
          curve: Curves.easeOutCubic),
    );
    return FadeTransition(
      opacity: anim,
      child: SlideTransition(
        position:
            Tween(begin: const Offset(-0.03, 0), end: Offset.zero).animate(anim),
        child: child,
      ),
    );
  }
}

Route<T> slideRoute<T>(Widget page) => PageRouteBuilder<T>(
      transitionDuration: const Duration(milliseconds: 340),
      reverseTransitionDuration: const Duration(milliseconds: 280),
      pageBuilder: (_, __, ___) => page,
      transitionsBuilder: (_, anim, __, child) => FadeTransition(
        opacity: anim,
        child: SlideTransition(
          position: Tween(begin: const Offset(0.04, 0), end: Offset.zero)
              .animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
          child: child,
        ),
      ),
    );

/// A quiet action in the launcher footer. Deliberately not a marquee row —
/// the marquee is the four things you watch, and adding a fifth would dilute
/// that. This sits at the edge, reachable by D-pad and by pressing 0.
class _FooterAction extends StatefulWidget {
  final IconData icon;
  final String label;
  final String shortcut;
  final VoidCallback onPressed;

  const _FooterAction({
    required this.icon,
    required this.label,
    required this.shortcut,
    required this.onPressed,
  });

  @override
  State<_FooterAction> createState() => _FooterActionState();
}

class _FooterActionState extends State<_FooterAction> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;

    return FocusableActionDetector(
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      onShowHoverHighlight: (v) => setState(() => _focused = v),
      actions: {
        ActivateIntent:
            CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onPressed()),
      },
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: _focused ? AppColors.red : Colors.transparent,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(
              color: _focused
                  ? AppColors.red
                  : AppColors.white.withValues(alpha: 0.18),
              width: 1.5,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.shortcut,
                style: AppText.heading(
                  size: Layout.meta(w),
                  weight: 500,
                  color: _focused ? AppColors.white : AppColors.red,
                ),
              ),
              const SizedBox(width: 10),
              Icon(widget.icon,
                  size: Layout.meta(w) * 1.15,
                  color: _focused ? AppColors.white : AppColors.textSecondary),
              const SizedBox(width: 8),
              Text(
                widget.label,
                style: AppText.body(
                  size: Layout.meta(w) * 0.86,
                  weight: 700,
                  letterSpacing: 2.0,
                  color:
                      _focused ? AppColors.white : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
