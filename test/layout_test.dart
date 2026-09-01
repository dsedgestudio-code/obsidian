import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obsidian/constants/app_theme.dart';
import 'package:obsidian/constants/layout.dart';
import 'package:obsidian/widgets/marquee_item.dart';
import 'package:obsidian/widgets/skeleton.dart';

/// Substitute for a screenshot round: render the real widgets at the sizes that
/// ship and fail on any overflow. A type-scale overhaul's most likely defect is
/// bigger text in a box that did not grow with it, and RenderFlex overflow is
/// reported as an exception rather than a test failure unless it is caught.
Future<void> pumpAt(
  WidgetTester tester,
  Size size,
  Widget child,
) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(MaterialApp(
    theme: buildObsidianTheme(),
    home: Scaffold(body: child),
  ));
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  // 1080p panel, and a dev browser window.
  const tv = Size(1920, 1080);
  const dev = Size(1280, 800);
  const narrow = Size(640, 480);

  group('marquee renders without overflow', () {
    for (final (name, size) in [('tv', tv), ('dev', dev), ('narrow', narrow)]) {
      testWidgets('at $name', (tester) async {
        await pumpAt(
          tester,
          size,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 1; i <= 4; i++)
                MarqueeItem(
                  ordinal: i,
                  title: 'Free Films',
                  description: 'NOIR  ·  SCI-FI  ·  SILENT ERA',
                  accent: const Color(0xFFDF2531),
                  autofocus: i == 1,
                  onSelect: () {},
                ),
            ],
          ),
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('skeletons render without overflow', () {
    testWidgets('row skeleton at tv', (tester) async {
      await pumpAt(tester, tv, const SizedBox(height: 340, child: RowSkeleton()));
      expect(tester.takeException(), isNull);
    });

    testWidgets('hero skeleton at tv', (tester) async {
      await pumpAt(tester, tv, const HeroSkeleton());
      expect(tester.takeException(), isNull);
    });

    testWidgets('hero skeleton at narrow', (tester) async {
      await pumpAt(tester, narrow, const HeroSkeleton());
      expect(tester.takeException(), isNull);
    });

    testWidgets('grid skeleton at tv', (tester) async {
      await pumpAt(tester, tv, const GridSkeleton());
      expect(tester.takeException(), isNull);
    });

    testWidgets('detail skeleton at tv', (tester) async {
      await pumpAt(tester, tv, const DetailSkeleton());
      expect(tester.takeException(), isNull);
    });
  });

  group('type scale', () {
    // The whole point of the overhaul: a 1080p panel viewed from ten feet needs
    // materially larger type than a phone. If someone flattens the scale back
    // toward phone sizes, this fails.
    test('scales up for panel widths', () {
      expect(Layout.scale(1920), greaterThan(Layout.scale(800)));
      expect(Layout.body(1920), greaterThan(18.0));
      expect(Layout.sectionLabel(1920), greaterThan(25.0));
      expect(Layout.displayL(1920), greaterThan(50.0));
    });

    test('hierarchy steps are unambiguous at every width', () {
      for (final w in [560.0, 900.0, 1280.0, 1920.0]) {
        expect(Layout.displayXL(w), greaterThan(Layout.displayL(w)));
        expect(Layout.displayL(w), greaterThan(Layout.displayM(w)));
        expect(Layout.displayM(w), greaterThan(Layout.sectionLabel(w)));
        expect(Layout.sectionLabel(w), greaterThan(Layout.bodyLarge(w)));
        expect(Layout.bodyLarge(w), greaterThan(Layout.body(w)));
        expect(Layout.body(w), greaterThan(Layout.meta(w)));
      }
    });

    test('poster cards keep the 2:3 ratio at every width', () {
      for (final w in [560.0, 900.0, 1280.0, 1920.0]) {
        expect(Layout.posterHeight(w) / Layout.cardWidth(w), closeTo(1.5, 0.001));
      }
    });

    test('gutters grow with the screen', () {
      expect(Layout.gutter(1920), greaterThan(Layout.gutter(640)));
    });
  });
}
