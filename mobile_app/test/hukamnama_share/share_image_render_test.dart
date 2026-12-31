import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nitnem/core/hukamnama_share/share_image_layout.dart';
import 'package:nitnem/core/hukamnama_share/share_image_maker.dart';
import 'package:nitnem/core/hukamnama_share/share_image_palette.dart';
import 'package:nitnem/core/hukamnama_share/share_image_painter.dart';
import 'package:nitnem/models/hukamnama_model.dart';

import 'test_helpers.dart';

Future<ui.Image> _decodePng(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  try {
    final frame = await codec.getNextFrame();
    return frame.image;
  } finally {
    codec.dispose();
  }
}

void main() {
  late Map<String, HukamnamaModel> fixtures;

  setUpAll(() async {
    await loadShareImageTestFonts();
    fixtures = loadHukamnamaFixtures();
  });

  testWidgets('renders Hukamnama and explanation PNGs at exactly 1080x1920',
      (tester) async {
    final model = fixtures['normal']!;
    final hPage = layoutHukamnamaPages(model).first;
    final ePage = layoutExplanationPages(model).first;

    final hBytes = await tester.runAsync(
      () => ShareImageMaker.renderPage(
        page: hPage,
        palette: ShareImagePalette.green,
      ),
    );
    final eBytes = await tester.runAsync(
      () => ShareImageMaker.renderPage(
        page: ePage,
        palette: ShareImagePalette.light,
      ),
    );

    expect(hBytes, isNotNull);
    expect(eBytes, isNotNull);

    await tester.runAsync(() async {
      final hImage = await _decodePng(hBytes!);
      final eImage = await _decodePng(eBytes!);
      try {
        expect(hImage.width, 1080);
        expect(hImage.height, 1920);
        expect(eImage.width, 1080);
        expect(eImage.height, 1920);
      } finally {
        hImage.dispose();
        eImage.dispose();
      }
    });
  });

  testWidgets('output bytes do not depend on view size, density, or text scale',
      (tester) async {
    final model = fixtures['normal']!;
    final page = layoutHukamnamaPages(model).first;

    Future<Uint8List> renderWithView({
      required Size physicalSize,
      required double dpr,
      required double textScale,
    }) async {
      tester.view.physicalSize = physicalSize;
      tester.view.devicePixelRatio = dpr;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 170,
                height: 170 * 16 / 9,
                child: CustomPaint(
                  painter: ShareImagePainter(
                    page: page,
                    palette: ShareImagePalette.green,
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      final bytes = await tester.runAsync(
        () => ShareImageMaker.renderPage(
          page: page,
          palette: ShareImagePalette.green,
        ),
      );
      return bytes!;
    }

    final smallBytes = await renderWithView(
      physicalSize: const Size(640, 1136),
      dpr: 2.0,
      textScale: 1.0,
    );
    final largeScaledBytes = await renderWithView(
      physicalSize: const Size(1440, 3200),
      dpr: 3.5,
      textScale: 2.0,
    );

    expect(largeScaledBytes, equals(smallBytes));
  });
}
