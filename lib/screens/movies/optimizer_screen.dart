import 'package:flutter/material.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_theme.dart';
import '../../services/optimizer_service.dart';
import '../../services/package_triage.dart';

/// Triage of everything installed, and the script that acts on it.
///
/// Nothing here changes the device. It reads, classifies, and writes two files.
/// The actual disabling happens over adb from a laptop, because Android does
/// not let an app disable another app — see [OptimizerService].
class OptimizerScreen extends StatefulWidget {
  const OptimizerScreen({super.key});

  @override
  State<OptimizerScreen> createState() => _OptimizerScreenState();
}

class _OptimizerScreenState extends State<OptimizerScreen> {
  List<TriageEntry>? _entries;
  final Set<String> _selected = {};
  String? _status;
  int? _freeRam;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _busy = true);
    final entries = await OptimizerService.instance.triage();
    final ram = await OptimizerService.instance.freeRamMb();
    if (!mounted) return;
    setState(() {
      _entries = entries;
      _freeRam = ram;
      _busy = false;
      // Nothing is ticked by default, including the safe tier. Every package
      // here is on a television somebody else uses; the decision is theirs.
      _selected.clear();
    });
  }

  Future<void> _write() async {
    final all = _entries ?? const <TriageEntry>[];
    final chosen =
        all.where((e) => _selected.contains(e.packageName)).toList();
    if (chosen.isEmpty) return;

    setState(() => _busy = true);
    final path = await OptimizerService.instance.writeScripts(chosen);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _status = path == null
          ? 'Could not write the scripts.'
          : 'Written to $path\n\nobsidian_optimize.bat  — run this from a PC '
              'with the TV connected over adb\nobsidian_restore.bat  — undoes '
              'it';
    });
  }

  @override
  Widget build(BuildContext context) {
    final entries = _entries;
    final safe = entries?.where((e) => e.tier == Tier.safe).toList() ?? [];
    final review = entries?.where((e) => e.tier == Tier.review).toList() ?? [];
    final protected =
        entries?.where((e) => e.tier == Tier.protected).toList() ?? [];

    return Scaffold(
      backgroundColor: AppColors.black,
      appBar: AppBar(
        backgroundColor: AppColors.black,
        title: Text('Optimize', style: AppText.heading(size: 18, weight: 600)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: AppColors.white),
            onPressed: _busy ? null : _load,
          ),
        ],
      ),
      body: entries == null
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.red))
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
              children: [
                _intro(entries.length, safe.length, protected.length),
                if (safe.isNotEmpty) ...[
                  _header('Recommended', AppColors.red,
                      'Recognised and dead on this box. Tick what you want off.'),
                  ...safe.map(_tile),
                ],
                if (review.isNotEmpty) ...[
                  _header('Unrecognised', Colors.amber,
                      'Nobody has checked what depends on these. Not '
                      'recommended either way — tick only if you know.'),
                  ...review.map(_tile),
                ],
                if (protected.isNotEmpty)
                  _header('Protected · ${protected.length}', Colors.white24,
                      'Core Android and the Amlogic panel drivers that run the '
                      'display, HDMI input and tuner. Not offered, on purpose.'),
                const SizedBox(height: 24),
                _writeButton(),
                if (_status != null) ...[
                  const SizedBox(height: 20),
                  Text(_status!,
                      style: AppText.body(size: 12, height: 1.6)),
                ],
              ],
            ),
    );
  }

  Widget _intro(int total, int safeCount, int protectedCount) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$total packages installed · '
            '${_freeRam == null ? "?" : "$_freeRam MB"} free RAM',
            style: AppText.heading(size: 15, weight: 600),
          ),
          const SizedBox(height: 8),
          Text(
            'Android does not let an app switch off another app, so this '
            'writes an adb script instead of doing it directly. Run that from '
            'a PC with the TV plugged in. Every line is reversible — a restore '
            'script is written next to it, and nothing is ever uninstalled.',
            style: AppText.body(size: 12, height: 1.6),
          ),
        ],
      ),
    );
  }

  Widget _header(String title, Color colour, String subtitle) => Padding(
        padding: const EdgeInsets.fromLTRB(0, 24, 0, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: AppText.heading(
                    size: 13, weight: 700, letterSpacing: 1.2, color: colour)),
            const SizedBox(height: 4),
            Text(subtitle, style: AppText.body(size: 11, height: 1.5)),
          ],
        ),
      );

  Widget _tile(TriageEntry e) {
    final ticked = _selected.contains(e.packageName);
    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: AppColors.surface45.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
            color: ticked ? AppColors.red : Colors.white.withValues(alpha: 0.06)),
      ),
      child: CheckboxListTile(
        value: ticked,
        onChanged: e.enabled
            ? (v) => setState(() {
                  if (v == true) {
                    _selected.add(e.packageName);
                  } else {
                    _selected.remove(e.packageName);
                  }
                })
            : null,
        activeColor: AppColors.red,
        controlAffinity: ListTileControlAffinity.leading,
        title: Text(
          e.enabled ? e.label : '${e.label}  ·  already disabled',
          style: AppText.body(
              size: 13, weight: 600, color: AppColors.white),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 3),
            Text(e.packageName, style: AppText.body(size: 10)),
            const SizedBox(height: 6),
            Text(e.reason, style: AppText.body(size: 11, height: 1.5)),
            if (e.warning != null) ...[
              const SizedBox(height: 6),
              Text(e.warning!,
                  style: AppText.body(
                      size: 11, height: 1.5, color: Colors.amber)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _writeButton() {
    final n = _selected.length;
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: (_busy || n == 0) ? null : _write,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.red,
          padding: const EdgeInsets.symmetric(vertical: 16),
        ),
        child: Text(
          n == 0
              ? 'Tick something to generate a script'
              : 'Write script for $n package${n == 1 ? "" : "s"}',
          style: AppText.body(
              size: 14, weight: 700, color: AppColors.white),
        ),
      ),
    );
  }
}
