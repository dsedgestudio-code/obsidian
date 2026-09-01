import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../constants/app_colors.dart';
import '../../constants/app_theme.dart';
import '../../constants/layout.dart';
import '../../services/diagnostics_service.dart';

/// Runs the twelve checks and shows each one as it lands.
///
/// The whole point is that this runs ON the TV. Every uncertainty this project
/// has had to reason about from a desktop — WebView age, real RAM, which
/// backends answer, whether playback has a chance — becomes a measured number
/// here instead of an assumption.
class DiagnosticsScreen extends StatefulWidget {
  const DiagnosticsScreen({super.key});

  @override
  State<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends State<DiagnosticsScreen> {
  late List<DiagResult> _results;
  bool _running = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _reset();
  }

  void _reset() {
    _results = [
      for (final n in DiagnosticsService.checkNames) DiagResult.pending(n),
    ];
  }

  Future<void> _run() async {
    setState(() {
      _reset();
      _running = true;
      _done = false;
    });

    // Mark the first as running immediately so the screen is never inert.
    setState(() => _results[0] = _results[0].running());

    await for (final (i, result) in DiagnosticsService.instance.runAll()) {
      if (!mounted) return;
      setState(() {
        _results[i] = result;
        if (i + 1 < _results.length) {
          _results[i + 1] = _results[i + 1].running();
        }
      });
    }

    if (mounted) {
      setState(() {
        _running = false;
        _done = true;
      });
    }
  }

  Future<void> _share() async {
    await Clipboard.setData(ClipboardData(text: buildReport(_results)));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AppColors.surface65,
        content: Text('Full report copied to clipboard.',
            style: AppText.body(size: 12, color: AppColors.white)),
      ),
    );
  }

  int get _pass =>
      _results.where((r) => r.status == DiagStatus.pass).length;
  int get _warn =>
      _results.where((r) => r.status == DiagStatus.warn).length;
  int get _fail =>
      _results.where((r) => r.status == DiagStatus.fail).length;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final gutter = Layout.gutter(w);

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
                  _runButton(w),
                  const SizedBox(height: 18),
                  _card(
                    child: Column(
                      children: [
                        for (var i = 0; i < _results.length; i++) ...[
                          if (i > 0)
                            const Divider(color: Colors.white12, height: 26),
                          _CheckRow(result: _results[i]),
                        ],
                      ],
                    ),
                  ),
                  if (_done) ...[
                    const SizedBox(height: 16),
                    _summary(w),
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
                  Text('Diagnostics',
                      style: AppText.heading(
                          size: Layout.sectionLabel(w), weight: 500)),
                  Text(
                    'Twelve checks, run on this device',
                    style: AppText.body(size: Layout.meta(w) * 0.9),
                  ),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _runButton(double w) => _ActionButton(
        label: _running
            ? 'Running…'
            : (_done ? 'Run Again' : 'Run Full Diagnostics'),
        icon: _running ? Icons.hourglass_top_rounded : Icons.play_arrow_rounded,
        enabled: !_running,
        onPressed: _run,
      );

  Widget _summary(double w) {
    final allGood = _fail == 0 && _warn == 0;
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _tally('$_pass', 'PASSED', AppColors.red),
              _tally('$_warn', 'WARNINGS', const Color(0xFFE0A32E)),
              _tally('$_fail', 'FAILED', const Color(0xFFFF4D4D)),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            allGood
                ? 'Everything this device can check is working.'
                : _fail > 0
                    ? 'Fix the failures first — the instructions under each one '
                        'say how.'
                    : 'Nothing is broken, but the warnings above will affect '
                        'how well playback runs.',
            style: AppText.body(size: Layout.body(w) * 0.85, height: 1.5),
          ),
          const SizedBox(height: 18),
          _ActionButton(
            label: 'Share Report',
            icon: Icons.copy_rounded,
            enabled: true,
            onPressed: _share,
          ),
        ],
      ),
    );
  }

  Widget _tally(String n, String label, Color color) => Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(n,
                style: AppText.heading(size: 30, weight: 500, color: color)),
            const SizedBox(height: 2),
            Text(label,
                style: AppText.body(
                    size: 9.5, weight: 700, letterSpacing: 1.8)),
          ],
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
}

class _CheckRow extends StatelessWidget {
  final DiagResult result;
  const _CheckRow({required this.result});

  static const _amber = Color(0xFFE0A32E);
  static const _red = Color(0xFFFF4D4D);

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final pending = result.status == DiagStatus.pending;

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: pending ? 0.38 : 1.0,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: _indicator(),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  result.name,
                  style: AppText.body(
                    size: Layout.body(w) * 0.88,
                    weight: 600,
                    color: AppColors.white,
                  ),
                ),
                if (result.detail.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    result.detail,
                    style: AppText.body(size: Layout.meta(w) * 0.95, height: 1.4),
                  ),
                ],
                // The fix is the whole reason a failed check is useful, so it
                // sits inline rather than behind a tap.
                if (result.fix != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(
                      color: AppColors.black.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(6),
                      border: Border(
                        left: BorderSide(color: _color, width: 2),
                      ),
                    ),
                    child: Text(
                      result.fix!,
                      style: AppText.body(
                          size: Layout.meta(w) * 0.92, height: 1.55),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Color get _color => switch (result.status) {
        DiagStatus.pass => AppColors.red,
        DiagStatus.warn => _amber,
        DiagStatus.fail => _red,
        _ => AppColors.textSecondary,
      };

  Widget _indicator() {
    switch (result.status) {
      case DiagStatus.running:
        return const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
              strokeWidth: 2, color: AppColors.red),
        );
      case DiagStatus.pending:
        return const Icon(Icons.circle_outlined,
            size: 18, color: AppColors.textSecondary);
      case DiagStatus.pass:
        return const Icon(Icons.check_circle_rounded,
            size: 18, color: AppColors.red);
      case DiagStatus.warn:
        return const Icon(Icons.warning_amber_rounded, size: 18, color: _amber);
      case DiagStatus.fail:
        return const Icon(Icons.cancel_rounded, size: 18, color: _red);
    }
  }
}

class _ActionButton extends StatefulWidget {
  final String label;
  final IconData icon;
  final bool enabled;
  final VoidCallback onPressed;

  const _ActionButton({
    required this.label,
    required this.icon,
    required this.enabled,
    required this.onPressed,
  });

  @override
  State<_ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<_ActionButton> {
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
              Text(
                widget.label.toUpperCase(),
                style: AppText.body(
                  size: Layout.meta(w),
                  weight: 700,
                  letterSpacing: 1.8,
                  color: on ? AppColors.white : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
