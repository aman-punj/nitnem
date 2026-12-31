import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nitnem/core/hukamnama_share/share_image_layout.dart';
import 'package:nitnem/core/hukamnama_share/share_image_maker.dart';
import 'package:nitnem/core/hukamnama_share/share_image_palette.dart';

import 'test_helpers.dart';

void main() {
  final outputDirPath = Platform.environment['SHARE_SAMPLES_DIR'];
  final shouldRun = outputDirPath != null && outputDirPath.isNotEmpty;

  testWidgets(
    'writes sample PNG images when SHARE_SAMPLES_DIR is set',
    (tester) async {
      await loadShareImageTestFonts();
      final fixtures = loadHukamnamaFixtures();
      final outDir = Directory(outputDirPath!);
      if (!outDir.existsSync()) {
        outDir.createSync(recursive: true);
      }

      await tester.runAsync(() async {
        final logo = await ShareImageMaker.loadLogo();
        try {
          for (final entry in fixtures.entries) {
            final fixtureName = entry.key;
            final model = entry.value;
            final themes = fixtureName == 'normal'
                ? ShareImageTheme.values
                : const [ShareImageTheme.green, ShareImageTheme.light];

            final hPages = layoutHukamnamaPages(model);
            final ePages = layoutExplanationPages(model);

            for (final theme in themes) {
              final palette = ShareImagePalette.of(theme);

              for (final page in hPages) {
                final bytes = await ShareImageMaker.renderPage(
                  page: page,
                  palette: palette,
                  logoImage: logo,
                );
                File(
                  '${outDir.path}/${theme.name}-h-$fixtureName-${page.pageNumber}.png',
                ).writeAsBytesSync(bytes);
              }

              for (final page in ePages) {
                final bytes = await ShareImageMaker.renderPage(
                  page: page,
                  palette: palette,
                  logoImage: logo,
                );
                File(
                  '${outDir.path}/${theme.name}-e-$fixtureName-${page.pageNumber}.png',
                ).writeAsBytesSync(bytes);
              }
            }
          }
        } finally {
          logo.dispose();
        }
      });
    },
    skip: !shouldRun,
  );
}
