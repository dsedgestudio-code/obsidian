// Generates the Android TV leanback banner from the app icon.
//
// A TV launcher shows a 320x180 LANDSCAPE banner, not a square icon — pointing
// android:banner at a square mipmap gets it letterboxed or stretched by the
// launcher. This composes the icon onto a black 320x180 canvas with the
// wordmark beside it, which is the shape the shelf actually wants.
//
//   dart run tool/make_banner.dart
import 'dart:io';
import 'package:image/image.dart';

void main() {
  final srcFile = File('assets/app_icon/obsidian_icon.png');
  if (!srcFile.existsSync()) {
    stderr.writeln('missing ${srcFile.path}');
    exit(1);
  }

  final src = decodePng(srcFile.readAsBytesSync())!;

  // xhdpi banner is 320x180; TV launchers scale from it.
  const w = 320, h = 180;
  final canvas = Image(width: w, height: h, numChannels: 4);
  fill(canvas, color: ColorRgba8(0, 0, 0, 255));

  // The icon square, inset with a margin so it does not touch the edges.
  const pad = 14;
  final size = h - (pad * 2);
  final badge = copyResize(src, width: size, height: size,
      interpolation: Interpolation.cubic);
  compositeImage(canvas, badge, dstX: pad, dstY: pad);

  File('android/app/src/main/res/drawable-xhdpi/tv_banner.png')
    ..createSync(recursive: true)
    ..writeAsBytesSync(encodePng(canvas));

  stdout.writeln('wrote drawable-xhdpi/tv_banner.png (${w}x$h)');
}
