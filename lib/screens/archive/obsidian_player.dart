import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_theme.dart';
import '../../services/audio_boost.dart';
import '../../services/friendly_error.dart';

/// Obsidian's own player.
///
/// ExoPlayer under the hood via video_player, chosen over an mpv-based package
/// because hardware decode and a small memory footprint matter more on a 1GB
/// TV than exotic format support. Everything above it — controls, seek, gain —
/// is ours.
enum PlayerSource {
  /// An http(s) URL — Internet Archive, or your configured stream source.
  network,

  /// An Android content:// URI from the system file picker.
  ///
  /// This is the one that matters for local files: handing the picker's
  /// content URI straight to ExoPlayer streams the file in place. Asking the
  /// picker for a File path instead makes it COPY the whole thing into app
  /// cache first — a 2GB film on a TV with 2.96GB free would fail, slowly.
  contentUri,

  /// A real filesystem path.
  file,
}

class ObsidianPlayer extends StatefulWidget {
  final String url;
  final String title;
  final String subtitle;
  final PlayerSource source;

  const ObsidianPlayer({
    super.key,
    required this.url,
    required this.title,
    this.subtitle = '',
    this.source = PlayerSource.network,
  });

  @override
  State<ObsidianPlayer> createState() => _ObsidianPlayerState();
}

class _ObsidianPlayerState extends State<ObsidianPlayer> {
  VideoPlayerController? _controller;
  String? _error;

  bool _controlsVisible = true;
  Timer? _hideTimer;

  double _volume = 1.0;
  double _boostDb = 0;
  double _speed = 1.0;
  bool _fill = false;

  static const _boostMaxDb = 15.0;

  @override
  void initState() {
    super.initState();
    // The rest of the app follows the device; a film does not. It is held
    // sideways for as long as this screen is up, and released in dispose.
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    _open();
  }

  Future<void> _open() async {
    final c = switch (widget.source) {
      PlayerSource.network =>
        VideoPlayerController.networkUrl(Uri.parse(widget.url)),
      PlayerSource.contentUri =>
        VideoPlayerController.contentUri(Uri.parse(widget.url)),
      PlayerSource.file => VideoPlayerController.file(File(widget.url)),
    };
    _controller = c;
    try {
      await c.initialize();
      await c.setVolume(_volume);
      await c.play();
      if (mounted) setState(() {});
      _scheduleHide();
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not play this file.\n${friendlyError(e)}');
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _controller?.dispose();
    // All four is what the manifest's fullUser means, so this hands the
    // screen back to the device rather than to some third setting.
    SystemChrome.setPreferredOrientations(DeviceOrientation.values);
    // A global audio effect left enabled would keep boosting the TV's other
    // apps after we are gone.
    AudioBoost.release();
    super.dispose();
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _controlsVisible = false);
    });
  }

  void _wake() {
    if (!_controlsVisible) setState(() => _controlsVisible = true);
    _scheduleHide();
  }

  void _togglePlay() {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    setState(() => c.value.isPlaying ? c.pause() : c.play());
    _wake();
  }

  void _seekBy(int seconds) {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    final target = c.value.position + Duration(seconds: seconds);
    final max = c.value.duration;
    c.seekTo(target < Duration.zero
        ? Duration.zero
        : (target > max ? max : target));
    _wake();
  }

  Future<void> _setBoost(double db) async {
    setState(() => _boostDb = db);
    final ok = await AudioBoost.setGainDb(db);
    if (!ok && db > 0 && mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.surface65,
          content: Text(
            'This TV\'s ROM refused the audio effect. Volume still works.',
            style: AppText.body(size: 12, color: AppColors.white),
          ),
        ),
      );
    }
    _wake();
  }

  /// Remote-first: arrows seek, up/down wake the controls, OK toggles play.
  KeyEventResult _onKey(FocusNode _, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    switch (event.logicalKey) {
      case LogicalKeyboardKey.arrowLeft:
        _seekBy(-10);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.arrowRight:
        _seekBy(10);
        return KeyEventResult.handled;
      case LogicalKeyboardKey.space:
      case LogicalKeyboardKey.enter:
      case LogicalKeyboardKey.select:
        _togglePlay();
        return KeyEventResult.handled;
      default:
        _wake();
        return KeyEventResult.ignored;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    return Scaffold(
      backgroundColor: AppColors.black,
      body: Focus(
        autofocus: true,
        onKeyEvent: _onKey,
        // In a browser the controls (and the back arrow in them) come back
        // when the mouse moves, as on any web player; a TV has no mouse.
        child: MouseRegion(
          onHover: kIsWeb ? (_) => _wake() : null,
          child: GestureDetector(
          onTap: _wake,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (_error != null)
                _errorView()
              else if (c == null || !c.value.isInitialized)
                const Center(
                    child: CircularProgressIndicator(color: AppColors.red))
              else
                Center(
                  child: _fill
                      ? SizedBox.expand(
                          child: FittedBox(
                            fit: BoxFit.cover,
                            child: SizedBox(
                              width: c.value.size.width,
                              height: c.value.size.height,
                              child: VideoPlayer(c),
                            ),
                          ),
                        )
                      : AspectRatio(
                          aspectRatio: c.value.aspectRatio,
                          child: VideoPlayer(c),
                        ),
                ),
              if (_controlsVisible) _controls(c),
            ],
          ),
        ),
        ),
      ),
    );
  }

  Widget _errorView() => Center(
        child: Padding(
          padding: const EdgeInsets.all(34),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: AppColors.red, size: 44),
              const SizedBox(height: 14),
              Text(_error!,
                  textAlign: TextAlign.center,
                  style: AppText.body(size: 12, height: 1.6)),
              const SizedBox(height: 18),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text('Back',
                    style: AppText.body(size: 13, color: AppColors.red)),
              ),
            ],
          ),
        ),
      );

  Widget _controls(VideoPlayerController? c) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xCC000000), Color(0x00000000), Color(0xE6000000)],
          stops: [0.0, 0.45, 1.0],
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back, color: AppColors.white),
                onPressed: () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.heading(size: 15, weight: 600)),
                    if (widget.subtitle.isNotEmpty)
                      Text(widget.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.body(size: 10)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
            ],
          ),
          const Spacer(),
          if (c != null && c.value.isInitialized) _transport(c),
        ],
      ),
    );
  }

  Widget _transport(VideoPlayerController c) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        children: [
          ValueListenableBuilder<VideoPlayerValue>(
            valueListenable: c,
            builder: (context, v, _) {
              final dur = v.duration.inMilliseconds;
              final pos = v.position.inMilliseconds.clamp(0, dur);
              return Column(
                children: [
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      thumbShape:
                          const RoundSliderThumbShape(enabledThumbRadius: 6),
                      overlayShape:
                          const RoundSliderOverlayShape(overlayRadius: 12),
                      activeTrackColor: AppColors.red,
                      inactiveTrackColor: AppColors.white.withValues(alpha: 0.24),
                      thumbColor: AppColors.red,
                    ),
                    child: Slider(
                      value: dur == 0 ? 0 : pos.toDouble(),
                      max: dur == 0 ? 1 : dur.toDouble(),
                      onChanged: (value) {
                        c.seekTo(Duration(milliseconds: value.round()));
                        _wake();
                      },
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_fmt(v.position), style: AppText.body(size: 10)),
                      Text(_fmt(v.duration), style: AppText.body(size: 10)),
                    ],
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _iconBtn(Icons.replay_10, () => _seekBy(-10)),
              _iconBtn(
                c.value.isPlaying
                    ? Icons.pause_rounded
                    : Icons.play_arrow_rounded,
                _togglePlay,
                big: true,
              ),
              _iconBtn(Icons.forward_10, () => _seekBy(10)),
              const SizedBox(width: 10),
              _volumeControl(c),
              const SizedBox(width: 10),
              _boostControl(),
              const SizedBox(width: 10),
              _speedControl(c),
              _iconBtn(
                _fill ? Icons.fit_screen_outlined : Icons.aspect_ratio,
                () {
                  setState(() => _fill = !_fill);
                  _wake();
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _volumeControl(VideoPlayerController c) {
    return _pill(
      icon: _volume == 0 ? Icons.volume_off : Icons.volume_up,
      label: '${(_volume * 100).round()}%',
      child: SizedBox(
        width: 90,
        child: Slider(
          value: _volume,
          activeColor: AppColors.white,
          inactiveColor: AppColors.white.withValues(alpha: 0.22),
          onChanged: (v) {
            setState(() => _volume = v);
            c.setVolume(v);
            _wake();
          },
        ),
      ),
    );
  }

  /// The requested feature: gain past 100%. Labelled with what it actually is
  /// (dB of gain) and greyed out with a reason if the device refused it.
  Widget _boostControl() {
    final refused = AudioBoost.available == false && _boostDb > 0;
    return _pill(
      icon: Icons.graphic_eq,
      label: refused
          ? 'n/a'
          : (_boostDb == 0 ? 'Boost' : '+${_boostDb.toStringAsFixed(0)} dB'),
      accent: _boostDb > 0 && !refused,
      child: SizedBox(
        width: 90,
        child: Slider(
          value: _boostDb,
          max: _boostMaxDb,
          divisions: 5,
          activeColor: refused ? AppColors.textSecondary : AppColors.red,
          inactiveColor: AppColors.white.withValues(alpha: 0.22),
          onChanged: (v) => _setBoost(v),
        ),
      ),
    );
  }

  Widget _speedControl(VideoPlayerController c) {
    const speeds = [0.75, 1.0, 1.25, 1.5, 2.0];
    return GestureDetector(
      onTap: () {
        final next = speeds[(speeds.indexOf(_speed) + 1) % speeds.length];
        setState(() => _speed = next);
        c.setPlaybackSpeed(next);
        _wake();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: AppColors.white.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text('${_speed}x',
            style: AppText.body(
                size: 11, weight: 700, color: AppColors.white)),
      ),
    );
  }

  Widget _pill({
    required IconData icon,
    required String label,
    required Widget child,
    bool accent = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon,
              size: 15,
              color: accent ? AppColors.red : AppColors.white),
          const SizedBox(width: 4),
          SizedBox(
            width: 46,
            child: Text(label,
                style: AppText.body(
                    size: 10,
                    weight: 600,
                    color: accent ? AppColors.red : AppColors.white)),
          ),
          child,
        ],
      ),
    );
  }

  Widget _iconBtn(IconData icon, VoidCallback onTap, {bool big = false}) {
    return IconButton(
      icon: Icon(icon, color: AppColors.white, size: big ? 38 : 24),
      onPressed: onTap,
    );
  }

  static String _fmt(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }
}
