// Run: dart tool/script_preview.dart
// Prints the generated .bat so it can be eyeballed without a device.
import '../lib/services/package_triage.dart';

void main() {
  final e = PackageTriage.classify([
    {'packageName': 'com.google.android.gms', 'label': 'Google Play services',
     'system': true, 'enabled': true},
  ], ourPackage: 'com.merlin.obsidian', currentHome: null, obsidianIsHome: false);
  print(PackageTriage.optimizeScript(e, windows: true));
}
