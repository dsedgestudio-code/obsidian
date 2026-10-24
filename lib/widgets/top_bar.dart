

import 'package:flutter/material.dart';

import '../constants/app_colors.dart';
import '../constants/app_theme.dart';
import '../constants/layout.dart';
import 'focus_reveal.dart';
import '../constants/catalog.dart';

/// Top bar: wordmark left, provider chips centre, search right.
class TopBar extends StatelessWidget {
  final String? selectedProvider;
  final ValueChanged<String> onProviderSelected;
  final VoidCallback onSearch;

  const TopBar({
    super.key,
    required this.selectedProvider,
    required this.onProviderSelected,
    required this.onSearch,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 4),
      child: Row(
        children: [
          Text(
            'OBSIDIAN',
            style: AppText.heading(size: 16, weight: 600, letterSpacing: 4),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: SizedBox(
              height: 30,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final entry in providerIds.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ProviderChip(
                        label: entry.key,
                        // A chip with no configured id renders disabled rather
                        // than firing a query that returns nothing.
                        enabled: entry.key == 'All' || entry.value != null,
                        selected: (selectedProvider ?? 'All') == entry.key,
                        onSelected: () => onProviderSelected(entry.key),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          _IconAction(icon: Icons.search, onPressed: onSearch),
        ],
      ),
    );
  }
}

class ProviderChip extends StatefulWidget {
  final String label;
  final bool selected;
  final bool enabled;
  final VoidCallback onSelected;

  const ProviderChip({
    super.key,
    required this.label,
    required this.selected,
    required this.enabled,
    required this.onSelected,
  });

  @override
  State<ProviderChip> createState() => _ProviderChipState();
}

class _ProviderChipState extends State<ProviderChip>
    with FocusReveal<ProviderChip> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.selected;
    final enabled = widget.enabled;

    return FocusableActionDetector(
      enabled: enabled,
      onFocusChange: revealOnFocus,
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      onShowHoverHighlight: (v) => setState(() => _focused = v),
      actions: {
        ActivateIntent:
            CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onSelected()),
      },
      child: GestureDetector(
        onTap: enabled ? widget.onSelected : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          // An outline at rest and a red fill when chosen: the old tinted
          // fill made every chip read as half-selected.
          decoration: BoxDecoration(
            color: selected ? AppColors.red : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _focused
                  ? AppColors.white
                  : selected
                      ? AppColors.red
                      : AppColors.white.withValues(alpha: 0.18),
              width: 1.5,
            ),
          ),
          child: Text(
            widget.label,
            style: AppText.body(
              size: 11,
              weight: selected ? 700 : 600,
              letterSpacing: 0.3,
              color: !enabled
                  ? AppColors.textSecondary.withValues(alpha: 0.35)
                  : selected || _focused
                      ? AppColors.white
                      : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _IconAction extends StatefulWidget {
  final IconData icon;
  final VoidCallback onPressed;

  const _IconAction({required this.icon, required this.onPressed});

  @override
  State<_IconAction> createState() => _IconActionState();
}

class _IconActionState extends State<_IconAction>
    with FocusReveal<_IconAction> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return FocusableActionDetector(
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
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.all(7),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _focused ? AppColors.red : Colors.transparent,
          ),
          child: Icon(widget.icon, size: 20, color: AppColors.white),
        ),
      ),
    );
  }
}

/// Bottom navigation. Custom-drawn, translucent with a blur — not the default
/// Flutter BottomNavigationBar styling.
class ObsidianNavBar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;

  const ObsidianNavBar({super.key, required this.index, required this.onTap});

  /// Order matters — these indices are the tab numbers MoviesShell switches
  /// on, and the top bar only shows for the first three.
  static const _items = [
    (Icons.home_rounded, 'Home'),
    (Icons.live_tv_rounded, 'Series'),
    (Icons.movie_rounded, 'Movies'),
    (Icons.bookmark_rounded, 'My List'),
    (Icons.search_rounded, 'Search'),
    (Icons.settings_rounded, 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;

    // The BackdropFilter that used to be here is gone on two counts: a live
    // gaussian blur over a full-width bar is the single most expensive thing
    // this app could ask a Mali-class GPU to do every frame, and it was
    // decoration — nothing scrolls under the bar that benefits from seeing
    // through it. A gradient reads the same and costs a fill.
    return Container(
      height: Layout.isCompact(w) ? 62 : 78,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.black.withValues(alpha: 0.0),
            AppColors.black.withValues(alpha: 0.92),
            AppColors.black,
          ],
          stops: const [0.0, 0.42, 1.0],
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          for (var i = 0; i < _items.length; i++)
            _NavItem(
              icon: _items[i].$1,
              label: _items[i].$2,
              active: i == index,
              onTap: () => onTap(i),
            ),
        ],
      ),
    );
  }
}

class _NavItem extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem>
    with FocusReveal<_NavItem> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;

    // Three distinct states, not two. Focus is where the remote is; active is
    // which tab you are on. Collapsing them — which the old version did — means
    // you cannot tell where the D-pad has landed while browsing a tab.
    final color = _focused
        ? AppColors.white
        : (widget.active ? AppColors.red : AppColors.textSecondary);

    return FocusableActionDetector(
      onFocusChange: revealOnFocus,
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      onShowHoverHighlight: (v) => setState(() => _focused = v),
      actions: {
        ActivateIntent:
            CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onTap()),
      },
      child: GestureDetector(
        // The whole item answers, not just the icon and the label: the gaps
        // between them were dead to a click or tap.
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
              horizontal: Layout.isCompact(w) ? 8 : 18, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // The focus ring is the rule ABOVE, matching the rule motif used
              // by launcher rows and section headers.
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOutCubic,
                height: 2,
                width: _focused ? 34 : (widget.active ? 22 : 0),
                color: _focused ? AppColors.white : AppColors.red,
                margin: const EdgeInsets.only(bottom: 10),
              ),
              Icon(widget.icon, size: Layout.body(w) * 1.35, color: color),
              const SizedBox(height: 6),
              Text(
                widget.label.toUpperCase(),
                style: AppText.body(
                  size: Layout.meta(w) * 0.82,
                  weight: widget.active || _focused ? 700 : 500,
                  letterSpacing: 1.6,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
