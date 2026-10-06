import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import 'focus_reveal.dart';

/// Touch and remote in one: a tap or the remote's OK both run [onTap], and
/// focus draws a white outline and scrolls the widget into view.
///
/// For controls that were built tap-only for the phone. A bare GestureDetector
/// cannot take focus, so on a remote it simply does not exist.
class Tappable extends StatefulWidget {
  final VoidCallback? onTap;
  final double radius;
  final Widget child;

  const Tappable({
    super.key,
    required this.onTap,
    required this.child,
    this.radius = 4,
  });

  @override
  State<Tappable> createState() => _TappableState();
}

class _TappableState extends State<Tappable> with FocusReveal<Tappable> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return FocusableActionDetector(
      enabled: widget.onTap != null,
      onFocusChange: revealOnFocus,
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => widget.onTap?.call(),
        ),
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            border: Border.all(
              color: _focused ? AppColors.white : Colors.transparent,
              width: 2,
            ),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
