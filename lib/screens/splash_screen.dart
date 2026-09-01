import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../constants/app_theme.dart';
import 'launcher_screen.dart';

/// The wordmark is a word in a font, so it is rendered as text rather than
/// shipped as the reference PNG. That buys three things: each element animates
/// independently (a flat image cannot expand its own divider), it is sharp at
/// any TV resolution, and it costs zero bytes of asset and zero bitmap RAM.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final Animation<double> _wordFade;
  late final Animation<Offset> _wordSlide;
  late final Animation<double> _dividerWidth;
  late final Animation<double> _taglineFade;

  @override
  void initState() {
    super.initState();
    // One controller drives the whole sequence via intervals — four controllers
    // for four staged elements would be four tickers for one 2.2s animation.
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    );

    // 0ms - 600ms : wordmark slides up 30px and fades in
    _wordFade = CurvedAnimation(
      parent: _c,
      curve: const Interval(0.0, 0.27, curve: Curves.easeOut),
    );
    _wordSlide = Tween(
      begin: const Offset(0, 0.35),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _c,
      curve: const Interval(0.0, 0.27, curve: Curves.easeOutCubic),
    ));

    // 400ms - 700ms : red divider expands from centre, 0 -> 170px
    _dividerWidth = Tween(begin: 0.0, end: 170.0).animate(CurvedAnimation(
      parent: _c,
      curve: const Interval(0.18, 0.32, curve: Curves.easeOutCubic),
    ));

    // 700ms - 1000ms : tagline fades in last
    _taglineFade = CurvedAnimation(
      parent: _c,
      curve: const Interval(0.32, 0.45, curve: Curves.easeOut),
    );

    _c.forward().whenComplete(_goToLauncher);
  }

  void _goToLauncher() {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 400),
        pageBuilder: (_, __, ___) => const LauncherScreen(),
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
          // The deep red glow behind the wordmark, as in the reference.
          const Center(
            child: SizedBox(
              width: 620,
              height: 320,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    colors: [Color(0x40DF2531), Color(0x00000000)],
                  ),
                ),
              ),
            ),
          ),
          Center(
            child: AnimatedBuilder(
              animation: _c,
              builder: (context, _) {
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FadeTransition(
                      opacity: _wordFade,
                      child: SlideTransition(
                        position: _wordSlide,
                        child: Text(
                          'OBSIDIAN',
                          style: AppText.heading(
                            size: 52,
                            weight: 500,
                            letterSpacing: 14,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      width: _dividerWidth.value,
                      height: 2,
                      color: AppColors.red,
                    ),
                    const SizedBox(height: 18),
                    FadeTransition(
                      opacity: _taglineFade,
                      child: Text(
                        'YOUR WORLD. YOUR SCREEN.',
                        style: AppText.body(
                          size: 11,
                          letterSpacing: 5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
