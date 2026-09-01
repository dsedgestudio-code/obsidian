import 'package:flutter/material.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_theme.dart';
import '../../constants/layout.dart';
import '../../models/media_item.dart';
import '../../services/my_list_service.dart';
import '../../services/tmdb_service.dart';
import '../../widgets/media_card.dart';
import '../../widgets/skeleton.dart';
import 'detail_screen.dart';

/// My List.
///
/// The saved set is ids, not snapshots — see [MyListService] — so opening this
/// screen means rehydrating each one against TMDB. Those calls are almost
/// always free: anything saved was saved from a row or a detail screen, and
/// TmdbService caches by path, so the entries are usually already in memory.
///
/// Failed lookups are dropped rather than shown as broken cards. A title
/// removed from TMDB, or a network blip on one of several requests, should not
/// put a grey rectangle in the middle of someone's saved list.
class MyListScreen extends StatefulWidget {
  const MyListScreen({super.key});

  @override
  State<MyListScreen> createState() => _MyListScreenState();
}

class _MyListScreenState extends State<MyListScreen> {
  late Future<List<MediaItem>> _future;

  /// The id list this future was built from. Compared on rebuild so that
  /// toggling an item somewhere else re-resolves, while an unrelated rebuild
  /// (a focus change, a theme rebuild from the root ListenableBuilder) does
  /// not re-fetch the whole list.
  late List<String> _builtFrom;

  @override
  void initState() {
    super.initState();
    _rebuild();
  }

  void _rebuild() {
    _builtFrom = MyListService.instance.ids;
    _future = _resolve(_builtFrom);
  }

  @override
  void didUpdateWidget(MyListScreen old) {
    super.didUpdateWidget(old);
    final now = MyListService.instance.ids;
    if (now.length != _builtFrom.length ||
        !List.generate(now.length, (i) => now[i] == _builtFrom[i])
            .every((e) => e)) {
      setState(_rebuild);
    }
  }

  Future<List<MediaItem>> _resolve(List<String> ids) async {
    // In parallel. Serially this would be one round trip per saved title, which
    // on a slow TV connection is the difference between instant and a spinner.
    final results = await Future.wait(
      ids.map((key) async {
        final parsed = MyListService.parseKey(key);
        if (parsed == null) return null;
        try {
          final d = await TmdbService.instance.detail(parsed.$2, parsed.$1);
          return d.item;
        } catch (_) {
          return null;
        }
      }),
    );
    return results.whereType<MediaItem>().toList();
  }

  void _open(MediaItem item) {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => DetailScreen(item: item)))
        // Coming back from a detail screen is the one moment the list is most
        // likely to have changed, because removing is done from in there.
        .then((_) {
      if (mounted) setState(_rebuild);
    });
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;

    if (MyListService.instance.length == 0) return const _Empty();

    return FutureBuilder<List<MediaItem>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          // Sized to the saved count, so the skeleton is the shape of the real
          // answer instead of a generic grid that then reflows under it.
          return GridSkeleton(count: MyListService.instance.length);
        }
        final items = snap.data ?? const <MediaItem>[];
        if (items.isEmpty) return const _Empty();

        // Same delegate as Search on purpose. Two grids of posters that lay out
        // differently is the kind of thing nobody can name but everybody feels.
        return GridView.builder(
          padding:
              EdgeInsets.fromLTRB(Layout.gutter(w), 8, Layout.gutter(w), 24),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: Layout.gridColumns(w),
            childAspectRatio: 0.52,
            crossAxisSpacing: Layout.rowGap(w),
            mainAxisSpacing: 16,
          ),
          itemCount: items.length,
          itemBuilder: (_, i) => MediaCard(
            item: items[i],
            onSelect: () => _open(items[i]),
          ),
        );
      },
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.bookmark_border_rounded,
                color: AppColors.red, size: 46),
            const SizedBox(height: 18),
            Text('Nothing saved yet',
                style: AppText.heading(size: 20, weight: 600)),
            const SizedBox(height: 10),
            Text(
              'Open any film or series and press Add to My List. '
              'What you save shows up here.',
              textAlign: TextAlign.center,
              style: AppText.body(size: 13, height: 1.6),
            ),
          ],
        ),
      ),
    );
  }
}
