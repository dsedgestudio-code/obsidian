import 'package:cached_network_image/cached_network_image.dart';
import 'package:cached_network_image_platform_interface/cached_network_image_platform_interface.dart'
    show ImageRenderMethodForWeb;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../../widgets/tappable.dart';

import '../../constants/api_constants.dart';
import '../../constants/app_colors.dart';
import '../../constants/app_theme.dart';
import '../../constants/layout.dart';
import '../../models/media_item.dart';
import '../../services/tmdb_service.dart';
import '../../services/my_list_service.dart';
import '../../services/settings_service.dart';
import '../../services/watch_history_service.dart';
import '../../models/yt_video.dart';
import '../../widgets/content_row.dart';
import '../../widgets/media_card.dart';
import '../../widgets/skeleton.dart';
import '../youtube/youtube_player_screen.dart';
import '../youtube/youtube_web_screen.dart';
import 'player_screen.dart';
import '../../web/open_tab.dart';
import '../../web/title_links.dart';
import '../../services/friendly_error.dart';

/// The whole screen is ONE request.
///
/// /{movie|tv}/{id}?append_to_response=credits,similar returns the title, its
/// cast, and its similar titles inline. There is no second call for the cast row
/// and no third for Similar Titles.
class DetailScreen extends StatefulWidget {
  final MediaItem item;

  const DetailScreen({super.key, required this.item});

  /// The route every title page opens with. Its name is the page's address
  /// in a browser (/title/tv/1399); Android ignores it.
  static Route<void> route(MediaItem item) => MaterialPageRoute(
    settings: RouteSettings(name: TitleLinks.path(item.mediaType, item.id)),
    builder: (_) => DetailScreen(item: item),
  );

  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  late final Future<MediaDetail> _future;

  /// Selection for series playback. Movies ignore both.
  int _season = 1;
  int _episode = 1;

  /// Audio track for THIS title, defaulting to the global preference.
  ///
  /// Per-title rather than global-only because the choice is per-title in
  /// practice: you want a Hollywood action film in Hindi and a Pakistani drama
  /// in its original Urdu, and a single global switch cannot express that.
  late String _lang = SettingsService.instance.preferredAudioLanguage;

  @override
  void initState() {
    super.initState();
    _future = TmdbService.instance.detail(
      widget.item.id,
      widget.item.isTv ? 'tv' : 'movie',
    );
    _applySaved();
    _check();
    _loadEpisodes(_season);
    _future.then((d) {
      _detail = d;
      if (mounted && _applySaved()) _selectionChanged();
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _episodeScroll.dispose();
    super.dispose();
  }

  /// The detail response, once it has arrived: a saved episode past the end
  /// of its season can only be resolved with the season lengths in hand.
  MediaDetail? _detail;

  final _episodeScroll = ScrollController();

  /// Takes season and episode from Continue Watching, if this series is in
  /// it. True when the selection changed.
  bool _applySaved() {
    final item = widget.item;
    if (!item.isTv || _viaMiruro(item)) return false;
    final saved = WatchHistoryService.instance.entryFor('tv', item.id);
    if (saved?.season == null) return false;
    var (s, e) = (saved!.season!, saved.episode ?? 1);
    // Finishing a season's last episode saves "episode n+1": that is episode
    // 1 of the next season, or the last episode while there is no next one.
    final seasons = _detail?.seasons ?? const <TvSeason>[];
    final cur = seasons.where((x) => x.seasonNumber == s).firstOrNull;
    if (cur != null && cur.episodeCount > 0 && e > cur.episodeCount) {
      (s, e) = seasons.any((x) => x.seasonNumber == s + 1)
          ? (s + 1, 1)
          : (s, cur.episodeCount);
    }
    if (s == _season && e == _episode) return false;
    _season = s;
    _episode = e;
    _onVidsrc = null;
    return true;
  }

  void _selectionChanged() {
    setState(() {});
    _check();
    _loadEpisodes(_season);
    WidgetsBinding.instance.addPostFrameCallback((_) => _revealEpisode());
  }

  /// Scrolls the episode strip to the selected episode, which after a resume
  /// can be far off to the right.
  void _revealEpisode() {
    if (!_episodeScroll.hasClients) return;
    final p = _episodeScroll.position;
    _episodeScroll.jumpTo(
      ((_episode - 1) * 160.0 - 20).clamp(0.0, p.maxScrollExtent),
    );
  }

  /// The Play label names what will play, so a restored episode is never a
  /// surprise.
  String get _playLabel {
    final item = widget.item;
    final resume =
        WatchHistoryService.instance.resumeAt(
          item.mediaType,
          item.id,
          season: _season,
          episode: _episode,
        ) !=
        null;
    final verb = resume ? '▶  Resume' : '▶  Play';
    return item.isTv && !_viaMiruro(item)
        ? '$verb  S$_season · E$_episode'
        : verb;
  }

  /// Whether vidsrc has the selected title/episode. Null until known, and
  /// null again if it could not be asked — only false changes anything.
  bool? _onVidsrc;

  /// Episode names and stills, per season, as each season is opened.
  final Map<int, List<TvEpisode>> _episodes = {};

  void _check() {
    final item = widget.item;
    if (_viaMiruro(item)) return;
    final s = _season, e = _episode;
    TmdbService.instance
        .vidsrcHas(item.id, item.isTv ? 'tv' : 'movie', season: s, episode: e)
        .then((v) {
          // A slow answer for an episode since deselected must not land.
          if (mounted && s == _season && e == _episode) {
            setState(() => _onVidsrc = v);
          }
        });
  }

  void _loadEpisodes(int season) {
    if (!widget.item.isTv || _episodes.containsKey(season)) return;
    TmdbService.instance
        .episodes(widget.item.id, season)
        .then((v) {
          if (!mounted) return;
          setState(() => _episodes[season] = v);
          WidgetsBinding.instance.addPostFrameCallback((_) => _revealEpisode());
        })
        // The number pills remain, so a failed call costs only the names.
        .catchError((_) {});
  }

  /// Pakistani dramas are on no embed source, but their channels post full
  /// episodes on YouTube — so a missing title gets a search there.
  void _searchYoutube(MediaItem item) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => YoutubeWebScreen(
          searchQuery: item.isTv
              ? '${item.title} episode $_episode'
              : '${item.title} full movie',
        ),
      ),
    );
  }

  static String? _cinemaNote(MediaItem item) {
    final date = item.releaseDate;
    if (date == null) return null;
    final days = DateTime.now().difference(date).inDays;
    if (days < 0) return 'Not released yet — there is nothing to play.';
    // ponytail: 60 days is a guess at the cinema window, not a fact per film.
    if (!item.isTv && days < 60) {
      return 'Still in cinemas — any copy online is likely a camera recording.';
    }
    return null;
  }

  /// Play always means the film. PlayerScreen shows the "no source configured"
  /// state itself when there is nothing to play — it never silently becomes a
  /// trailer, because a trailer is not the movie.
  void _play(MediaItem item) {
    WatchHistoryService.instance.record(
      item,
      season: item.isTv ? _season : null,
      episode: item.isTv ? _episode : null,
    );
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => PlayerScreen(
              mediaId: item.id,
              title: item.title,
              isTv: item.isTv,
              season: _season,
              episode: _episode,
              lang: _lang,
              // vidsrc said it has no copy, so start on the first backup.
              source: _onVidsrc == false ? 1 : 0,
            ),
          ),
        )
        // The player may have moved on to the next episode by itself.
        .then((_) {
          if (!mounted) return;
          if (_applySaved()) {
            _selectionChanged();
          } else {
            setState(() {}); // the Play label may now say Resume
          }
        });
  }

  /// Anime plays on Miruro in the app. A browser cannot show Miruro inside a
  /// page (X-Frame-Options: SAMEORIGIN), so on the web anime takes the normal
  /// season picker and Play path instead.
  static bool _viaMiruro(MediaItem item) => item.isAnime && !kIsWeb;

  /// Miruro's search for this title, full screen. Miruro has its own sub/dub
  /// toggle, server list and episode picker, so none of ours apply.
  void _watchAnime(MediaItem item) {
    WatchHistoryService.instance.record(item);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlayerScreen(
          mediaId: item.id,
          title: item.title,
          isTv: item.isTv,
          url: animeSearchTemplate.replaceAll(
            '{title}',
            Uri.encodeComponent(item.title),
          ),
          allowedHosts: animeHosts,
        ),
      ),
    );
  }

  /// A TMDB trailer key IS a YouTube video id, so it plays through the same
  /// native pipeline as the rest of the YouTube section — no WebView, and no
  /// API key, since that section now resolves streams through Piped/Innertube.
  void _playTrailer(MediaItem item, MediaDetail detail) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => YoutubePlayerScreen(
          video: YtVideo(
            videoId: detail.trailerKey!,
            title: '${item.title} — Trailer',
            thumbnailUrl: '',
            channelName: '',
            channelId: '',
            viewCount: '',
            uploadedDate: '',
            durationSeconds: 0,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.black,
      body: Stack(
        children: [
          FutureBuilder<MediaDetail>(
            future: _future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const DetailSkeleton();
              }
              if (snap.hasError) {
                return _error(friendlyError(snap.error));
              }
              return _content(snap.data!);
            },
          ),
          // In a browser there is no remote Back key, so the way out stays
          // on screen while the page scrolls, loads or fails. Android keeps
          // the arrow on the backdrop.
          if (kIsWeb)
            Positioned(
              top: 8,
              left: 8,
              child: SafeArea(
                child: IconButton(
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.black.withValues(alpha: 0.6),
                  ),
                  tooltip: 'Back',
                  icon: const Icon(Icons.arrow_back, color: AppColors.white),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _error(String message) => Center(
    child: Padding(
      padding: const EdgeInsets.all(30),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppText.body(size: 13, height: 1.5),
          ),
          const SizedBox(height: 16),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(
              'Back',
              style: AppText.body(size: 13, color: AppColors.red),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _content(MediaDetail d) {
    final item = d.item;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(child: _backdrop(item)),
        SliverToBoxAdapter(child: _meta(d)),
        if (d.cast.isNotEmpty) SliverToBoxAdapter(child: _castRow(d)),
        if (d.similar.isNotEmpty) SliverToBoxAdapter(child: _similarRow(d)),
        const SliverToBoxAdapter(child: SizedBox(height: 30)),
      ],
    );
  }

  Widget _backdrop(MediaItem item) {
    final size = MediaQuery.sizeOf(context);
    // Never taller than the backdrop's own 16:9. On a phone held upright 42%
    // of the height is nearly a square, and covering a square with a wide
    // picture crops it to a blown-up middle.
    final height = (size.height * 0.42)
        .clamp(0.0, size.width * 9 / 16)
        .toDouble();
    final url = backdropUrl(item.backdropPath) ?? posterUrl(item.posterPath);
    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (url != null)
            CachedNetworkImage(
              imageRenderMethodForWeb: ImageRenderMethodForWeb.HttpGet,
              imageUrl: url,
              fit: BoxFit.cover,
              memCacheWidth: 900,
              placeholder: (_, __) =>
                  const ColoredBox(color: AppColors.shimmerBase),
              errorWidget: (_, __, ___) =>
                  const ColoredBox(color: AppColors.shimmerBase),
            )
          else
            const ColoredBox(color: AppColors.shimmerBase),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: AppColors.heroScrim,
                stops: [0.3, 0.75, 1.0],
              ),
            ),
          ),
          if (!kIsWeb)
            Positioned(
              top: 8,
              left: 8,
              child: IconButton(
                icon: const Icon(Icons.arrow_back, color: AppColors.white),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
        ],
      ),
    );
  }

  Widget _meta(MediaDetail d) {
    final item = d.item;
    final cinemaNote = _cinemaNote(item);
    final bits = <String>[
      if (item.year != null) item.year!,
      if (d.runtimeMinutes != null) '${d.runtimeMinutes} min',
      if (d.episodeCount != null) '${d.episodeCount} episodes',
      if (item.rating > 0) '★ ${item.rating.toStringAsFixed(1)}',
      item.isTv ? 'Series' : 'Film',
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            item.title,
            style: AppText.heading(size: 26, weight: 600, letterSpacing: 0.8),
          ),
          const SizedBox(height: 8),
          Text(
            bits.join('   ·   '),
            style: AppText.body(size: 11, weight: 600),
          ),
          if (d.genreNames.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                for (final g in d.genreNames)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surface45,
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Text(
                      g,
                      style: AppText.body(
                        size: 9,
                        weight: 600,
                        color: AppColors.white,
                      ),
                    ),
                  ),
              ],
            ),
          ],
          // Series get a picker before the Play button, because Play needs to
          // know which episode it means.
          if (item.isTv && d.seasons.isNotEmpty && !_viaMiruro(item)) ...[
            const SizedBox(height: 20),
            _SeasonPicker(
              seasons: d.seasons,
              season: _season,
              episode: _episode,
              episodes: _episodes[_season],
              episodeScroll: _episodeScroll,
              onChanged: (s, e) {
                setState(() {
                  _season = s;
                  _episode = e;
                  _onVidsrc = null;
                });
                _check();
                _loadEpisodes(s);
              },
            ),
          ],
          if (_viaMiruro(item)) ...[
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.red,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
                onPressed: () => _watchAnime(item),
                child: Text(
                  '▶  Watch on Miruro',
                  style: AppText.body(
                    size: 14,
                    weight: 700,
                    color: AppColors.white,
                  ),
                ),
              ),
            ),
          ] else if (item.isTv) ...[
            // Series only: the movie link cannot carry a subtitle language.
            const SizedBox(height: 16),
            _AudioPicker(
              selected: _lang,
              onChanged: (v) => setState(() => _lang = v),
            ),
          ],
          const SizedBox(height: 14),
          _PlayRow(
            showPlay: !_viaMiruro(item),
            hasSource: SettingsService.instance.hasSource,
            playLabel: _playLabel,
            trailerKey: d.trailerKey,
            item: item,
            onPlay: () => _play(item),
            onTrailer: () => _playTrailer(item, d),
          ),
          // Browser only: Miruro cannot be shown inside a page, so anime plays
          // in the app's player and Miruro (for its sub/dub toggle) opens in
          // its own tab.
          if (kIsWeb && item.isAnime) ...[
            const SizedBox(height: 10),
            _PlayButton(
              label: 'Open on Miruro (sub/dub)',
              filled: false,
              onPressed: () => openInNewTab(
                animeSearchTemplate.replaceAll(
                  '{title}',
                  Uri.encodeComponent(item.title),
                ),
              ),
            ),
          ],
          if (_onVidsrc == false && !_viaMiruro(item)) ...[
            const SizedBox(height: 10),
            Text(
              'Not on Source 1. Play will try a backup source — or look for '
              'it on YouTube.',
              style: AppText.body(size: 10.5, height: 1.5, color: Colors.amber),
            ),
            const SizedBox(height: 8),
            _PlayButton(
              label: 'Search YouTube',
              filled: false,
              onPressed: () => _searchYoutube(item),
            ),
          ],
          if (cinemaNote != null) ...[
            const SizedBox(height: 10),
            Text(
              cinemaNote,
              style: AppText.body(size: 10.5, height: 1.5, color: Colors.amber),
            ),
          ],
          const SizedBox(height: 18),
          if (item.overview.isNotEmpty)
            Text(item.overview, style: AppText.body(size: 12.5, height: 1.6)),
        ],
      ),
    );
  }

  /// From credits.cast in the response we already have. No /credits call.
  Widget _castRow(MediaDetail d) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 10),
          child: Text('Cast', style: AppText.heading(size: 16, weight: 600)),
        ),
        SizedBox(
          height: 128,
          child: RowArrows(
            builder: (scroll) => ListView.separated(
              controller: scroll,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: d.cast.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                final c = d.cast[i];
                return SizedBox(
                  width: 74,
                  child: Column(
                    children: [
                      ClipOval(
                        child: SizedBox(
                          width: 60,
                          height: 60,
                          child: c.profilePath == null
                              ? const ColoredBox(color: AppColors.shimmerBase)
                              : CachedNetworkImage(
                                  imageRenderMethodForWeb:
                                      ImageRenderMethodForWeb.HttpGet,
                                  imageUrl: profileUrl(c.profilePath)!,
                                  fit: BoxFit.cover,
                                  memCacheWidth: 140,
                                  placeholder: (_, __) => const ColoredBox(
                                    color: AppColors.shimmerBase,
                                  ),
                                  errorWidget: (_, __, ___) => const ColoredBox(
                                    color: AppColors.shimmerBase,
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        c.name,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.body(
                          size: 9,
                          height: 1.3,
                          color: AppColors.white,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  /// From similar.results in the same response. No /similar call.
  Widget _similarRow(MediaDetail d) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 10),
          child: Text(
            'Similar Titles',
            style: AppText.heading(size: 16, weight: 600),
          ),
        ),
        SizedBox(
          height: Layout.cardHeight(MediaQuery.sizeOf(context).width),
          child: RowArrows(
            builder: (scroll) => ListView.separated(
              controller: scroll,
              scrollDirection: Axis.horizontal,
              // A focused card grows; the row must not cut it.
              clipBehavior: Clip.none,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: d.similar.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, i) => MediaCard(
                item: d.similar[i],
                onSelect: () => Navigator.of(
                  context,
                ).pushReplacement(DetailScreen.route(d.similar[i])),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PlayButton extends StatefulWidget {
  final String label;
  final bool filled;
  final VoidCallback onPressed;
  const _PlayButton({
    required this.label,
    required this.filled,
    required this.onPressed,
  });

  @override
  State<_PlayButton> createState() => _PlayButtonState();
}

class _PlayButtonState extends State<_PlayButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final filled = widget.filled;
    return FocusableActionDetector(
      autofocus: filled,
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      onShowHoverHighlight: (v) => setState(() => _focused = v),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => widget.onPressed(),
        ),
      },
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedScale(
          scale: _focused ? 1.05 : 1.0,
          duration: const Duration(milliseconds: 150),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 11),
            decoration: BoxDecoration(
              color: filled
                  ? AppColors.white
                  : AppColors.black.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(5),
              border: Border.all(
                color: _focused
                    ? AppColors.red
                    : (filled ? AppColors.white : AppColors.textSecondary),
                width: 2,
              ),
            ),
            child: Text(
              widget.label,
              style: AppText.body(
                size: 14,
                weight: 700,
                color: filled ? AppColors.black : AppColors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Subtitle language selector. It began as an AUDIO picker sending lang=,
/// which vidsrc ignores; ds_lang is the only language it takes, and that sets
/// subtitles. Labelled for what it does.
///
/// ## What this can and cannot promise
///
/// It does NOT know whether a Hindi dub of this title exists. Nothing does:
/// TMDB records the languages a film was MADE in, not the dubbed tracks that
/// were later produced for it, and no public API publishes that. So this sets
/// a request, not a guarantee — it feeds {lang} to the playback source, and
/// the source either has that track or serves its default.
///
/// That is why it is shown for every title rather than only where a dub is
/// "known" to exist: pretending to know would be worse than letting you try.
/// Sources that ignore {lang} entirely behave exactly as before.
///
/// Free Films is the one place in the app where Hindi and Urdu audio IS a
/// fact rather than a request — Archive.org indexes a language field, and
/// those shelves query it directly.
class _AudioPicker extends StatelessWidget {
  final String selected;
  final ValueChanged<String> onChanged;

  const _AudioPicker({required this.selected, required this.onChanged});

  static const List<(String code, String label)> _options = [
    ('en', 'English'),
    ('hi', 'हिन्दी'),
  ];

  @override
  Widget build(BuildContext context) {
    final s = SettingsService.instance;
    // Shown even when the template cannot use it, with the reason. Hiding it
    // would be the same trap the season picker had: a feature that is present
    // but silently inert, and no way to tell from the screen why.
    final usable = (s.sourceTemplate + s.tvTemplate).contains('ds_lang={lang}');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'SUBTITLES',
          style: AppText.body(size: 9, weight: 700, letterSpacing: 1.6),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final (code, label) in _options)
              _LangChip(
                label: label,
                active: selected == code,
                onTap: () => onChanged(code),
              ),
          ],
        ),
        if (!usable) ...[
          const SizedBox(height: 8),
          Text(
            'Your source template has no ds_lang={lang}, so this does nothing. '
            'Settings → Playback — e.g. …/{type}/{id}?ds_lang={lang}. '
            '(An old lang={lang} is ignored by vidsrc.)',
            style: AppText.body(size: 10.5, height: 1.5, color: Colors.amber),
          ),
        ],
      ],
    );
  }
}

class _LangChip extends StatefulWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _LangChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  State<_LangChip> createState() => _LangChipState();
}

class _LangChipState extends State<_LangChip> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return FocusableActionDetector(
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      onShowHoverHighlight: (v) => setState(() => _focused = v),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => widget.onTap(),
        ),
      },
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: widget.active ? AppColors.red : AppColors.surface45,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: _focused ? AppColors.white : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Text(
            widget.label,
            style: AppText.body(
              size: 12,
              weight: widget.active ? 700 : 500,
              color: widget.active ? AppColors.white : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

/// Play, plus a Trailer button when both a stream source and a trailer exist.
/// With no source configured, Play IS the trailer, so there is one button and no
/// dead end.
class _PlayRow extends StatelessWidget {
  /// False for anime, whose play button is Miruro's, above this row.
  final bool showPlay;
  final bool hasSource;
  final String playLabel;
  final String? trailerKey;
  final MediaItem item;
  final VoidCallback onPlay;
  final VoidCallback onTrailer;

  const _PlayRow({
    this.showPlay = true,
    required this.hasSource,
    required this.playLabel,
    required this.trailerKey,
    required this.item,
    required this.onPlay,
    required this.onTrailer,
  });

  @override
  Widget build(BuildContext context) {
    // Play means the film. If no source is configured it says so plainly rather
    // than silently substituting a trailer — a trailer is not the movie, and a
    // button that pretends otherwise is worse than one that admits the gap.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // A Wrap, not a Row: three buttons do not fit side by side on a phone
        // held upright, and the last one ran off the edge.
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            if (showPlay)
              _PlayButton(
                label: hasSource ? playLabel : '▶  Play  ·  no source',
                filled: hasSource,
                onPressed: onPlay,
              ),
            if (trailerKey != null)
              _PlayButton(
                label: 'Trailer',
                filled: false,
                onPressed: onTrailer,
              ),
            // Rebuilt from the service rather than local state, so the label is
            // right whichever screen the item was last toggled from — the hero
            // banner has the same control.
            ListenableBuilder(
              listenable: MyListService.instance,
              builder: (context, _) {
                final saved = MyListService.instance.contains(item);
                return _PlayButton(
                  label: saved ? '✓  My List' : '＋  My List',
                  filled: false,
                  onPressed: () => MyListService.instance.toggle(item),
                );
              },
            ),
          ],
        ),
        if (!hasSource && showPlay) ...[
          const SizedBox(height: 8),
          Text(
            'No stream source set. Settings → Playback, or watch a full film '
            'in Free Films / My Media.',
            style: AppText.body(size: 10.5, height: 1.5),
          ),
        ],
      ],
    );
  }
}

/// Season and episode selector, shown for series only.
///
/// Everything here comes from the detail response already fetched — TMDB puts a
/// `seasons` array on /tv/{id} — so the picker adds no network call. It exists
/// because {season} and {episode} were substituting into every source URL as
/// 1/1, which meant every series played its pilot forever.
class _SeasonPicker extends StatelessWidget {
  final List<TvSeason> seasons;
  final int season;
  final int episode;

  /// Names and stills for [season], once loaded. Null shows number pills.
  final List<TvEpisode>? episodes;
  final void Function(int season, int episode) onChanged;
  final ScrollController episodeScroll;

  const _SeasonPicker({
    required this.seasons,
    required this.episodeScroll,
    required this.season,
    required this.episode,
    required this.onChanged,
    this.episodes,
  });

  TvSeason get _current => seasons.firstWhere(
    (s) => s.seasonNumber == season,
    orElse: () => seasons.first,
  );

  /// Whether the active TV template can actually express this selection.
  ///
  /// Without {episode} in the template, picking one changes nothing: the URL
  /// comes out identical and the source plays its own default, which reads as
  /// "the picker is dead". It was silent before; now it says so.
  bool get _templateUsesEpisode =>
      SettingsService.instance.tvTemplate.contains('{episode}');

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!_templateUsesEpisode) ...[
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 18),
            decoration: BoxDecoration(
              color: AppColors.surface45.withValues(alpha: 0.22),
              borderRadius: BorderRadius.circular(6),
              border: const Border(
                left: BorderSide(color: AppColors.red, width: 2),
              ),
            ),
            child: Text(
              'Your TV source template has no {season}/{episode}, so this '
              'picker cannot change what plays.\n'
              'Settings → Playback → TV source, e.g. '
              '…/embed/tv/{id}/{season}/{episode}',
              style: AppText.body(size: Layout.meta(w) * 0.95, height: 1.55),
            ),
          ),
        ],
        _label('SEASON', w),
        const SizedBox(height: 10),
        SizedBox(
          height: 40,
          child: RowArrows(
            builder: (scroll) => ListView.separated(
              controller: scroll,
              scrollDirection: Axis.horizontal,
              itemCount: seasons.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) => _Pill(
                label: '${seasons[i].seasonNumber}',
                selected: seasons[i].seasonNumber == season,
                // Changing season resets to episode 1 — episode 9 of a season
                // with 6 episodes is a guaranteed dead link.
                onTap: () => onChanged(seasons[i].seasonNumber, 1),
              ),
            ),
          ),
        ),
        const SizedBox(height: 18),
        _label('EPISODE  ·  ${_current.episodeCount} total', w),
        const SizedBox(height: 10),
        if (episodes case final eps? when eps.isNotEmpty)
          SizedBox(
            height: 116,
            child: RowArrows(
              controller: episodeScroll,
              builder: (scroll) => ListView.separated(
                controller: scroll,
                scrollDirection: Axis.horizontal,
                itemCount: eps.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, i) => _EpisodeCard(
                  episode: eps[i],
                  selected: eps[i].number == episode,
                  onTap: () => onChanged(season, eps[i].number),
                ),
              ),
            ),
          )
        else
          SizedBox(
            height: 40,
            child: RowArrows(
              builder: (scroll) => ListView.separated(
                controller: scroll,
                scrollDirection: Axis.horizontal,
                itemCount: _current.episodeCount,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (_, i) => _Pill(
                  label: '${i + 1}',
                  selected: i + 1 == episode,
                  onTap: () => onChanged(season, i + 1),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _label(String text, double w) => Row(
    children: [
      Container(width: 16, height: 2, color: AppColors.red),
      const SizedBox(width: 10),
      Text(
        text,
        style: AppText.body(
          size: Layout.meta(w) * 0.92,
          weight: 700,
          letterSpacing: 2.2,
          color: AppColors.textSecondary,
        ),
      ),
    ],
  );
}

/// One episode: its still, number and name. Tapping selects it for Play.
class _EpisodeCard extends StatelessWidget {
  final TvEpisode episode;
  final bool selected;
  final VoidCallback onTap;

  const _EpisodeCard({
    required this.episode,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final url = stillUrl(episode.stillPath);
    return Tappable(
      onTap: onTap,
      child: SizedBox(
        width: 150,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              height: 84,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: AppColors.shimmerBase,
                borderRadius: BorderRadius.circular(4),
              ),
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: selected ? AppColors.red : Colors.transparent,
                  width: 2,
                ),
              ),
              child: url == null
                  ? null
                  : CachedNetworkImage(
                      imageRenderMethodForWeb: ImageRenderMethodForWeb.HttpGet,
                      imageUrl: url,
                      width: 150,
                      fit: BoxFit.cover,
                      memCacheWidth: 300,
                      errorWidget: (_, __, ___) => const SizedBox(),
                    ),
            ),
            const SizedBox(height: 6),
            Text(
              '${episode.number}. ${episode.name}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.body(
                size: 10.5,
                weight: selected ? 700 : 500,
                color: selected ? AppColors.white : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Pill extends StatefulWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _Pill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_Pill> createState() => _PillState();
}

class _PillState extends State<_Pill> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final selected = widget.selected;

    return FocusableActionDetector(
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      onShowHoverHighlight: (v) => setState(() => _focused = v),
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) => widget.onTap(),
        ),
      },
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          constraints: const BoxConstraints(minWidth: 46),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: selected ? AppColors.red : Colors.transparent,
            borderRadius: BorderRadius.circular(3),
            border: Border.all(
              color: _focused
                  ? AppColors.white
                  : (selected
                        ? AppColors.red
                        : AppColors.white.withValues(alpha: 0.24)),
              width: 2,
            ),
          ),
          child: Text(
            widget.label,
            style: AppText.body(
              size: Layout.body(w) * 0.9,
              weight: 700,
              color: selected ? AppColors.white : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
