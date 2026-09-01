import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

import '../../constants/yt_theme.dart';

/// Top bar: red YouTube wordmark left, actions right.
class YtTopBar extends StatelessWidget {
  final VoidCallback onBack;
  final VoidCallback? onSearch;
  final Widget? trailing;
  final String? title;

  const YtTopBar({
    super.key,
    required this.onBack,
    this.onSearch,
    this.trailing,
    this.title,
  });

  @override
  Widget build(BuildContext context) {
    final s = ytScale(MediaQuery.sizeOf(context).width);

    return Container(
      color: YtColors.topBar,
      padding: EdgeInsets.symmetric(horizontal: 12 * s, vertical: 8 * s),
      child: Row(
        children: [
          YtIconButton(icon: Icons.arrow_back, onPressed: onBack),
          SizedBox(width: 8 * s),
          _wordmark(s),
          if (title != null) ...[
            SizedBox(width: 16 * s),
            Expanded(
              child: Text(
                title!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: YtText.heading(s, size: 15, weight: 500),
              ),
            ),
          ] else
            const Spacer(),
          if (trailing != null) trailing!,
          if (onSearch != null)
            YtIconButton(icon: Icons.search, onPressed: onSearch!),
        ],
      ),
    );
  }

  /// The wordmark is drawn, not an emoji or an image: a red rounded rectangle
  /// with a white play triangle, then "YouTube" in Roboto Medium.
  Widget _wordmark(double s) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 30 * s,
          height: 21 * s,
          decoration: BoxDecoration(
            color: YtColors.accent,
            borderRadius: BorderRadius.circular(6 * s),
          ),
          alignment: Alignment.center,
          child: Icon(Icons.play_arrow_rounded,
              size: 16 * s, color: YtColors.textPrimary),
        ),
        SizedBox(width: 6 * s),
        Text(
          'YouTube',
          style: YtText.heading(s, size: 17, weight: 500)
              .copyWith(letterSpacing: -0.6),
        ),
      ],
    );
  }
}

class YtIconButton extends StatefulWidget {
  final IconData icon;
  final VoidCallback onPressed;

  const YtIconButton({super.key, required this.icon, required this.onPressed});

  @override
  State<YtIconButton> createState() => _YtIconButtonState();
}

class _YtIconButtonState extends State<YtIconButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final s = ytScale(MediaQuery.sizeOf(context).width);
    return FocusableActionDetector(
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      onShowHoverHighlight: (v) => setState(() => _focused = v),
      actions: {
        ActivateIntent:
            CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onPressed()),
      },
      child: GestureDetector(
        onTap: widget.onPressed,
        child: Container(
          padding: EdgeInsets.all(8 * s),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _focused
                ? YtColors.textPrimary.withValues(alpha: 0.14)
                : Colors.transparent,
            border: Border.all(
              color: _focused ? YtColors.focus : Colors.transparent,
              width: 2,
            ),
          ),
          child: Icon(widget.icon, size: 20 * s, color: YtColors.textPrimary),
        ),
      ),
    );
  }
}

/// Horizontal filter chip row — no wrap, per spec.
class YtFilterChipRow extends StatelessWidget {
  final List<String> options;
  final String selected;
  final ValueChanged<String> onSelected;

  const YtFilterChipRow({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final s = ytScale(MediaQuery.sizeOf(context).width);
    return SizedBox(
      height: 34 * s + 16,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: 16 * s, vertical: 8),
        itemCount: options.length,
        separatorBuilder: (_, __) => SizedBox(width: 10 * s),
        itemBuilder: (_, i) => YtChip(
          label: options[i],
          selected: options[i] == selected,
          onSelected: () => onSelected(options[i]),
        ),
      ),
    );
  }
}

class YtChip extends StatefulWidget {
  final String label;
  final bool selected;
  final VoidCallback onSelected;

  const YtChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  @override
  State<YtChip> createState() => _YtChipState();
}

class _YtChipState extends State<YtChip> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final s = ytScale(MediaQuery.sizeOf(context).width);
    final selected = widget.selected;

    return FocusableActionDetector(
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      onShowHoverHighlight: (v) => setState(() => _focused = v),
      actions: {
        ActivateIntent:
            CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onSelected()),
      },
      child: GestureDetector(
        onTap: widget.onSelected,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: EdgeInsets.symmetric(horizontal: 14 * s, vertical: 7 * s),
          decoration: BoxDecoration(
            color: selected ? YtColors.chipSelectedBg : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: _focused
                  ? YtColors.focus
                  : (selected ? YtColors.chipSelectedBg : YtColors.chipBorder),
              width: _focused ? 2 : 1,
            ),
          ),
          child: Text(widget.label, style: YtText.chip(s, selected: selected)),
        ),
      ),
    );
  }
}

/// Shimmer skeleton matching the video card's exact geometry, so nothing
/// shifts when real data lands. One shader for the whole grid, never per card.
class YtCardSkeleton extends StatelessWidget {
  final int count;
  const YtCardSkeleton({super.key, this.count = 6});

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final s = ytScale(w);
    final cols = ytGridColumns(w);

    return Shimmer.fromColors(
      baseColor: YtColors.skeletonBase,
      highlightColor: YtColors.skeletonHighlight,
      period: const Duration(milliseconds: 1500),
      child: GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.all(16 * s),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: cols,
          crossAxisSpacing: 16 * s,
          mainAxisSpacing: 22 * s,
          childAspectRatio: 16 / 12.6, // thumbnail + meta block
        ),
        itemCount: count,
        itemBuilder: (_, __) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: YtColors.skeletonBase,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            SizedBox(height: 10 * s),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 32 * s,
                  height: 32 * s,
                  decoration: const BoxDecoration(
                    color: YtColors.skeletonBase,
                    shape: BoxShape.circle,
                  ),
                ),
                SizedBox(width: 12 * s),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(height: 11 * s, color: YtColors.skeletonBase),
                      SizedBox(height: 6 * s),
                      Container(
                          height: 9 * s,
                          width: 120 * s,
                          color: YtColors.skeletonBase),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Error state with a D-pad reachable retry, per spec. Never a blank screen.
class YtErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const YtErrorState({super.key, required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final s = ytScale(MediaQuery.sizeOf(context).width);
    return Center(
      child: Padding(
        padding: EdgeInsets.all(32 * s),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_off_rounded,
                size: 44 * s, color: YtColors.textSecondary),
            SizedBox(height: 16 * s),
            Text("Couldn't load videos",
                style: YtText.heading(s, size: 17, weight: 500)),
            SizedBox(height: 8 * s),
            Text(
              message,
              textAlign: TextAlign.center,
              style: YtText.body(s, size: 13),
            ),
            SizedBox(height: 22 * s),
            YtRetryButton(onPressed: onRetry),
          ],
        ),
      ),
    );
  }
}

class YtRetryButton extends StatefulWidget {
  final VoidCallback onPressed;
  const YtRetryButton({super.key, required this.onPressed});

  @override
  State<YtRetryButton> createState() => _YtRetryButtonState();
}

class _YtRetryButtonState extends State<YtRetryButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final s = ytScale(MediaQuery.sizeOf(context).width);
    return FocusableActionDetector(
      autofocus: true,
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      onShowHoverHighlight: (v) => setState(() => _focused = v),
      actions: {
        ActivateIntent:
            CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onPressed()),
      },
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: EdgeInsets.symmetric(horizontal: 22 * s, vertical: 11 * s),
          decoration: BoxDecoration(
            color: _focused ? YtColors.textPrimary : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: _focused ? YtColors.focus : YtColors.chipBorder,
              width: 2,
            ),
          ),
          child: Text(
            'Retry',
            style: YtText.chip(s, selected: _focused),
          ),
        ),
      ),
    );
  }
}
