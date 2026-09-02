import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_theme.dart';
import '../../services/launcher_service.dart';
import '../../services/settings_service.dart';
import '../../services/tmdb_service.dart';
import '../../services/yt_repository.dart';
import '../../services/youtube_data_service.dart';
import 'device_scan_screen.dart';
import 'optimizer_screen.dart';
import 'sentinel_screen.dart';
import 'diagnostics_screen.dart';

/// Everything here used to require editing Dart and rebuilding an APK. On a TV
/// you sideload over USB that is a miserable loop, so the values that actually
/// change — two API keys, the region, and the playback source — are editable
/// here and persisted on the device.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _settings = SettingsService.instance;

  bool? _homeEnabled;
  bool _isDefaultHome = false;
  String? _currentHome;
  List<String> _otherHomes = const [];

  @override
  void initState() {
    super.initState();
    _loadLauncher();
  }

  Future<void> _loadLauncher() async {
    final l = LauncherService.instance;
    final enabled = await l.isHomeEnabled();
    final isDefault = await l.isDefaultHome();
    final current = await l.currentHome();
    final others = await l.otherHomeApps();
    if (!mounted) return;
    setState(() {
      _homeEnabled = enabled;
      _isDefaultHome = isDefault;
      _currentHome = current;
      _otherHomes = others;
    });
  }

  Future<void> _toggleHome(bool enable) async {
    final result = await LauncherService.instance.setHomeEnabled(enable);
    if (!mounted) return;
    await _loadLauncher();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      backgroundColor: const Color(0xFF1A1A1A),
      duration: const Duration(seconds: 6),
      content: Text(
        result.error ??
            (result.enabled
                ? 'Obsidian can now be the home screen. Press HOME on the '
                    'remote and pick it — choose "Always" to make it stick.'
                : 'Obsidian is no longer a home screen. Press HOME to go back '
                    'to the TV\'s own launcher.'),
        style: AppText.body(size: 12, color: AppColors.white),
      ),
    ));
  }

  Future<void> _edit({
    required String title,
    required String hint,
    required String current,
    required Future<void> Function(String) onSave,
    bool obscure = false,
  }) async {
    final controller = TextEditingController(text: current);
    final saved = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF141414),
        title: Text(title, style: AppText.heading(size: 16, weight: 600)),
        content: TextField(
          controller: controller,
          autofocus: true,
          obscureText: obscure,
          style: AppText.body(size: 13, color: AppColors.white),
          cursorColor: AppColors.red,
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: AppText.body(size: 12),
            enabledBorder: const UnderlineInputBorder(
                borderSide: BorderSide(color: Colors.white24)),
            focusedBorder: const UnderlineInputBorder(
                borderSide: BorderSide(color: AppColors.red)),
          ),
          onSubmitted: (v) => Navigator.of(context).pop(v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('Cancel', style: AppText.body(size: 12)),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(controller.text),
            child: Text('Save',
                style: AppText.body(
                    size: 12, weight: 700, color: AppColors.red)),
          ),
        ],
      ),
    );
    controller.dispose();
    if (saved == null) return;
    await onSave(saved);
    // Cached rows were fetched with the old key/region, so they are stale now.
    TmdbService.instance.clearCache();
    YtRepository.instance.clearCache();
    YoutubeDataService.instance.clearCache();
    if (mounted) setState(() {});
  }

  Future<void> _clearCache() async {
    final before = TmdbService.instance.cachedEntries;
    TmdbService.instance.clearCache();
    YtRepository.instance.clearCache();
    YoutubeDataService.instance.clearCache();
    imageCache.clear();
    imageCache.clearLiveImages();
    await CachedNetworkImage.evictFromCache('');
    if (!mounted) return;
    setState(() {});
    _toast('Cleared $before cached responses and all poster images.');
  }

  /// One call, user-triggered. See TmdbProviderDiscovery for why this is the
  /// deliberate exception to "never fetch IDs".
  Future<void> _detectProviders() async {
    if (!TmdbService.instance.hasApiKey) {
      _toast('Set your TMDB key first.');
      return;
    }
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          const Center(child: CircularProgressIndicator(color: AppColors.red)),
    );
    try {
      final all = await TmdbService.instance
          .providersForRegion(_settings.watchRegion);
      if (!mounted) return;
      Navigator.of(context).pop();
      _showProviderList(all);
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop();
      _toast('$e');
    }
  }

  void _showProviderList(List<WatchProvider> all) {
    // Only the ones this app has chips for, plus anything named like them —
    // the full list for a region runs to 100+ entries and is unreadable on a TV.
    final wanted = ['netflix', 'prime', 'disney', 'apple', 'hotstar', 'jio'];
    final shown = all
        .where((p) => wanted.any((w) => p.name.toLowerCase().contains(w)))
        .take(25)
        .toList();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF141414),
        title: Text('Providers in ${_settings.watchRegion}',
            style: AppText.heading(size: 16, weight: 600)),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'These are the real ids your region returns. If one differs '
                'from the chip defaults, correct it in catalog.dart.',
                style: AppText.body(size: 11, height: 1.5),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      for (final p in shown)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(p.name,
                                    style: AppText.body(
                                        size: 12, color: AppColors.white)),
                              ),
                              Text('${p.id}',
                                  style: AppText.body(
                                      size: 12,
                                      weight: 700,
                                      color: AppColors.red)),
                            ],
                          ),
                        ),
                      if (shown.isEmpty)
                        Text('No matching providers in this region.',
                            style: AppText.body(size: 12)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text('Close',
                style: AppText.body(size: 12, color: AppColors.red)),
          ),
        ],
      ),
    );
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.surface65,
        content: Text(message,
            style: AppText.body(size: 12, color: AppColors.white)),
      ),
    );
  }

  String _mask(String key) {
    if (key.isEmpty) return 'Not set';
    if (key.length <= 6) return '••••••';
    return '${key.substring(0, 4)}••••${key.substring(key.length - 3)}';
  }

  @override
  Widget build(BuildContext context) {
    final tmdbOk = TmdbService.instance.hasApiKey;
    final ytOk = _settings.hasYoutubeKey;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 30),
      children: [
        Text('Settings', style: AppText.heading(size: 22, weight: 600)),
        const SizedBox(height: 4),
        Text('Changes apply immediately and survive a restart.',
            style: AppText.body(size: 11)),
        const SizedBox(height: 18),

        _section('Keys'),
        _card(
          child: Column(
            children: [
              _EditRow(
                label: 'TMDB API key',
                value: _mask(_settings.tmdbApiKey),
                ok: tmdbOk,
                subtitle: 'Free from themoviedb.org. Powers everything in Movies.',
                onTap: () => _edit(
                  title: 'TMDB API key',
                  hint: 'Paste your v3 API key',
                  current: _settings.tmdbApiKey,
                  onSave: _settings.setTmdbApiKey,
                ),
              ),
              const Divider(color: Colors.white12, height: 24),
              _EditRow(
                label: 'YouTube API key',
                value: _mask(_settings.youtubeApiKey),
                ok: ytOk,
                subtitle:
                    'Optional. Browsing and search use Piped and need no key. '
                    'A key adds a 1-unit check before playback that catches '
                    'private, deleted and embedding-disabled videos by name '
                    'instead of a blank player.',
                onTap: () => _edit(
                  title: 'YouTube Data API v3 key',
                  hint: 'Paste your API key',
                  current: _settings.youtubeApiKey,
                  onSave: _settings.setYoutubeApiKey,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),
        _section('Playback'),
        _card(
          child: Column(
            children: [
              _EditRow(
                label: 'Movie source',
                value: _settings.hasSource
                    ? _settings.sourceTemplate
                    : 'Not set',
                ok: _settings.hasSource,
                subtitle: 'Placeholders: {id}, {type}, {title}',
                onTap: () => _edit(
                  title: 'Movie source template',
                  hint: 'https://your-source.com/embed/movie/{id}',
                  current: _settings.sourceTemplate,
                  onSave: _settings.setSourceTemplate,
                ),
              ),
              const Divider(color: Colors.white12, height: 24),
              const Divider(color: Colors.white12, height: 24),
              _EditRow(
                label: 'Audio language',
                value: _settings.preferredAudioLanguage,
                ok: true,
                subtitle:
                    'Substituted into a source template as {lang}. Only does '
                    'something if your source can serve a dub — TMDB does not '
                    'know which dubs exist, so the source decides. Use hi, ur '
                    'or en.',
                onTap: () => _edit(
                  title: 'Preferred audio language',
                  hint: 'hi',
                  current: _settings.preferredAudioLanguage,
                  onSave: _settings.setPreferredAudioLanguage,
                ),
              ),
              const Divider(color: Colors.white12, height: 24),
              _EditRow(
                label: 'TV source',
                value: _settings.hasTvTemplate
                    ? _settings.tvTemplate
                    : 'Falls back to movie source',
                ok: _settings.hasTvTemplate,
                subtitle:
                    'Series usually need extra path segments, so they get '
                    'their own template. Add {season} and {episode} and the '
                    'picker on the detail screen fills them in. Leave empty to '
                    'reuse the movie source.',
                onTap: () => _edit(
                  title: 'TV source template',
                  hint:
                      'https://your-source.com/embed/tv/{id}/{season}/{episode}',
                  current: _settings.tvTemplate,
                  onSave: _settings.setTvTemplate,
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),
        _section('Region'),
        _card(
          child: Column(
            children: [
              _EditRow(
                label: 'Watch region',
                value: _settings.watchRegion,
                ok: true,
                subtitle:
                    'Two-letter code. Decides what the provider chips return.',
                onTap: () => _edit(
                  title: 'Watch region',
                  hint: 'IN, US, GB …',
                  current: _settings.watchRegion,
                  onSave: _settings.setWatchRegion,
                ),
              ),
              const Divider(color: Colors.white12, height: 24),
              _ActionTile(
                icon: Icons.travel_explore_rounded,
                label: 'Detect providers for region',
                subtitle:
                    'One call. Shows the real provider ids your region uses — '
                    'India routes Disney through Hotstar, so the defaults can '
                    'be wrong here.',
                onTap: _detectProviders,
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),
        _section('Storage'),
        _card(
          child: Column(
            children: [
              _row('Cached TMDB responses',
                  '${TmdbService.instance.cachedEntries}'),

              const Divider(color: Colors.white12, height: 24),
              _ActionTile(
                icon: Icons.travel_explore_rounded,
                label: 'Device scan',
                subtitle:
                    'What this machine can actually do: Device Owner '
                    'provisioning, hardware decoders, installed apps, current '
                    'launcher. Read-only. Run it before building anything that '
                    'assumes.',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const DeviceScanScreen(),
                    )),
              ),
              const Divider(color: Colors.white12, height: 24),
              _ActionTile(
                icon: Icons.change_history_rounded,
                label: 'Sentinel — what changed',
                subtitle:
                    'Snapshots the whole device and compares it with the last '
                    'one, plus the four things that must stay true. This is '
                    'what tells you whether a change actually took.',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const SentinelScreen(),
                    )),
              ),
              const Divider(color: Colors.white12, height: 24),
              _ActionTile(
                icon: Icons.speed_rounded,
                label: 'Optimize this device',
                subtitle:
                    'Every installed package, classified. Writes a reversible '
                    'adb script for the ones worth switching off. Panel '
                    'drivers and core Android are never offered.',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const OptimizerScreen(),
                    )),
              ),
              const Divider(color: Colors.white12, height: 24),
              _ActionTile(
                icon: Icons.monitor_heart_rounded,
                label: 'Run diagnostics',
                subtitle:
                    'Twelve checks on this device: WebView version, RAM, '
                    'network, every API, and whether playback can work. '
                    'Run this on the TV — it answers what a desktop cannot.',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => const DiagnosticsScreen(),
                    )),
              ),
              const Divider(color: Colors.white12, height: 24),
              _ActionTile(
                icon: Icons.cleaning_services_rounded,
                label: 'Clear cache',
                subtitle: 'Drops cached responses and every poster image.',
                onTap: _clearCache,
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),
        _section('System'),
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _row('Current home screen', _currentHome ?? 'unknown'),
              const Divider(color: Colors.white12, height: 20),
              _row('Other launchers installed', '${_otherHomes.length}'),
              const Divider(color: Colors.white12, height: 24),
              _ActionTile(
                icon: _homeEnabled == true
                    ? Icons.home_rounded
                    : Icons.home_outlined,
                label: _homeEnabled == true
                    ? 'Stop being the home screen'
                    : 'Become the home screen',
                subtitle: _homeEnabled == null
                    ? 'Checking…'
                    : _homeEnabled == true
                        ? (_isDefaultHome
                            ? 'Obsidian is the home screen right now. Turning '
                                'this off hands the TV back to its own '
                                'launcher immediately.'
                            : 'Obsidian is offered as a home screen but the TV '
                                'is still using its own. Press HOME on the '
                                'remote to pick.')
                        : _otherHomes.isEmpty
                            ? 'Unavailable: no other launcher is installed, so '
                                'there would be no way back if Obsidian failed '
                                'to start.'
                            : 'Puts Obsidian on the HOME button. Reversible '
                                'here at any time, and it hands itself back '
                                'automatically if it ever fails to start twice '
                                'in a row.',
                // Null disables the tile, which is how the no-fallback case is
                // refused visibly rather than failing after a press.
                onTap: _homeEnabled == null ||
                        (_homeEnabled == false && _otherHomes.isEmpty)
                    ? null
                    : () => _toggleHome(!(_homeEnabled ?? false)),
              ),
            ],
          ),
        ),

        const SizedBox(height: 16),
        _section('About'),
        _card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _row('App version', 'v1.0.0'),
              const Divider(color: Colors.white12, height: 20),
              _row('Target', 'Android 9 · API 28'),
              const SizedBox(height: 12),
              Text(
                'Catalogue data from TMDB. YouTube browsing uses the YouTube '
                'Data API and playback uses the official IFrame player, both '
                'inside this app. Movie playback uses the source you configure '
                'above.',
                style: AppText.body(size: 11.5, height: 1.6),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _section(String title) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Text(
          title.toUpperCase(),
          style: AppText.body(
              size: 10, weight: 700, letterSpacing: 2, color: AppColors.red),
        ),
      );

  Widget _card({required Widget child}) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface45.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.white.withValues(alpha: 0.06)),
        ),
        child: child,
      );

  Widget _row(String label, String value) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(child: Text(label, style: AppText.body(size: 12.5))),
          const SizedBox(width: 12),
          Text(value,
              style: AppText.body(
                  size: 12.5, weight: 600, color: AppColors.white)),
        ],
      );
}

class _EditRow extends StatelessWidget {
  final String label;
  final String value;
  final String subtitle;
  final bool ok;
  final VoidCallback onTap;

  const _EditRow({
    required this.label,
    required this.value,
    required this.subtitle,
    required this.ok,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                ok ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                size: 17,
                color: ok ? AppColors.red : AppColors.textSecondary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(label,
                          style: AppText.body(
                              size: 13,
                              weight: 600,
                              color: AppColors.white)),
                      Flexible(
                        child: Text(
                          value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                          style: AppText.body(size: 11.5),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(subtitle, style: AppText.body(size: 10.5, height: 1.45)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right,
                color: AppColors.textSecondary, size: 18),
          ],
        ),
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final VoidCallback? onTap;

  const _ActionTile({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Row(
        children: [
          Icon(icon,
              color: enabled ? AppColors.red : AppColors.textSecondary, size: 19),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: AppText.body(
                        size: 13,
                        weight: 600,
                        color: enabled
                            ? AppColors.white
                            : AppColors.textSecondary)),
                const SizedBox(height: 3),
                Text(subtitle,
                    style: AppText.body(size: 10.5, height: 1.45)),
              ],
            ),
          ),
          if (enabled)
            const Icon(Icons.chevron_right,
                color: AppColors.textSecondary, size: 18),
        ],
      ),
    );
  }
}
