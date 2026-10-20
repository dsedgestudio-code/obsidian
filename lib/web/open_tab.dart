// Opens a link in a new browser tab. Only the web build does anything; the
// app's screens can call it without importing browser-only libraries.
export 'open_tab_stub.dart' if (dart.library.js_interop) 'open_tab_web.dart';
