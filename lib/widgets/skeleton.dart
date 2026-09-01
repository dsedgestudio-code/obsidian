import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

import '../constants/app_colors.dart';
import '../constants/layout.dart';

/// The loading vocabulary for the whole app.
///
/// Two rules make this feel like design rather than a spinner:
///
/// 1. **A skeleton shows the shape of what is coming.** A centred spinner tells
///    you nothing and makes the wait feel like a stall; a poster-shaped block in
///    the poster's exact position makes the wait feel like arrival. Every layout
///    below mirrors its real counterpart's geometry exactly, so nothing moves
///    when the content lands.
///
/// 2. **One shader per group, never per card.** The shimmer package paints a
///    moving gradient through a ShaderMask. Wrapping each of 20 cards is 20
///    live shaders on a Mali-class GPU; wrapping the group is one, and looks
///    identical because the sweep is continuous across the group anyway.
class Skeleton extends StatelessWidget {
  final Widget child;
  const Skeleton({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: AppColors.shimmerBase,
      highlightColor: AppColors.shimmerHighlight,
      period: const Duration(milliseconds: 1500),
      child: child,
    );
  }

  static Widget block({
    double? width,
    required double height,
    double radius = 4,
  }) =>
      Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: AppColors.shimmerBase,
          borderRadius: BorderRadius.circular(radius),
        ),
      );
}

/// Poster row skeleton — matches ContentRow's geometry exactly.
class RowSkeleton extends StatelessWidget {
  final bool showLabel;
  const RowSkeleton({super.key, this.showLabel = false});

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final gutter = Layout.gutter(w);

    return Skeleton(
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.symmetric(horizontal: gutter),
        itemCount: 8,
        separatorBuilder: (_, __) => SizedBox(width: Layout.rowGap(w)),
        itemBuilder: (_, i) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Skeleton.block(
              width: Layout.cardWidth(w),
              height: Layout.posterHeight(w),
              radius: 3,
            ),
            const SizedBox(height: 10),
            // Varying widths read as titles, not as a barcode. The pattern is
            // deterministic on index so it never reshuffles between frames.
            Skeleton.block(
              width: Layout.cardWidth(w) * (i.isEven ? 0.78 : 0.54),
              height: Layout.cardTitle(w) * 0.7,
              radius: 2,
            ),
          ],
        ),
      ),
    );
  }
}

/// Hero skeleton — the title block sits where the real title will sit, so the
/// first paint after loading is a crossfade rather than a jump.
class HeroSkeleton extends StatelessWidget {
  const HeroSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final gutter = Layout.gutter(w);

    return SizedBox(
      height: Layout.heroHeight(size),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const ColoredBox(color: Color(0xFF0B0B0B)),
          Positioned(
            left: gutter,
            right: gutter,
            bottom: Layout.isCompact(w) ? 24 : 44,
            child: Skeleton(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Skeleton.block(width: w * 0.34, height: Layout.displayL(w) * 0.8),
                  const SizedBox(height: 16),
                  Skeleton.block(width: w * 0.20, height: Layout.meta(w)),
                  const SizedBox(height: 14),
                  Skeleton.block(width: w * 0.46, height: Layout.body(w) * 0.8),
                  const SizedBox(height: 8),
                  Skeleton.block(width: w * 0.38, height: Layout.body(w) * 0.8),
                  const SizedBox(height: 22),
                  Row(children: [
                    Skeleton.block(width: 148, height: 46, radius: 3),
                    const SizedBox(width: 14),
                    Skeleton.block(width: 120, height: 46, radius: 3),
                  ]),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Grid skeleton for search and archive results.
class GridSkeleton extends StatelessWidget {
  final double aspectRatio;
  final int count;

  const GridSkeleton({super.key, this.aspectRatio = 0.52, this.count = 12});

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final gutter = Layout.gutter(w);

    return Skeleton(
      child: GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 24),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: Layout.gridColumns(w),
          childAspectRatio: aspectRatio,
          crossAxisSpacing: Layout.rowGap(w),
          mainAxisSpacing: 20,
        ),
        itemCount: count,
        itemBuilder: (_, __) => Skeleton.block(height: 0, radius: 3),
      ),
    );
  }
}

/// Detail-screen skeleton. Mirrors backdrop → title → meta → buttons → body.
class DetailSkeleton extends StatelessWidget {
  const DetailSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final w = size.width;
    final gutter = Layout.gutter(w);

    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: size.height * 0.46,
            child: const ColoredBox(color: Color(0xFF0B0B0B)),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(gutter, 24, gutter, 0),
            child: Skeleton(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Skeleton.block(width: w * 0.40, height: Layout.displayM(w) * 0.8),
                  const SizedBox(height: 16),
                  Skeleton.block(width: w * 0.24, height: Layout.meta(w)),
                  const SizedBox(height: 20),
                  Row(children: [
                    Skeleton.block(width: 150, height: 48, radius: 3),
                    const SizedBox(width: 14),
                    Skeleton.block(width: 118, height: 48, radius: 3),
                  ]),
                  const SizedBox(height: 26),
                  Skeleton.block(height: Layout.body(w) * 0.75),
                  const SizedBox(height: 10),
                  Skeleton.block(height: Layout.body(w) * 0.75),
                  const SizedBox(height: 10),
                  Skeleton.block(width: w * 0.55, height: Layout.body(w) * 0.75),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
