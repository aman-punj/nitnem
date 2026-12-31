import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/font_size_controller.dart';
import 'package:nitnem/controllers/theme_controller.dart';
import 'package:nitnem/core/design_system/models/theme_config.dart';
import 'package:nitnem/core/design_system/theme/app_theme.dart';
import 'package:nitnem/models/hukamnama_model.dart';
import 'package:nitnem/screens/hukamnama_share_screen.dart';
import 'package:nitnem/services/localization_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_helpers.dart';

Future<void> _loadMaterialIconsFont() async {
  final flutterBin = File(Platform.resolvedExecutable);
  final candidates = [
    Platform.environment['FLUTTER_ROOT'] != null
        ? '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf'
        : null,
    '${flutterBin.parent.parent.path}/artifacts/material_fonts/MaterialIcons-Regular.otf',
    '${flutterBin.parent.parent.parent.path}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ].whereType<String>();

  File? fontFile;
  for (final path in candidates) {
    final file = File(path);
    if (file.existsSync()) {
      fontFile = file;
      break;
    }
  }
  if (fontFile == null) {
    throw StateError('MaterialIcons-Regular.otf not found in Flutter SDK cache');
  }

  final bytes = fontFile.readAsBytesSync();
  final loader = FontLoader('MaterialIcons')
    ..addFont(Future.value(ByteData.sublistView(bytes)));
  await loader.load();
}

Future<void> _waitForLoaded(WidgetTester tester) async {
  for (var i = 0; i < 60; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
    if (find.byType(CircularProgressIndicator).evaluate().isEmpty) return;
  }
}

void main() {
  final outputDirPath = Platform.environment['SHARE_SAMPLES_DIR'];
  final shouldRun = outputDirPath != null && outputDirPath.isNotEmpty;

  testWidgets(
    'writes preview screen screenshots when SHARE_SAMPLES_DIR is set',
    (tester) async {
      stubGoogleFontsWithMuktaMahee();
      await loadShareImageTestFonts();
      await _loadMaterialIconsFont();
      final fixtures = loadHukamnamaFixtures();

      final outDir = Directory(outputDirPath!);
      if (!outDir.existsSync()) {
        outDir.createSync(recursive: true);
      }

      Future<void> capture({
        required String filename,
        required String themeId,
        required String registeredTheme,
        required String lang,
        required HukamnamaModel data,
        Size size = const Size(390, 844),
        bool deselectExplanation = false,
      }) async {
        LocalizationService.debugLanguage = lang;
        Get.testMode = true;
        Get.reset();
        SharedPreferences.setMockInitialValues({
          if (registeredTheme == 'green') 'theme_is_green': true,
          if (registeredTheme == 'purple') 'theme_is_purple': true,
          if (registeredTheme == 'dark') 'theme_is_dark': true,
          if (registeredTheme == 'light') 'theme_is_light': true,
        });
        await SharedPrefsService.resetForTest();
        Get.put(FontSizeController());
        Get.put(ThemeController());

        tester.view.physicalSize = size * 2;
        tester.view.devicePixelRatio = 2.0;

        final boundaryKey = GlobalKey();
        await tester.pumpWidget(
          RepaintBoundary(
            key: boundaryKey,
            child: MaterialApp(
              key: UniqueKey(),
              debugShowCheckedModeBanner: false,
              theme: AppTheme.resolve(ThemeConfig(themeId: themeId)),
              home: HukamnamaShareScreen(
                key: UniqueKey(),
                data: data,
                onShare: (_, __, ___) async {},
                onSave: (_, __, ___) async {},
              ),
            ),
          ),
        );
        await _waitForLoaded(tester);

        if (deselectExplanation) {
          await tester.tap(find.text('Explanation'));
          await tester.pump(const Duration(milliseconds: 200));
        } else {
          await tester.pump(const Duration(milliseconds: 200));
        }

        await tester.runAsync(() async {
          final boundary = boundaryKey.currentContext!.findRenderObject()
              as RenderRepaintBoundary;
          final image = await boundary.toImage(pixelRatio: 2.0);
          try {
            final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
            File('${outDir.path}/$filename')
                .writeAsBytesSync(bytes!.buffer.asUint8List());
          } finally {
            image.dispose();
          }
        });
      }

      try {
        final normal = fixtures['normal']!;
        const themes = [
          (name: 'green', themeId: 'green'),
          (name: 'light', themeId: 'sacred_radiance_light'),
          (name: 'dark', themeId: 'sacred_radiance_dark'),
          (name: 'purple', themeId: 'purple'),
        ];

        for (final t in themes) {
          for (final lang in const ['en', 'pa']) {
            await capture(
              filename: 'preview-${t.name}-$lang.png',
              themeId: t.themeId,
              registeredTheme: t.name,
              lang: lang,
              data: normal,
            );
          }
        }

        await capture(
          filename: 'preview-small-pa.png',
          themeId: 'sacred_radiance_light',
          registeredTheme: 'light',
          lang: 'pa',
          data: normal,
          size: const Size(320, 568),
        );

        await capture(
          filename: 'preview-one-unselected.png',
          themeId: 'green',
          registeredTheme: 'green',
          lang: 'en',
          data: normal,
          deselectExplanation: true,
        );

        await capture(
          filename: 'preview-no-explanation.png',
          themeId: 'green',
          registeredTheme: 'green',
          lang: 'en',
          data: HukamnamaModel(
            date: normal.date,
            gurmukhi: normal.gurmukhi,
            translationEnglish: '',
            translationPunjabi: '',
            source: normal.source,
          ),
        );
      } finally {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        LocalizationService.debugLanguage = 'en';
      }
    },
    skip: !shouldRun,
  );
}
