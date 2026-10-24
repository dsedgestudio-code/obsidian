import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../constants/app_colors.dart';
import '../../constants/catalog.dart';
import '../../widgets/content_row.dart';
import '../../widgets/continue_row.dart';
import '../../widgets/genre_row.dart';
import '../../widgets/top_bar.dart';
import 'row_list_screen.dart';
import 'row_specs.dart';
import 'my_list_screen.dart';
import 'search_screen.dart';
import 'settings_screen.dart';

/// Hosts the five tabs and the top bar.
class MoviesShell extends StatefulWidget {
  const MoviesShell({super.key});

  @override
  State<MoviesShell> createState() => _MoviesShellState();
}

class _MoviesShellState extends State<MoviesShell> {
  /// Tab indices, named because they are referenced from three places that are
  /// nowhere near each other — the body switch, the top bar's search button,
  /// and the "is this a row screen" test. Inserting My List at 3 silently
  /// pointed the search button at it, which is exactly the bug these prevent.
  /// The order must match ObsidianNavBar's item list.
  static const int _lastRowTab = 2;
  static const int _myListTab = 3;
  static const int _searchTab = 4;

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
    if (_provider != 'All' && _tab <= _lastRowTab) {
      final id = providerIds[_provider];
      if (id != null) {
        return RowListScreen(rows: providerRows(_provider, id));
      }
    }
    return switch (_tab) {
      0 => const RowListScreen(
          rows: homeRows,
          heroSource: trendingAll,
          header: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [ContinueRow(), GenreRow()],
          )),
      1 => const RowListScreen(rows: seriesRows),
      2 => const RowListScreen(rows: movieRows),
      _myListTab => const MyListScreen(),
      _searchTab => const SearchScreen(),
      _ => const SettingsScreen(),
    };
  }

  @override
  Widget build(BuildContext context) {
    final showTopBar = _tab <= _lastRowTab;

    return Scaffold(
      backgroundColor: AppColors.black,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // In a browser there is no remote Back key, so the section gets a
            // visible way back to the launcher on every tab.
            if (kIsWeb)
              Row(
                children: [
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: 'Back',
                    icon: const Icon(Icons.arrow_back, color: AppColors.white),
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                  if (showTopBar)
                    Expanded(
                      child: TopBar(
                        selectedProvider: _provider,
                        onProviderSelected: (p) =>
                            setState(() => _provider = p),
                        onSearch: () => setState(() => _tab = _searchTab),
                      ),
                    ),
                ],
              )
            else if (showTopBar)
              TopBar(
                selectedProvider: _provider,
                onProviderSelected: (p) => setState(() => _provider = p),
                onSearch: () => setState(() => _tab = _searchTab),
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
