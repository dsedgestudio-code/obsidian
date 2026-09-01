import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../constants/app_theme.dart';

/// A short branded splash shown when entering a section, before its content.
///
/// Two jobs: it makes each section feel like its own destination rather than a
/// route push, and it covers the first fetch. The section's data starts loading
/// the moment this appears, so the ~1.1s of animation is spent on work that had
/// to happen anyway — the content is usually there before the splash clears.
class SectionSplash extends StatefulWidget {
  final String title;
  final String tagline;
  final Color accent;
  final IconData icon;
  final Widget destination;

  /// Kicked off as the splash appears so the wait is not wasted.
  final Future<void>? warmup;

  const SectionSplash({
    super.key,
    required this.title,
    required this.tagline,
    required this.accent,
    required this.icon,
    required this.destination,
    this.warmup,
  });

  @override
  State<SectionSplash> createState() => _SectionSplashState();
}

class _SectionSplashState extends State<SectionSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final Animation<double> _iconScale;
  late final Animation<double> _titleFade;
  late final Animation<double> _lineWidth;
  late final Animation<double> _taglineFade;

  static const _total = Duration(milliseconds: 1100);

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: _total);

    _iconScale = Tween(begin: 0.7, end: 1.0).animate(
      CurvedAnimation(parent: _c, curve: const Interval(0.0, 0.35, curve: Curves.easeOutBack)),
    );
    _titleFade = CurvedAnimation(
      parent: _c,
      curve: const Interval(0.15, 0.5, curve: Curves.easeOut),
    );
    _lineWidth = Tween(begin: 0.0, end: 120.0).animate(
      CurvedAnimation(parent: _c, curve: const Interval(0.35, 0.6, curve: Curves.easeOutCubic)),
    );
    _taglineFade = CurvedAnimation(
      parent: _c,
      curve: const Interval(0.5, 0.75, curve: Curves.easeOut),
    );

    // Start the section's first fetch NOW, not after the animation.
    widget.warmup?.ignore();

    _c.forward().whenComplete(_go);
  }

  void _go() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 350),
        pageBuilder: (_, __, ___) => widget.destination,
        transitionsBuilder: (_, anim, __, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.black,
      body: Stack(
        children: [
          Center(
            child: SizedBox(
              width: 520,
              height: 280,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    colors: [
                      widget.accent.withValues(alpha: 0.26),
                      const Color(0x00000000),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Center(
            child: AnimatedBuilder(
              animation: _c,
              builder: (context, _) => Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ScaleTransition(
                    scale: _iconScale,
                    child: FadeTransition(
                      opacity: _iconScale,
                      child: Icon(widget.icon, size: 62, color: widget.accent),
                    ),
                  ),
                  const SizedBox(height: 20),
                  FadeTransition(
                    opacity: _titleFade,
                    child: Text(
                      widget.title,
                      style: AppText.heading(
                          size: 34, weight: 500, letterSpacing: 9),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: _lineWidth.value,
                    height: 2,
                    color: widget.accent,
                  ),
                  const SizedBox(height: 14),
                  FadeTransition(
                    opacity: _taglineFade,
                    child: Text(
                      widget.tagline,
                      style: AppText.body(
                        size: 10,
                        letterSpacing: 4,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
