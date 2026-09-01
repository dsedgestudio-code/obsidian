import 'package:flutter/widgets.dart';

/// One place that decides how big things are.
///
/// The governing fact is viewing distance. A 1080p panel runs at devicePixelRatio
/// 1.0, so a logical pixel is a physical pixel — and at ten feet, 12px type
/// subtends about the same angle as 5px type on a laptop at arm's length. The
/// original sizes here were phone sizes. Everything below is scaled for the room,
/// not the hand, which is the single largest thing separating this from feeling
/// like a real TV product.
///
/// Breakpoints are on WIDTH because that is what changes between a dev browser
/// window and the panel.
class Layout {
  const Layout._();

  static bool isCompact(double w) => w < 700;
  static bool isWide(double w) => w >= 1100;

  /// Multiplier applied to every type size. A dev browser window gets phone-ish
  /// sizes so the layout is inspectable; the panel gets room-sized type.
  static double scale(double w) {
    if (w >= 1600) return 1.30;
    if (w >= 1280) return 1.18; // 1080p panel lands here
    if (w >= 900) return 1.0;
    return 0.86;
  }

  // ---------------------------------------------------------------- cards
  static double cardWidth(double w) {
    if (w >= 1400) return 196;
    if (w >= 1100) return 176;
    if (w >= 700) return 150;
    return 124;
  }

  /// TMDB posters are 2:3 exactly. Holding the ratio means a card never crops
  /// or letterboxes, and nothing reflows when the image lands.
  static double posterHeight(double w) => cardWidth(w) * 1.5;

  /// Room for two lines of title at the scaled body size, plus breathing space.
  static double labelHeight(double w) => 30 + (18 * scale(w));

  static double cardHeight(double w) => posterHeight(w) + labelHeight(w);

  // --------------------------------------------------------------- spacing
  /// Generous side margin is most of what reads as "premium" on a TV, and it
  /// doubles as overscan safety on panels that crop the edges.
  static double gutter(double w) {
    if (w >= 1400) return 64;
    if (w >= 1100) return 48;
    if (w >= 700) return 32;
    return 20;
  }

  static double rowGap(double w) => isCompact(w) ? 12 : 18;

  /// Vertical space between rows. Rows need more air than cards need beside
  /// each other, or the page reads as a wall.
  static double sectionGap(double w) => isCompact(w) ? 22 : 38;

  static int gridColumns(double w) {
    if (w >= 1600) return 6;
    if (w >= 1280) return 5;
    if (w >= 900) return 4;
    if (w >= 560) return 3;
    return 2;
  }

  static double heroHeight(Size size) =>
      (size.height * 0.56).clamp(300.0, 620.0);

  // ------------------------------------------------------------------ type
  /// The wordmark. Playfair is a Didone — a poster face — so it is used at
  /// poster scale or not at all.
  static double displayXL(double w) => 62 * scale(w);

  /// Hero titles and the focused launcher row.
  static double displayL(double w) => 40 * scale(w);

  /// Detail-screen title.
  static double displayM(double w) => 30 * scale(w);

  /// Row headers. Previously 17px, which is why every row read as a caption
  /// rather than a chapter.
  static double sectionLabel(double w) => 21 * scale(w);

  static double body(double w) => 14.5 * scale(w);

  static double bodyLarge(double w) => 16.5 * scale(w);

  /// Uppercase tracked meta — years, ratings, tags, nav labels.
  static double meta(double w) => 11.5 * scale(w);

  static double cardTitle(double w) => 12.5 * scale(w);
}
