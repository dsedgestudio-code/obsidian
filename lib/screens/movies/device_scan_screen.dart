import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_theme.dart';
import '../../constants/layout.dart';
import '../../services/system_probe_service.dart';

/// One button, one full picture of the device.
///
/// Diagnostics answers "is anything broken right now". This answers "what is
/// this machine capable of" — the questions the OS plan currently assumes:
/// Device Owner provisioning, hardware decoders, which launcher owns HOME, what
/// is installed to hand playback off to.
///
/// Read-only. Nothing here changes device state.
class DeviceScanScreen extends StatefulWidget {
  const DeviceScanScreen({super.key});

  @override
  State<DeviceScanScreen> createState() => _DeviceScanScreenState();
}

class _DeviceScanScreenState extends State<DeviceScanScreen> {
  ProbeReport? _report;
  bool _running = false;
  String? _savedPath;

  Future<void> _run() async {
    setState(() {
      _running = true;
      _savedPath = null;
    });
    final r = await SystemProbeService.instance.run();
    final path = await r.saveToFile();
    if (!mounted) return;
    setState(() {
      _report = r;
      _running = false;
      _savedPath = path;
    });
  }

  Future<void> _copy() async {
    final r = _report;
    if (r == null) return;
    await Clipboard.setData(ClipboardData(text: r.toReport()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      backgroundColor: AppColors.surface65,
      content: Text('Full scan copied to clipboard.',
          style: AppText.body(size: 12, color: AppColors.white)),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final gutter = Layout.gutter(w);
    final r = _report;

    return Scaffold(
      backgroundColor: AppColors.black,
      body: SafeArea(
        child: Column(
          children: [
            _header(w, gutter),
            Expanded(
              child: ListView(
                padding: EdgeInsets.fromLTRB(gutter, 4, gutter, 30),
                children: [
                  _button(
                    label: _running
                        ? 'Scanning…'
                        : (r == null ? 'Run Device Scan' : 'Scan Again'),
                    icon: _running
                        ? Icons.hourglass_top_rounded
                        : Icons.travel_explore_rounded,
                    enabled: !_running,
                    onPressed: _run,
                  ),
                  if (r == null && !_running) ...[
                    const SizedBox(height: 20),
                    _card(
                      child: Text(
                        'Reads the hardware, the installed apps, the video '
                        'decoders and whether this device can be provisioned as '
                        'Device Owner — the facts the OS plan currently guesses '
                        'at.\n\nEverything is read-only. Nothing is changed and '
                        'nothing leaves the device.',
                        style: AppText.body(
                            size: Layout.body(w) * 0.88, height: 1.6),
                      ),
                    ),
                  ],
                  if (r != null) ...[
                    const SizedBox(height: 20),
                    _section('VERDICTS', w),
                    const SizedBox(height: 10),
                    for (final v in r.verdicts) ...[
                      _verdictCard(v, w),
                      const SizedBox(height: 10),
                    ],
                    const SizedBox(height: 14),
                    _button(
                      label: 'Copy Full Report',
                      icon: Icons.copy_rounded,
                      enabled: true,
                      onPressed: _copy,
                    ),
                    if (_savedPath != null) ...[
                      const SizedBox(height: 14),
                      _card(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('ALSO SAVED TO',
                                style: AppText.body(
                                    size: 9.5,
                                    weight: 700,
                                    letterSpacing: 2,
                                    color: AppColors.red)),
                            const SizedBox(height: 6),
                            SelectableText(_savedPath!,
                                style: AppText.body(
                                    size: Layout.meta(w), height: 1.5)),
                          ],
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(double w, double gutter) => Padding(
        padding: EdgeInsets.fromLTRB(gutter - 12, 8, gutter, 8),
        child: Row(
          children: [
            IconButton(
              icon: const Icon(Icons.arrow_back, color: AppColors.white),
              onPressed: () => Navigator.of(context).pop(),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Device Scan',
                      style: AppText.heading(
                          size: Layout.sectionLabel(w), weight: 500)),
                  Text('What this machine can actually do',
                      style: AppText.body(size: Layout.meta(w) * 0.9)),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _section(String t, double w) => Row(
        children: [
          Container(width: 20, height: 2, color: AppColors.red),
          const SizedBox(width: 12),
          Text(t,
              style: AppText.body(
                  size: Layout.meta(w) * 0.95,
                  weight: 700,
                  letterSpacing: 2.2,
                  color: AppColors.textSecondary)),
        ],
      );

  Widget _verdictCard(Verdict v, double w) {
    // Colour by outcome so the blockers are findable at a glance.
    final a = v.answer.toUpperCase();
    final bad = a.contains('BLOCKED') || a.startsWith('NO') ||
        a.contains('NONE') || a.contains('NOT ');
    final unknown = a.contains('UNKNOWN');
    final color = bad
        ? const Color(0xFFFF4D4D)
        : (unknown ? const Color(0xFFE0A32E) : AppColors.red);

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(v.question,
              style: AppText.body(
                  size: Layout.body(w) * 0.88,
                  weight: 600,
                  color: AppColors.white)),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                  width: 3,
                  height: Layout.body(w) * 1.1,
                  margin: const EdgeInsets.only(top: 2, right: 10),
                  color: color),
              Expanded(
                child: Text(v.answer,
                    style: AppText.body(
                        size: Layout.body(w) * 0.86,
                        weight: 700,
                        color: color,
                        height: 1.4)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(v.note,
              style: AppText.body(size: Layout.meta(w) * 0.95, height: 1.55)),
        ],
      ),
    );
  }

  Widget _card({required Widget child}) => Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: AppColors.surface45.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.white.withValues(alpha: 0.06)),
        ),
        child: child,
      );

  Widget _button({
    required String label,
    required IconData icon,
    required bool enabled,
    required VoidCallback onPressed,
  }) =>
      _ScanButton(
          label: label, icon: icon, enabled: enabled, onPressed: onPressed);
}

class _ScanButton extends StatefulWidget {
  final String label;
  final IconData icon;
  final bool enabled;
  final VoidCallback onPressed;

  const _ScanButton({
    required this.label,
    required this.icon,
    required this.enabled,
    required this.onPressed,
  });

  @override
  State<_ScanButton> createState() => _ScanButtonState();
}

class _ScanButtonState extends State<_ScanButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final on = widget.enabled;

    return FocusableActionDetector(
      enabled: on,
      autofocus: on,
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      onShowHoverHighlight: (v) => setState(() => _focused = v),
      actions: {
        ActivateIntent:
            CallbackAction<ActivateIntent>(onInvoke: (_) => widget.onPressed()),
      },
      child: GestureDetector(
        onTap: on ? widget.onPressed : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          decoration: BoxDecoration(
            color: !on
                ? AppColors.white.withValues(alpha: 0.06)
                : (_focused ? AppColors.red : Colors.transparent),
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: !on
                  ? AppColors.textSecondary.withValues(alpha: 0.3)
                  : (_focused ? AppColors.red : AppColors.textSecondary),
              width: 2,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(widget.icon,
                  size: Layout.body(w),
                  color: on ? AppColors.white : AppColors.textSecondary),
              const SizedBox(width: 10),
              Text(widget.label.toUpperCase(),
                  style: AppText.body(
                    size: Layout.meta(w),
                    weight: 700,
                    letterSpacing: 1.8,
                    color: on ? AppColors.white : AppColors.textSecondary,
                  )),
            ],
          ),
        ),
      ),
    );
  }
}
