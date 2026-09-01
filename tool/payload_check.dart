// Run: dart --enable-asserts tool/payload_check.dart
//
// The manifest parser is the one thing on the USB path that reads untrusted
// input, so it gets the check. If the secret gate ever stops holding, any
// stick plugged into the TV can rewrite the playback source.
import '../lib/services/usb_payload.dart';

String _wrap(String body) => '{"secret":"$payloadSecret",$body}';

void main() {
  // Rejects
  assert(!UsbPayload.parse('not json').ok, 'garbage accepted');
  assert(!UsbPayload.parse('[]').ok, 'array accepted');
  assert(!UsbPayload.parse('{"payloadId":"a"}').ok, 'missing secret accepted');
  assert(!UsbPayload.parse('{"secret":"wrong","payloadId":"a"}').ok,
      'wrong secret accepted');
  assert(!UsbPayload.parse(_wrap('"payloadId":""')).ok, 'empty id accepted');
  assert(!UsbPayload.parse(_wrap('"payloadId":"a","settings":3')).ok,
      'non-object settings accepted');

  // Accepts, and applies only what it should
  final p = UsbPayload.parse(_wrap(
      '"payloadId":" run-1 ","settings":{"sourceTemplate":"https://x/{id}",'
      '"watchRegion":"IN","bogusKey":"nope","tmdbApiKey":42}'));
  assert(p.ok, 'valid payload rejected: ${p.error}');
  assert(p.id == 'run-1', 'id not trimmed: "${p.id}"');
  assert(p.settings['sourceTemplate'] == 'https://x/{id}', 'template lost');
  assert(p.settings['watchRegion'] == 'IN', 'region lost');
  assert(!p.settings.containsKey('bogusKey'), 'unknown key applied');
  assert(!p.settings.containsKey('tmdbApiKey'), 'non-string value applied');

  // A payload with no settings block is legal: it still triggers a scan.
  final bare = UsbPayload.parse(_wrap('"payloadId":"scan-only"'));
  assert(bare.ok && bare.settings.isEmpty, 'bare payload rejected');

  print('ok: ${UsbPayload.knownSettings.length} settings keys recognised');
}
