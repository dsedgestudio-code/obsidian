import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_theme.dart';
import '../../services/web_hooks.dart';
import 'obsidian_player.dart';

const Color kMediaBlue = Color(0xFF3B7DD8);

/// Play your own files — USB stick, SD card, internal storage — in Obsidian's
/// player, with the same controls and audio boost as everything else.
///
/// This is the honest answer to "I want to watch a full movie, not a trailer".
/// For a film you own, this plays it. No server that has to stay up, no
/// licensing wall, no source URL to configure.
class MyMediaScreen extends StatefulWidget {
  const MyMediaScreen({super.key});

  @override
  State<MyMediaScreen> createState() => _MyMediaScreenState();
}

class _MyMediaScreenState extends State<MyMediaScreen> {
  final List<_Recent> _recent = [];
  bool _picking = false;

  /// Asks the platform whether anything can answer a file pick BEFORE opening
  /// one.
  ///
  /// This is what left the button stuck on "opening". file_picker fires an
  /// intent and waits for a result; if no activity on the device can handle
  /// it, no result ever comes back and the future never completes — no error,
  /// no timeout, just a spinner forever. Stripped TV images routinely ship
  /// without a document picker, and this panel has no com.android.settings
  /// either, so it is exactly the kind of device where that happens.
  static const MethodChannel _probe = MethodChannel('obsidian/probe');

  Future<bool> _pickerExists() async {
    try {
      return await _probe.invokeMethod<bool>('canPickMedia') ?? true;
    } catch (_) {
      return true; // Unknown: let the attempt proceed rather than block it.
    }
  }

  Future<void> _pick() async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      if (!await _pickerExists()) {
        if (mounted) {
          _toast('This device has no file browser to pick with.\n\n'
              'Play from Free Films instead, or copy videos onto a USB stick '
              'and use the TV\'s own media player.');
        }
        return;
      }

      // Even with a picker present, a vendor one can return nothing at all.
      // The timeout does not cancel the intent — nothing can — but it releases
      // the button so the screen stops looking frozen.
      final file = await FilePicker.pickFile(
        type: FileType.video,
        dialogTitle: 'Choose a video',
      ).timeout(
        const Duration(minutes: 2),
        onTimeout: () {
          if (mounted) {
            _toast('The file browser did not respond. Try again, or use Free '
                'Films.');
          }
          return null;
        },
      );
      if (!mounted || file == null) return;

      // Never read the bytes. On Android the picker returns a content:// URI
      // and `path` is deliberately null for it — handing that URI straight to
      // ExoPlayer streams the file in place. Forcing a File path instead would
      // copy a multi-GB film into app cache on a TV with 2.96GB free.
      final uri = file.uri;
      // In a browser the picker hands back a blob: URL to the file in place,
      // which the player streams like any other URL.
      if (kIsWeb) {
        _play(uri.toString(), file.name, PlayerSource.network);
      } else if (uri.scheme == 'file') {
        _play(uri.toFilePath(), file.name, PlayerSource.file);
      } else {
        _play(uri.toString(), file.name, PlayerSource.contentUri);
      }
    } catch (e) {
      if (mounted) _toast('Could not open that file.\n$e');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  void _play(String path, String name, PlayerSource source) {
    WebHooks.myMediaPlayed?.call(name); // browser build only; null on Android
    setState(() {
      _recent.removeWhere((r) => r.path == path);
      _recent.insert(0, _Recent(path: path, name: name, source: source));
      if (_recent.length > 12) _recent.removeLast();
    });
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ObsidianPlayer(
        url: path,
        title: name,
        subtitle: 'Local file',
        source: source,
      ),
    ));
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      backgroundColor: AppColors.surface65,
      content:
          Text(message, style: AppText.body(size: 12, color: AppColors.white)),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.black,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back, color: AppColors.white),
                  onPressed: () => Navigator.of(context).pop(),
                ),
                const Icon(Icons.folder_open_rounded,
                    color: kMediaBlue, size: 22),
                const SizedBox(width: 8),
                Text('My Media',
                    style: AppText.heading(
                        size: 17, weight: 600, letterSpacing: 1)),
              ],
            ),
            Expanded(
              child: _recent.isEmpty ? _empty() : _recentList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _empty() => Center(
        child: Padding(
          padding: const EdgeInsets.all(34),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.usb_rounded, size: 52, color: kMediaBlue),
              const SizedBox(height: 18),
              Text('Play a film you own',
                  style: AppText.heading(size: 20, weight: 600)),
              const SizedBox(height: 10),
              Text(
                'Plug in a USB stick, or pick anything already on the TV.\n'
                'MP4 and MKV play directly — no transcoding, no server.',
                textAlign: TextAlign.center,
                style: AppText.body(size: 12, height: 1.7),
              ),
              const SizedBox(height: 24),
              _BigButton(
                label: _picking ? 'Opening…' : 'Choose a video',
                icon: Icons.video_library_rounded,
                onPressed: _pick,
              ),
            ],
          ),
        ),
      );

  Widget _recentList() => ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          _BigButton(
            label: _picking ? 'Opening…' : 'Choose another video',
            icon: Icons.video_library_rounded,
            onPressed: _pick,
          ),
          const SizedBox(height: 22),
          Text('Recent',
              style: AppText.body(
                  size: 10,
                  weight: 700,
                  letterSpacing: 2,
                  color: kMediaBlue)),
          const SizedBox(height: 10),
          for (final r in _recent)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                onTap: () => _play(r.path, r.name, r.source),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.play_circle_outline,
                          color: kMediaBlue, size: 20),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(r.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.body(
                                size: 12.5, color: AppColors.white)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SizedBox(height: 10),
          Text(
            'Recents are for this session only — they are file paths, not '
            'copies, so nothing is stored on the TV.',
            style: AppText.body(size: 10, height: 1.5),
          ),
        ],
      );
}

class _Recent {
  final String path;
  final String name;
  final PlayerSource source;
  const _Recent({required this.path, required this.name, required this.source});
}

class _BigButton extends StatefulWidget {
  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  const _BigButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  @override
  State<_BigButton> createState() => _BigButtonState();
}

class _BigButtonState extends State<_BigButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    return FocusableActionDetector(
      autofocus: true,
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      onShowHoverHighlight: (v) => setState(() => _focused = v),
      actions: {
        ActivateIntent:
            CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onPressed()),
      },
      child: GestureDetector(
        onTap: widget.onPressed,
        child: AnimatedScale(
          scale: _focused ? 1.04 : 1.0,
          duration: const Duration(milliseconds: 150),
          child: Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            decoration: BoxDecoration(
              color: kMediaBlue,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: _focused ? AppColors.white : Colors.transparent,
                width: 2,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(widget.icon, color: AppColors.white, size: 20),
                const SizedBox(width: 10),
                Text(widget.label,
                    style: AppText.body(
                        size: 13.5, weight: 700, color: AppColors.white)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
