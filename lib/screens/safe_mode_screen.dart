import 'package:flutter/material.dart';

import '../services/launcher_service.dart';
import '../services/safe_mode.dart';

/// The screen shown after Obsidian has failed to start twice in a row.
///
/// Deliberately built from nothing but Flutter itself — no app theme, no
/// services, no fonts, no images. Everything this project normally leans on is
/// a thing that could be the reason start-up failed, and a recovery screen
/// that can crash is not a recovery screen. Plain Material and system text
/// will render on a device where the rest of the app will not.
///
/// By the time anyone reads this, [SafeMode.begin] has already given up the
/// HOME role, so the TV is recoverable with the remote's HOME button whether
/// or not anybody presses anything here.
class SafeModeScreen extends StatefulWidget {
  const SafeModeScreen({super.key});

  @override
  State<SafeModeScreen> createState() => _SafeModeScreenState();
}

class _SafeModeScreenState extends State<SafeModeScreen> {
  String? _note;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF101010),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(48),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Obsidian did not start',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 34,
                    fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 20),
              Text(
                'It failed ${SafeMode.instance.strikes} times in a row, so it '
                'has stopped being the home screen.\n\n'
                'Press the HOME button on the remote and the TV will go back '
                'to its own launcher. Nothing is broken and nothing was lost.',
                style: const TextStyle(
                    color: Colors.white70, fontSize: 20, height: 1.5),
              ),
              const SizedBox(height: 36),
              Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  // Autofocused so a remote can act on it with no pointer.
                  ElevatedButton(
                    autofocus: true,
                    onPressed: () async {
                      await SafeMode.instance.reset();
                      if (!context.mounted) return;
                      setState(() => _note =
                          'Cleared. Restart the TV, or open Obsidian again '
                          'from the apps list.');
                    },
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child:
                          Text('Try a normal start', style: TextStyle(fontSize: 18)),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () async {
                      final opened =
                          await LauncherService.instance.openHomeSettings();
                      if (!context.mounted) return;
                      setState(() => _note = opened
                          ? null
                          : 'This TV has no Settings app for that. Just press '
                              'HOME on the remote instead.');
                    },
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: Text('Choose a home screen',
                          style: TextStyle(fontSize: 18, color: Colors.white)),
                    ),
                  ),
                ],
              ),
              if (_note != null) ...[
                const SizedBox(height: 28),
                Text(_note!,
                    style: const TextStyle(color: Colors.amber, fontSize: 17)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
