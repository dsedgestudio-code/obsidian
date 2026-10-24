import 'dart:async';

import 'package:flutter/material.dart';

import '../../constants/yt_theme.dart';
import '../../models/yt_video.dart';
import '../../services/yt_repository.dart';
import '../../widgets/youtube/yt_chrome.dart';
import 'youtube_channel_screen.dart';
import 'youtube_home_screen.dart';
import 'youtube_player_screen.dart';
import '../../services/friendly_error.dart';

class YoutubeSearchScreen extends StatefulWidget {
  /// Run this search on open — Movies uses it for titles no source carries.
  final String? initialQuery;

  const YoutubeSearchScreen({super.key, this.initialQuery});

  @override
  State<YoutubeSearchScreen> createState() => _YoutubeSearchScreenState();
}

class _YoutubeSearchScreenState extends State<YoutubeSearchScreen> {
  static const _suggestions = [
    'lofi hip hop radio',
    'how to make bread',
    'space documentary',
    'guitar lessons',
    'cricket highlights',
  ];

  final _controller = TextEditingController();
  Timer? _debounce;
  Future<List<YtVideo>>? _results;
  String _query = '';

  @override
  void initState() {
    super.initState();
    final q = widget.initialQuery;
    if (q != null) _runNow(q);
  }

  @override
  void dispose() {
    // Mandatory per spec — a live timer firing into a disposed State is a
    // guaranteed crash on back navigation.
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  /// 800ms debounce, timer reset on every keystroke.
  ///
  /// Note this screen deliberately does NOT show local trigram hits first the
  /// way the Movies search does. The cached corpus here is the trending feed,
  /// which has nothing to do with what the user typed — that is exactly how
  /// "how to make shampoo" ended up returning Upma recipes. Searching YouTube
  /// means searching YouTube.
  void _onChanged(String value) {
    _debounce?.cancel();
    final q = value.trim();
    if (q.isEmpty) {
      setState(() {
        _query = '';
        _results = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 800), () {
      if (!mounted) return;
      setState(() {
        _query = q;
        _results = YtRepository.instance.search(q);
      });
    });
  }

  void _runNow(String value) {
    _debounce?.cancel();
    final q = value.trim();
    if (q.isEmpty) return;
    _controller.text = q;
    setState(() {
      _query = q;
      _results = YtRepository.instance.search(q);
    });
  }

  void _open(YtVideo v) => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => YoutubePlayerScreen(video: v)),
      );

  void _openChannel(YtVideo v) {
    if (v.channelId.isEmpty) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => YoutubeChannelScreen(
        channelId: v.channelId,
        fallbackName: v.channelName,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final s = ytScale(MediaQuery.sizeOf(context).width);

    return Scaffold(
      backgroundColor: YtColors.background,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              color: YtColors.topBar,
              padding: EdgeInsets.symmetric(horizontal: 12 * s, vertical: 8 * s),
              child: Row(
                children: [
                  YtIconButton(
                    icon: Icons.arrow_back,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  SizedBox(width: 10 * s),
                  Expanded(child: _searchField(s)),
                ],
              ),
            ),
            Expanded(child: _body(s)),
          ],
        ),
      ),
    );
  }

  Widget _searchField(double s) {
    return TextField(
      controller: _controller,
      autofocus: true,
      onChanged: _onChanged,
      onSubmitted: _runNow,
      style: YtText.title(s).copyWith(fontSize: 15 * s),
      cursorColor: YtColors.accent,
      decoration: InputDecoration(
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 16 * s, vertical: 11 * s),
        hintText: 'Search YouTube',
        hintStyle: YtText.meta(s).copyWith(fontSize: 15 * s),
        prefixIcon:
            Icon(Icons.search, size: 20 * s, color: YtColors.textSecondary),
        filled: true,
        fillColor: YtColors.background,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: const BorderSide(color: YtColors.chipBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: const BorderSide(color: YtColors.chipBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: const BorderSide(color: YtColors.focus, width: 2),
        ),
      ),
    );
  }

  Widget _body(double s) {
    if (_results == null) return _empty(s);

    return FutureBuilder<List<YtVideo>>(
      future: _results,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const YtCardSkeleton(count: 4);
        }
        if (snap.hasError) {
          return YtErrorState(
            message: friendlyError(snap.error),
            onRetry: () => _runNow(_query),
          );
        }
        final items = snap.data ?? const <YtVideo>[];
        if (items.isEmpty) {
          return YtErrorState(
            message: 'No results for "$_query".',
            onRetry: () => _runNow(_query),
          );
        }
        return YtVideoGrid(
          videos: items,
          onSelect: _open,
          onChannel: _openChannel,
        );
      },
    );
  }

  Widget _empty(double s) {
    return SingleChildScrollView(
      padding: EdgeInsets.all(20 * s),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Try searching for',
              style: YtText.heading(s, size: 15, weight: 500)),
          SizedBox(height: 14 * s),
          Wrap(
            spacing: 10 * s,
            runSpacing: 10 * s,
            children: [
              for (final term in _suggestions)
                YtChip(
                  label: term,
                  selected: false,
                  onSelected: () => _runNow(term),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
