import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../constants/app_theme.dart';
import '../constants/layout.dart';

/// One line of the launcher marquee.
///
/// The whole design rests on one idea: the focused row owns the screen and the
/// others get out of its way. Nothing here is decoration — the number is a live
/// remote shortcut, the rule is the focus indicator, and the description only
/// exists for the row you are actually on. Everything animates from an
/// already-visible default, so there is no entrance flash on a weak GPU.
class MarqueeItem extends StatefulWidget {
  final int ordinal;
  final String title;
  final String description;
  final Color accent;
  final bool autofocus;
  final VoidCallback onSelect;

  const MarqueeItem({
    super.key,
    required this.ordinal,
    required this.title,
    required this.description,
    required this.accent,
    required this.autofocus,
    required this.onSelect,
  });

  @override
  State<MarqueeItem> createState() => MarqueeItemState();
}

class MarqueeItemState extends State<MarqueeItem> {
  bool _focused = false;
  bool _pressed = false;

  /// Called by the parent when a remote number key targets this row, so it
  /// deliberately shadows nothing in State — the name is part of the public
  /// surface of MarqueeItemState.
  Future<void> activateItem() async {
    setState(() => _pressed = true);
    await Future<void>.delayed(const Duration(milliseconds: 90));
    if (mounted) setState(() => _pressed = false);
    widget.onSelect();
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final focused = _focused;

    return FocusableActionDetector(
      autofocus: widget.autofocus,
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      onShowHoverHighlight: (v) => setState(() => _focused = v),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
          activateItem();
          return null;
        }),
      },
      child: GestureDetector(
        onTap: activateItem,
        child: AnimatedSlide(
          // A small lateral shift, not a scale. Scaling text on Skia resamples
          // the glyph raster every frame; translating it does not.
          offset: Offset(focused ? 0.012 : 0, 0),
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            // Unfocused rows recede rather than disappear. This is the move
            // that makes one row read as the subject of the screen.
            opacity: focused ? 1.0 : 0.34,
            duration: const Duration(milliseconds: 200),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: Layout.isCompact(w) ? 8 : 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _ordinal(w, focused),
                  SizedBox(width: Layout.isCompact(w) ? 18 : 30),
                  _rule(w, focused),
                  SizedBox(width: Layout.isCompact(w) ? 18 : 30),
                  Expanded(child: _titleBlock(w, focused)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Not an eyebrow and not ornament: pressing this digit on the remote opens
  /// this section. It earns its place by being the shortcut it displays.
  Widget _ordinal(double w, bool focused) {
    return SizedBox(
      width: Layout.displayM(w) * 1.3,
      child: Text(
        widget.ordinal.toString().padLeft(2, '0'),
        textAlign: TextAlign.right,
        style: AppText.heading(
          size: Layout.displayM(w) * 0.62,
          weight: 500,
          color: focused ? widget.accent : AppColors.textSecondary,
          letterSpacing: 1,
        ),
      ),
    );
  }

  Widget _rule(double w, bool focused) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      width: focused ? (Layout.isCompact(w) ? 34 : 62) : 14,
      height: 2,
      color: focused ? widget.accent : AppColors.textSecondary,
    );
  }

  Widget _titleBlock(double w, bool focused) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.title.toUpperCase(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.heading(
            size: _pressed ? Layout.displayL(w) * 0.97 : Layout.displayL(w),
            weight: 500,
            color: AppColors.white,
            letterSpacing: Layout.isCompact(w) ? 3 : 6,
            height: 1.05,
          ),
        ),
        // Description belongs to the focused row alone. Showing it on all four
        // would turn a marquee back into a list of equal cards.
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topLeft,
          child: focused
              ? Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    widget.description,
                    style: AppText.body(
                      size: Layout.meta(w),
                      weight: 600,
                      letterSpacing: 2.4,
                      color: AppColors.textSecondary,
                    ),
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
      ],
    );
  }
}
