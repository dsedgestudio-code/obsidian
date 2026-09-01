import 'package:flutter/material.dart';

import '../../constants/app_colors.dart';
import '../../constants/catalog.dart';
import '../../widgets/content_row.dart';
import '../../widgets/top_bar.dart';
import 'row_list_screen.dart';
import 'row_specs.dart';
import 'search_screen.dart';
import 'settings_screen.dart';

/// Hosts the five tabs and the top bar.
class MoviesShell extends StatefulWidget {
  const MoviesShell({super.key});

  @override
  State<MoviesShell> createState() => _MoviesShellState();
}

class _MoviesShellState extends State<MoviesShell> {
  int _tab = 0;
  String _provider = 'All';

  /// Only the current tab is built.
  ///
  /// An IndexedStack would keep all five alive to preserve scroll position, but
  /// that is five screens of decoded posters resident at once on a device we are
  /// budgeting at 1GB. Rebuilding is nearly free anyway: every row's data is
  /// already in TmdbService's cache, so switching tabs costs zero calls and the
  /// content is there on the first frame. Scroll position resets — that is the
  /// price, and it is the right one on this hardware.
  ///
  /// ponytail: swap to IndexedStack if the TV turns out to have 2GB and losing
  /// scroll position annoys more than the memory does.
  Widget get _body {
    if (_provider != 'All' && _tab <= 2) {
      final id = providerIds[_provider];
      if (id != null) {
        return RowListScreen(rows: providerRows(_provider, id));
      }
    }
    return switch (_tab) {
      0 => const RowListScreen(rows: homeRows, heroSource: trendingAll),
      1 => const RowListScreen(rows: seriesRows),
      2 => const RowListScreen(rows: movieRows),
      3 => const SearchScreen(),
      _ => const SettingsScreen(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final showTopBar = _tab <= 2;

    return Scaffold(
      backgroundColor: AppColors.black,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            if (showTopBar)
              TopBar(
                selectedProvider: _provider,
                onProviderSelected: (p) => setState(() => _provider = p),
                onSearch: () => setState(() => _tab = 3),
              ),
            Expanded(
              // Keyed so switching tabs (or provider) tears down the old row
              // list rather than trying to reuse its element tree.
              child: KeyedSubtree(
                key: ValueKey('$_tab-$_provider'),
                child: _body,
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: ObsidianNavBar(
        index: _tab,
        onTap: (i) => setState(() => _tab = i),
      ),
    );
  }
}

/// Re-exported so row_specs' RowSpec type is visible to importers of this file.
typedef ShellRowSpec = RowSpec;
