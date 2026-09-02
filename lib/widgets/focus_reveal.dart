import 'package:flutter/material.dart';

/// Scrolls a widget into view when it takes focus.
///
/// ## Why the app was unusable on a remote
///
/// Every card and button already used FocusableActionDetector, so everything
/// was focusable and the highlight moved correctly. What was missing is that
/// nothing followed it. Focus would step to the fourth poster in a row, the row
/// would not scroll, and the highlight was simply off-screen — the remote
/// appeared dead while it was in fact working perfectly on something nobody
/// could see.
///
/// ## showOnScreen, not Scrollable.ensureVisible
///
/// The rows are horizontal lists inside a vertical list, so revealing a card
/// means scrolling TWO viewports. `Scrollable.ensureVisible` only acts on the
/// nearest one, which fixes sideways movement and leaves vertical movement
/// broken. `RenderObject.showOnScreen` propagates up the render tree through
/// every enclosing viewport, which is precisely the nested case here.
mixin FocusReveal<T extends StatefulWidget> on State<T> {
  /// Call from an onFocusChange / onShowFocusHighlight handler.
  void revealOnFocus(bool hasFocus) {
    if (!hasFocus || !mounted) return;
    // After the frame: focus often arrives in the same frame as a rebuild, and
    // asking to scroll to a render object that has not been laid out yet does
    // nothing at all.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final box = context.findRenderObject();
      if (box == null) return;
      box.showOnScreen(
        // A little context on each side, so the focused item never sits flush
        // against the edge of the screen with the next one invisible. On a
        // remote that neighbour is the only clue that there is more to reach.
        rect: Rect.fromLTWH(-48, -48, box.paintBounds.width + 96,
            box.paintBounds.height + 96),
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }
}
