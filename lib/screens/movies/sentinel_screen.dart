import 'package:flutter/material.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_theme.dart';
import '../../services/sentinel.dart';

/// What changed on this device, and the four things that must stay true.
class SentinelScreen extends StatefulWidget {
  const SentinelScreen({super.key});

  @override
  State<SentinelScreen> createState() => _SentinelScreenState();
}

class _SentinelScreenState extends State<SentinelScreen> {
  List<Invariant>? _invariants;
  String? _diff;
  int _snapshots = 0;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    setState(() => _busy = true);
    // Invariants first: they are the fast, safety-critical half, and the
    // snapshot behind the diff takes seconds.
    final inv = await Sentinel.instance.invariants();
    if (mounted) setState(() => _invariants = inv);

    final d = await Sentinel.instance.captureAndDiff();
    final count = await Sentinel.instance.snapshotCount();
    if (!mounted) return;
    setState(() {
      _diff = Sentinel.instance.formatDiff(d);
      _snapshots = count;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.black,
      appBar: AppBar(
        backgroundColor: AppColors.black,
        title: Text('Sentinel', style: AppText.heading(size: 18, weight: 600)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: AppColors.white),
            onPressed: _busy ? null : _run,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          Text(
            'Takes a snapshot of the whole device and compares it with the '
            'last one. Memory and thermals are listed separately because they '
            'move every time — if everything moved, nothing would stand out.',
            style: AppText.body(size: 12, height: 1.6),
          ),
          const SizedBox(height: 22),
          Text('MUST STAY TRUE',
              style: AppText.heading(
                  size: 13, weight: 700, letterSpacing: 1.2,
                  color: AppColors.red)),
          const SizedBox(height: 10),
          if (_invariants == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                  child: CircularProgressIndicator(color: AppColors.red)),
            )
          else
            ..._invariants!.map(_invariantTile),
          const SizedBox(height: 26),
          Row(
            children: [
              Text('SINCE LAST SNAPSHOT',
                  style: AppText.heading(
                      size: 13, weight: 700, letterSpacing: 1.2,
                      color: AppColors.white)),
              const Spacer(),
              Text('$_snapshots kept', style: AppText.body(size: 11)),
            ],
          ),
          const SizedBox(height: 10),
          if (_diff == null)
            Text(_busy ? 'Taking a snapshot…' : '',
                style: AppText.body(size: 12))
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface45.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(6),
              ),
              child: SelectableText(
                _diff!,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11.5,
                  height: 1.55,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _invariantTile(Invariant i) {
    final colour = i.holds
        ? Colors.greenAccent
        : (i.critical ? AppColors.red : Colors.amber);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: AppColors.surface45.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: colour.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            i.holds
                ? Icons.check_circle_rounded
                : (i.critical
                    ? Icons.error_rounded
                    : Icons.warning_amber_rounded),
            color: colour,
            size: 19,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(i.name,
                    style: AppText.body(
                        size: 13, weight: 600, color: AppColors.white)),
                const SizedBox(height: 5),
                Text(i.detail, style: AppText.body(size: 11.5, height: 1.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
