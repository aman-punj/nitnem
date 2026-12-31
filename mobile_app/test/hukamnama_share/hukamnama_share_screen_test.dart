import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/font_size_controller.dart';
import 'package:nitnem/controllers/theme_controller.dart';
import 'package:nitnem/core/design_system/models/theme_config.dart';
import 'package:nitnem/core/design_system/theme/app_theme.dart';
import 'package:nitnem/core/hukamnama_share/share_image_layout.dart';
import 'package:nitnem/core/hukamnama_share/share_image_palette.dart';
import 'package:nitnem/models/hukamnama_model.dart';
import 'package:nitnem/screens/hukamnama_share_screen.dart';
import 'package:nitnem/services/localization_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_helpers.dart';

ShareImagePage _fakePage(ShareImageKind kind, int number, int count) {
  return ShareImagePage(
    kind: kind,
    title: ShareImageMetrics.titleText,
    dateLine: '31 December 2026',
    heading: kind == ShareImageKind.explanation
        ? ShareImageMetrics.explanationHeadingText
        : null,
    blocks: const ['line'],
    fontSize: 40,
    lineHeight: 56,
    blockGap: 1,
    pageNumber: number,
    pageCount: count,
  );
}

ThemeData _appTheme(String themeId) =>
    AppTheme.resolve(ThemeConfig(themeId: themeId));

Future<void> _setupControllers({String? selectedTheme}) async {
  Get.testMode = true;
  Get.reset();
  SharedPreferences.setMockInitialValues({
    if (selectedTheme == 'green') 'theme_is_green': true,
    if (selectedTheme == 'purple') 'theme_is_purple': true,
    if (selectedTheme == 'dark') 'theme_is_dark': true,
    if (selectedTheme == 'light') 'theme_is_light': true,
  });
  await SharedPrefsService.resetForTest();
  Get.put(FontSizeController());
  if (selectedTheme != null) {
    Get.put(ThemeController());
  }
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

Future<void> _pumpScreen(
  WidgetTester tester, {
  required HukamnamaModel data,
  String themeId = 'green',
  String? registeredTheme,
  String lang = 'en',
  Size size = const Size(390, 844),
  double textScale = 1.0,
  ShareImagesAction? onShare,
  ShareImagesAction? onSave,
  bool wait = true,
}) async {
  LocalizationService.debugLanguage = lang;
  await _setupControllers(selectedTheme: registeredTheme);

  tester.view.physicalSize = size * 2;
  tester.view.devicePixelRatio = 2.0;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    LocalizationService.debugLanguage = 'en';
  });

  await tester.pumpWidget(
    MaterialApp(
      key: UniqueKey(),
      theme: _appTheme(themeId),
      home: HukamnamaShareScreen(
        key: UniqueKey(),
        data: data,
        onShare: onShare ?? (_, __, ___) async {},
        onSave: onSave ?? (_, __, ___) async {},
      ),
    ),
  );
  if (wait) {
    await _waitForLoaded(tester);
  }
}

void main() {
  late Map<String, HukamnamaModel> fixtures;

  setUpAll(() async {
    stubGoogleFontsWithMuktaMahee();
    await loadShareImageTestFonts();
    fixtures = loadHukamnamaFixtures();
  });

  group('ShareCardSelection', () {
    test('starts with both selected and prevents deselecting the last one', () {
      final selection = ShareCardSelection(hasExplanation: true);
      expect(selection.hukamnamaSelected, isTrue);
      expect(selection.explanationSelected, isTrue);
      expect(selection.isLastSelected(ShareImageKind.hukamnama), isFalse);

      expect(selection.toggle(ShareImageKind.explanation), isTrue);
      expect(selection.explanationSelected, isFalse);
      expect(selection.isLastSelected(ShareImageKind.hukamnama), isTrue);

      // Cannot turn off the last selected card.
      expect(selection.toggle(ShareImageKind.hukamnama), isFalse);
      expect(selection.hukamnamaSelected, isTrue);

      // Can switch after re-selecting the other.
      expect(selection.toggle(ShareImageKind.explanation), isTrue);
      expect(selection.toggle(ShareImageKind.hukamnama), isTrue);
      expect(selection.hukamnamaSelected, isFalse);
      expect(selection.isLastSelected(ShareImageKind.explanation), isTrue);
      expect(selection.toggle(ShareImageKind.explanation), isFalse);
    });

    test('single-card mode keeps Hukamnama selected and rejects explanation', () {
      final selection = ShareCardSelection(hasExplanation: false);
      expect(selection.hukamnamaSelected, isTrue);
      expect(selection.explanationSelected, isFalse);
      expect(selection.isLastSelected(ShareImageKind.hukamnama), isTrue);
      expect(selection.toggle(ShareImageKind.hukamnama), isFalse);
      expect(selection.toggle(ShareImageKind.explanation), isFalse);
    });

    test('selectedPages preserves order and count', () {
      final hPages = [
        _fakePage(ShareImageKind.hukamnama, 1, 2),
        _fakePage(ShareImageKind.hukamnama, 2, 2),
      ];
      final ePages = [
        _fakePage(ShareImageKind.explanation, 1, 3),
        _fakePage(ShareImageKind.explanation, 2, 3),
        _fakePage(ShareImageKind.explanation, 3, 3),
      ];
      final selection = ShareCardSelection(hasExplanation: true);
      expect(
        selection.selectedPages(
          hukamnamaPages: hPages,
          explanationPages: ePages,
        ),
        [...hPages, ...ePages],
      );

      selection.toggle(ShareImageKind.hukamnama);
      expect(
        selection.selectedPages(
          hukamnamaPages: hPages,
          explanationPages: ePages,
        ),
        ePages,
      );
    });
  });

  group('resolveInitialShareTheme', () {
    test('maps green, purple, light, dark, auto, and missing controller', () {
      expect(
        resolveInitialShareTheme(Brightness.light, selectedTheme: 'green'),
        ShareImageTheme.green,
      );
      expect(
        resolveInitialShareTheme(Brightness.light, selectedTheme: 'purple'),
        ShareImageTheme.purple,
      );
      expect(
        resolveInitialShareTheme(Brightness.light, selectedTheme: 'auto'),
        ShareImageTheme.light,
      );
      expect(
        resolveInitialShareTheme(Brightness.dark, selectedTheme: 'auto'),
        ShareImageTheme.dark,
      );
      expect(
        resolveInitialShareTheme(Brightness.light, selectedTheme: 'light'),
        ShareImageTheme.light,
      );
      expect(
        resolveInitialShareTheme(Brightness.dark, selectedTheme: 'dark'),
        ShareImageTheme.dark,
      );

      // Works without ThemeController registered.
      Get.reset();
      expect(
        resolveInitialShareTheme(Brightness.light),
        ShareImageTheme.light,
      );
      expect(
        resolveInitialShareTheme(Brightness.dark),
        ShareImageTheme.dark,
      );
    });
  });

  group('HukamnamaShareScreen', () {
    testWidgets('shows right share counts for normal, very_long, and no explanation',
        (tester) async {
      await _pumpScreen(tester, data: fixtures['normal']!, registeredTheme: 'green');
      expect(find.text('Share 2 images'), findsOneWidget);
      expect(find.text('Hukamnama'), findsOneWidget);
      expect(find.text('Explanation'), findsOneWidget);

      await tester.tap(find.text('Explanation'));
      await tester.pump();
      expect(find.text('Share 1 image'), findsOneWidget);

      // Tapping last selected card does nothing.
      await tester.tap(find.text('Hukamnama'));
      await tester.pump();
      expect(find.text('Share 1 image'), findsOneWidget);

      await _pumpScreen(tester, data: fixtures['very_long']!, registeredTheme: 'green');
      expect(find.text('Hukamnama (2)'), findsOneWidget);
      expect(find.text('Explanation (3)'), findsOneWidget);
      expect(find.text('Share 5 images'), findsOneWidget);

      await tester.tap(find.text('Explanation (3)'));
      await tester.pump();
      expect(find.text('Share 2 images'), findsOneWidget);

      await tester.tap(find.text('Explanation (3)'));
      await tester.pump();
      await tester.tap(find.text('Hukamnama (2)'));
      await tester.pump();
      expect(find.text('Share 3 images'), findsOneWidget);

      final noExplanation = HukamnamaModel(
        date: fixtures['normal']!.date,
        gurmukhi: fixtures['normal']!.gurmukhi,
        translationEnglish: '',
        translationPunjabi: '',
        source: fixtures['normal']!.source,
      );
      await _pumpScreen(tester, data: noExplanation, registeredTheme: 'green');
      expect(find.text('Hukamnama'), findsOneWidget);
      expect(find.text('Explanation'), findsNothing);
      expect(find.text('Share 1 image'), findsOneWidget);
    });

    testWidgets('starts on app theme and changing dot never changes app theme',
        (tester) async {
      final cases = [
        (registered: 'green', themeId: 'green', expected: ShareImageTheme.green),
        (registered: 'purple', themeId: 'purple', expected: ShareImageTheme.purple),
        (registered: 'light', themeId: 'sacred_radiance_light', expected: ShareImageTheme.light),
        (registered: 'dark', themeId: 'sacred_radiance_dark', expected: ShareImageTheme.dark),
        (registered: 'auto', themeId: 'sacred_radiance_light', expected: ShareImageTheme.light),
        (registered: 'auto', themeId: 'sacred_radiance_dark', expected: ShareImageTheme.dark),
        (registered: null, themeId: 'sacred_radiance_dark', expected: ShareImageTheme.dark),
      ];

      for (final c in cases) {
        ShareImagePalette? receivedPalette;
        await _pumpScreen(
          tester,
          data: fixtures['normal']!,
          themeId: c.themeId,
          registeredTheme: c.registered,
          onShare: (_, __, palette) async {
            receivedPalette = palette;
          },
        );
        await tester.tap(find.text('Share 2 images'));
        await tester.pump();
        expect(receivedPalette?.theme, c.expected,
            reason: 'registered=${c.registered}, themeId=${c.themeId}');
      }

      // Changing colour dot changes only callback palette, not ThemeController.
      ShareImagePalette? receivedPalette;
      List<ShareImagePage>? receivedPages;
      await _pumpScreen(
        tester,
        data: fixtures['normal']!,
        themeId: 'green',
        registeredTheme: 'green',
        onShare: (_, pages, palette) async {
          receivedPages = pages;
          receivedPalette = palette;
        },
      );
      await tester.tap(find.text('Purple'));
      await tester.pump();
      await tester.tap(find.text('Hukamnama'));
      await tester.pump();
      await tester.tap(find.text('Share 1 image'));
      await tester.pump();

      expect(Get.find<ThemeController>().selectedTheme.value, 'green');
      expect(receivedPalette?.theme, ShareImageTheme.purple);
      expect(receivedPages, hasLength(1));
      expect(receivedPages!.first.kind, ShareImageKind.explanation);
    });

    testWidgets('disables buttons while loading', (tester) async {
      await _pumpScreen(
        tester,
        data: fixtures['normal']!,
        registeredTheme: 'green',
        wait: false,
      );
      // After initial frame, before async logo load finishes.
      final saveBtn = tester.widget<OutlinedButton>(find.byType(OutlinedButton));
      final shareBtn = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(saveBtn.onPressed, isNull);
      expect(shareBtn.onPressed, isNull);

      await _waitForLoaded(tester);
    });

    testWidgets('prevents double tap and shows error snackbar on throw',
        (tester) async {
      final shareCompleter = Completer<void>();
      var shareCalls = 0;

      await _pumpScreen(
        tester,
        data: fixtures['normal']!,
        registeredTheme: 'green',
        onShare: (_, __, ___) {
          shareCalls++;
          return shareCompleter.future;
        },
        onSave: (_, __, ___) async {
          throw StateError('disk full');
        },
      );

      await tester.tap(find.text('Share 2 images'));
      await tester.pump();
      expect(shareCalls, 1);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      expect(
        tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
        isNull,
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);

      await tester.tap(find.text('Share 2 images'), warnIfMissed: false);
      await tester.pump();
      expect(shareCalls, 1);

      shareCompleter.complete();
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(
        tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
        isNotNull,
      );

      await tester.tap(find.text('Save'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        find.text('Could not make the image. Please try again.'),
        findsOneWidget,
      );
      expect(
        tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
        isNotNull,
      );
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNotNull,
      );
    });

    testWidgets('exposes semantics labels and selected states', (tester) async {
      final handle = tester.ensureSemantics();
      try {
        await _pumpScreen(
          tester,
          data: fixtures['normal']!,
          registeredTheme: 'green',
        );

        final hukamnamaNode = tester.getSemantics(find.text('Hukamnama'));
        final explanationNode = tester.getSemantics(find.text('Explanation'));
        final greenDot = tester.getSemantics(find.text('Green'));
        final lightDot = tester.getSemantics(find.text('Light'));

        expect(
          hukamnamaNode,
          matchesSemantics(
            isButton: true,
            isSelected: true,
            hasSelectedState: true,
            hasTapAction: true,
            label: 'Hukamnama',
          ),
        );
        expect(
          explanationNode,
          matchesSemantics(
            isButton: true,
            isSelected: true,
            hasSelectedState: true,
            hasTapAction: true,
            label: 'Explanation',
          ),
        );
        expect(
          greenDot,
          matchesSemantics(
            isButton: true,
            isSelected: true,
            hasSelectedState: true,
            hasTapAction: true,
            label: 'Green',
          ),
        );
        expect(
          lightDot,
          matchesSemantics(
            isButton: true,
            isSelected: false,
            hasSelectedState: true,
            hasTapAction: true,
            label: 'Light',
          ),
        );

        // Deselect explanation so Hukamnama is last selected: must NOT claim disabled.
        await tester.tap(find.text('Explanation'));
        await tester.pump();
        final lastNode = tester.getSemantics(find.text('Hukamnama'));
        expect(
          lastNode,
          matchesSemantics(
            isButton: true,
            isSelected: true,
            hasSelectedState: true,
            hasTapAction: true,
            label: 'Hukamnama',
          ),
        );
        expect(
          lastNode,
          isNot(matchesSemantics(hasEnabledState: true, isEnabled: false)),
        );
        expect(
          tester.getSemantics(find.text('Explanation')),
          matchesSemantics(
            isButton: true,
            isSelected: false,
            hasSelectedState: true,
            hasTapAction: true,
            label: 'Explanation',
          ),
        );
      } finally {
        handle.dispose();
      }
    });

    testWidgets('labels never break inside a word with large text',
        (tester) async {
      await _pumpScreen(
        tester,
        data: fixtures['very_long']!,
        size: const Size(320, 568),
        textScale: 2.0,
      );
      for (final (label, rowHeight) in [
        ('Hukamnama (2)', 44.0),
        ('Explanation (3)', 44.0),
        ('Purple', 36.0),
      ]) {
        final text = find.text(label, skipOffstage: false);
        expect(tester.renderObject<RenderBox>(text).size.height,
            closeTo(rowHeight, 1),
            reason: label);
      }
    });

    testWidgets('does not overflow at 320x568 and text scale 2.0 across languages and themes',
        (tester) async {
      const themeCases = [
        (registered: 'green', themeId: 'green'),
        (registered: 'light', themeId: 'sacred_radiance_light'),
        (registered: 'dark', themeId: 'sacred_radiance_dark'),
        (registered: 'purple', themeId: 'purple'),
      ];
      for (final t in themeCases) {
        for (final lang in const ['en', 'pa']) {
          await _pumpScreen(
            tester,
            data: fixtures['very_long']!,
            themeId: t.themeId,
            registeredTheme: t.registered,
            lang: lang,
            size: const Size(320, 568),
            textScale: 2.0,
          );
          expect(tester.takeException(), isNull,
              reason: 'overflow for theme=${t.registered} lang=$lang');
        }
      }
    });
  });
}
