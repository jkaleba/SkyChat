import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../tools/ui_preview.dart';

const capture = bool.fromEnvironment('STITCH_CAPTURE');
const verifyGoldens = bool.fromEnvironment('STITCH_GOLDENS');

Future<void> loadPreviewFonts() async {
  for (final (family, path) in const [
    ('Instrument Sans', 'InstrumentSans'),
    ('Wix Madefor Display', 'WixMadeforDisplay'),
    ('Red Hat Mono', 'RedHatMono'),
  ]) {
    final loader = FontLoader(family)
      ..addFont(rootBundle.load('assets/fonts/$path.ttf'));
    await loader.load();
  }
  final icons = FontLoader('MaterialIcons')
    ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
  await icons.load();
}

void main() {
  setUpAll(loadPreviewFonts);
  testWidgets('standalone preview menu opens the Groups fixture', (
    tester,
  ) async {
    await tester.pumpWidget(const SkyUiPreview());
    await tester.tap(find.text('Groups'));
    await tester.pumpAndSettle();
    expect(find.text('Create a group'), findsOneWidget);
    expect(find.text('Saved conversations'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final mode in [ThemeMode.light, ThemeMode.dark]) {
    for (final screen in PreviewScreen.values) {
      testWidgets('${screen.label} renders in ${mode.name}', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(412, 884);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final shadows = debugDisableShadows;
        debugDisableShadows = false;

        final frame = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: frame,
            child: SkyUiPreview(initial: screen, themeMode: mode),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        final entry = switch (screen) {
          PreviewScreen.create => find.text('Create a group'),
          PreviewScreen.nearby => find.text('Join a group'),
          PreviewScreen.details => find.byTooltip(
            'Group details and participants',
          ),
          _ => null,
        };
        if (entry != null) {
          await tester.tap(entry);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
        }
        expect(tester.takeException(), isNull);
        if (verifyGoldens &&
            {
              PreviewScreen.groups,
              PreviewScreen.chat,
              PreviewScreen.pairing,
            }.contains(screen)) {
          await expectLater(
            find.byKey(frame),
            matchesGoldenFile(
              '../design/verification/flutter-${screen.name}-${mode.name}.png',
            ),
          );
        }
        if (capture) {
          final boundary =
              frame.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
          final image = boundary.toImageSync(pixelRatio: 1);
          await tester.runAsync(() async {
            final data = await image.toByteData(format: ui.ImageByteFormat.png);
            final path =
                'design/verification/flutter-${screen.name}-${mode.name}.png';
            await File(path).writeAsBytes(data!.buffer.asUint8List());
          });
          image.dispose();
        }
        await tester.pumpWidget(const SizedBox.shrink());
        debugDisableShadows = shadows;
      });
    }
  }
}
