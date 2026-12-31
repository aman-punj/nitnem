import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gal/gal.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/font_size_controller.dart';
import 'package:nitnem/controllers/theme_controller.dart';
import 'package:nitnem/core/design_system/models/theme_config.dart';
import 'package:nitnem/core/design_system/theme/app_theme.dart';
import 'package:nitnem/core/hukamnama_share/share_image_layout.dart';
import 'package:nitnem/core/hukamnama_share/share_image_palette.dart';
import 'package:nitnem/models/hukamnama_model.dart';
import 'package:nitnem/screens/hukamnama_screen.dart';
import 'package:nitnem/screens/hukamnama_share_screen.dart';
import 'package:nitnem/services/hukamnama_share_service.dart';
import 'package:nitnem/services/localization_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'test_helpers.dart';

const String _expectedShareText =
    'Download Bani Sagar for daily Hukamnama, Nitnem and Kirtan 🙏\n'
    'https://play.google.com/store/apps/details?id=com.banisagar.app';

Future<void> _setupControllers({String theme = 'green'}) async {
  Get.testMode = true;
  Get.reset();
  SharedPreferences.setMockInitialValues({
    if (theme == 'green') 'theme_is_green': true,
    if (theme == 'purple') 'theme_is_purple': true,
    if (theme == 'dark') 'theme_is_dark': true,
    if (theme == 'light') 'theme_is_light': true,
  });
  await SharedPrefsService.resetForTest();
  Get.put(FontSizeController());
  Get.put(ThemeController());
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
  late Map<String, HukamnamaModel> fixtures;
  late Directory tempRoot;

  setUpAll(() async {
    stubGoogleFontsWithMuktaMahee();
    await loadShareImageTestFonts();
    fixtures = loadHukamnamaFixtures();
  });

  setUp(() async {
    tempRoot = Directory.systemTemp.createTempSync('hukamnama_share_test_');
    await _setupControllers();
    LocalizationService.debugLanguage = 'en';
  });

  tearDown(() {
    if (tempRoot.existsSync()) {
      tempRoot.deleteSync(recursive: true);
    }
    LocalizationService.debugLanguage = 'en';
  });

  group('HukamnamaShareService.share', () {
    testWidgets('uses exact share text in both languages with no subject',
        (tester) async {
      final captured = <ShareParams>[];
      final model = fixtures['normal']!;
      final pages = [
        ...layoutHukamnamaPages(model),
        ...layoutExplanationPages(model),
      ];

      final service = HukamnamaShareService(
        renderPages: ({required pages, required palette}) async => [
          for (var i = 0; i < pages.length; i++) Uint8List.fromList([137, 80, i]),
        ],
        shareFiles: (params) async {
          captured.add(params);
          return const ShareResult('', ShareResultStatus.success);
        },
        getTempDirectory: () async => tempRoot,
        now: () => DateTime.utc(2026, 12, 31, 10, 0),
      );

      for (final lang in const ['en', 'pa']) {
        LocalizationService.debugLanguage = lang;
        late BuildContext ctx;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) {
                ctx = context;
                return const Scaffold(body: SizedBox());
              },
            ),
          ),
        );
        await tester.runAsync(
          () => service.share(
            ctx,
            pages: pages,
            palette: ShareImagePalette.green,
            date: model.date,
          ),
        );
      }

      expect(captured, hasLength(2));
      for (final params in captured) {
        expect(params.text, _expectedShareText);
        expect(params.subject, isNull);
        expect(params.files, hasLength(2));
        expect(params.files![0].name, 'hukamnama-2026-12-31-1.png');
        expect(params.files![1].name, 'hukamnama-2026-12-31-2.png');
        expect(params.files![0].mimeType, 'image/png');
        expect(params.files![1].mimeType, 'image/png');
      }
    });

    testWidgets('writes real 1080x1920 PNGs in order for normal and very_long',
        (tester) async {
      ShareParams? lastParams;
      final service = HukamnamaShareService(
        shareFiles: (params) async {
          lastParams = params;
          return const ShareResult('', ShareResultStatus.success);
        },
        getTempDirectory: () async => tempRoot,
        now: () => DateTime.utc(2026, 12, 31, 10, 0),
      );

      late BuildContext capturedContext;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              capturedContext = context;
              return const Scaffold(body: SizedBox());
            },
          ),
        ),
      );

      final normal = fixtures['normal']!;
      final normalPages = [
        ...layoutHukamnamaPages(normal),
        ...layoutExplanationPages(normal),
      ];
      expect(normalPages.first.kind, ShareImageKind.hukamnama);
      expect(normalPages.last.kind, ShareImageKind.explanation);

      await tester.runAsync(
        () => service.share(
          capturedContext,
          pages: normalPages,
          palette: ShareImagePalette.green,
          date: normal.date,
        ),
      );
      expect(lastParams!.files, hasLength(2));

      await tester.runAsync(() async {
        for (var i = 0; i < lastParams!.files!.length; i++) {
          final file = lastParams!.files![i];
          expect(file.name, 'hukamnama-2026-12-31-${i + 1}.png');
          final bytes = File(file.path).readAsBytesSync();
          final codec = await ui.instantiateImageCodec(bytes);
          try {
            final frame = await codec.getNextFrame();
            expect(frame.image.width, 1080);
            expect(frame.image.height, 1920);
            frame.image.dispose();
          } finally {
            codec.dispose();
          }
        }
      });

      final veryLong = fixtures['very_long']!;
      final veryLongPages = [
        ...layoutHukamnamaPages(veryLong),
        ...layoutExplanationPages(veryLong),
      ];
      expect(veryLongPages, hasLength(5));

      await tester.runAsync(
        () => service.share(
          capturedContext,
          pages: veryLongPages,
          palette: ShareImagePalette.light,
          date: veryLong.date,
        ),
      );
      expect(lastParams!.files, hasLength(5));
      for (var i = 0; i < 5; i++) {
        expect(lastParams!.files![i].name, 'hukamnama-2026-12-26-${i + 1}.png');
      }
    });

    testWidgets('does not open the share menu once the preview is closed',
        (tester) async {
      for (final settle in [false, true]) {
        final rendering = Completer<List<Uint8List>>();
        var shareCalls = 0;
        final service = HukamnamaShareService(
          renderPages: ({required pages, required palette}) => rendering.future,
          shareFiles: (_) async {
            shareCalls++;
            return const ShareResult('', ShareResultStatus.success);
          },
          getTempDirectory: () async => tempRoot,
        );
        late BuildContext previewContext;
        await tester.pumpWidget(MaterialApp(
          key: UniqueKey(),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(builder: (context) {
                  previewContext = context;
                  return const Scaffold(body: Text('preview'));
                }),
              ),
              child: const Text('open'),
            ),
          ),
        ));
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();

        // Real file work has to start and finish outside the fake clock.
        late Future<void> sharing;
        await tester.runAsync(() async {
          sharing = service.share(
            previewContext,
            pages: layoutHukamnamaPages(fixtures['short']!),
            palette: ShareImagePalette.green,
            date: '2026-12-14',
          );
        });
        Navigator.of(previewContext).pop();
        // Both during the closing animation and after it.
        settle ? await tester.pumpAndSettle() : await tester.pump();
        await tester.runAsync(() async {
          rendering.complete([Uint8List.fromList([1])]);
          await sharing;
        });
        expect(shareCalls, 0, reason: 'settled=$settle');
        await tester.pumpAndSettle();
      }
    });

    testWidgets('cleans folders older than one day and keeps recent ones',
        (tester) async {
      final now = DateTime.utc(2026, 12, 31, 12, 0);
      final base = Directory('${tempRoot.path}/hukamnama_share')
        ..createSync(recursive: true);

      final oldDir = Directory(
        '${base.path}/${now.subtract(const Duration(hours: 25)).millisecondsSinceEpoch}-1',
      )..createSync();
      final recentDir = Directory(
        '${base.path}/${now.subtract(const Duration(hours: 2)).millisecondsSinceEpoch}-2',
      )..createSync();

      final usedDirs = <String>{};
      final service = HukamnamaShareService(
        renderPages: ({required pages, required palette}) async => [
          Uint8List.fromList([1, 2, 3]),
        ],
        shareFiles: (params) async {
          usedDirs.add(File(params.files!.first.path).parent.path);
          return const ShareResult('', ShareResultStatus.dismissed);
        },
        getTempDirectory: () async => tempRoot,
        now: () => now,
      );

      late BuildContext capturedContext;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.resolve(const ThemeConfig(themeId: 'green')),
          home: Builder(
            builder: (context) {
              capturedContext = context;
              return const Scaffold(body: SizedBox());
            },
          ),
        ),
      );

      final pages = [layoutHukamnamaPages(fixtures['short']!).first];
      await tester.runAsync(
        () => service.share(
          capturedContext,
          pages: pages,
          palette: ShareImagePalette.green,
          date: '2026/12/31 : bad',
        ),
      );
      await tester.runAsync(
        () => service.share(
          capturedContext,
          pages: pages,
          palette: ShareImagePalette.green,
          date: '2026-12-31',
        ),
      );

      expect(oldDir.existsSync(), isFalse);
      expect(recentDir.existsSync(), isTrue);
      expect(usedDirs, hasLength(2));
      // Cancelled share shows no snack bar message.
      expect(find.byType(SnackBar), findsNothing);
    });

    test('safeFileDate strips unsafe path characters', () {
      expect(HukamnamaShareService.safeFileDate('2026-12-31'), '2026-12-31');
      expect(
        HukamnamaShareService.safeFileDate(' 2026/12/31..bad '),
        '2026-12-31-bad',
      );
      expect(HukamnamaShareService.safeFileDate('   '), 'today');
    });
  });

  group('HukamnamaShareService.save and error messages', () {
    testWidgets('shows saved count in both languages and saves in order without album',
        (tester) async {
      final savedNames = <String>[];
      final service = HukamnamaShareService(
        renderPages: ({required pages, required palette}) async => [
          for (var i = 0; i < pages.length; i++) Uint8List.fromList([i]),
        ],
        saveImageBytes: (bytes, {required name}) async {
          savedNames.add(name);
        },
      );

      late BuildContext capturedContext;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.resolve(const ThemeConfig(themeId: 'green')),
          home: Builder(
            builder: (context) {
              capturedContext = context;
              return const Scaffold(body: SizedBox());
            },
          ),
        ),
      );

      final onePage = [layoutHukamnamaPages(fixtures['short']!).first];
      final twoPages = [
        layoutHukamnamaPages(fixtures['normal']!).first,
        layoutExplanationPages(fixtures['normal']!).first,
      ];

      LocalizationService.debugLanguage = 'en';
      await service.save(
        capturedContext,
        pages: onePage,
        palette: ShareImagePalette.green,
        date: '2026-12-14',
      );
      await tester.pump();
      expect(find.text('Image saved to your phone'), findsOneWidget);
      expect(savedNames, ['hukamnama-2026-12-14-1']);

      savedNames.clear();
      await service.save(
        capturedContext,
        pages: twoPages,
        palette: ShareImagePalette.green,
        date: '2026-12-31',
      );
      await tester.pump();
      expect(find.text('2 images saved to your phone'), findsOneWidget);
      expect(savedNames, ['hukamnama-2026-12-31-1', 'hukamnama-2026-12-31-2']);

      LocalizationService.debugLanguage = 'pa';
      await service.save(
        capturedContext,
        pages: onePage,
        palette: ShareImagePalette.green,
        date: '2026-12-14',
      );
      await tester.pump();
      expect(find.text('ਤਸਵੀਰ ਫ਼ੋਨ ਵਿੱਚ ਸੇਵ ਹੋ ਗਈ'), findsOneWidget);

      await service.save(
        capturedContext,
        pages: twoPages,
        palette: ShareImagePalette.green,
        date: '2026-12-31',
      );
      await tester.pump();
      expect(find.text('2 ਤਸਵੀਰਾਂ ਫ਼ੋਨ ਵਿੱਚ ਸੇਵ ਹੋ ਗਈਆਂ'), findsOneWidget);
    });

    testWidgets('access denied shows permission message and never claims saved',
        (tester) async {
      final service = HukamnamaShareService(
        renderPages: ({required pages, required palette}) async => [
          Uint8List.fromList([1]),
        ],
        saveImageBytes: (bytes, {required name}) async {
          throw GalException(
            type: GalExceptionType.accessDenied,
            platformException: PlatformException(code: 'ACCESS_DENIED'),
            stackTrace: StackTrace.current,
          );
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.resolve(const ThemeConfig(themeId: 'green')),
          home: HukamnamaShareScreen(
            data: fixtures['normal']!,
            onShare: (_, __, ___) async {},
            onSave: (ctx, pages, palette) => service.save(
              ctx,
              pages: pages,
              palette: palette,
              date: '2026-12-31',
            ),
          ),
        ),
      );
      await _waitForLoaded(tester);

      await tester.tap(find.text('Save'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        find.text('Please allow photo access in your phone settings to save images.'),
        findsOneWidget,
      );
      expect(find.textContaining('saved to your phone'), findsNothing);
      expect(
        tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
        isNotNull,
      );
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNotNull,
      );
    });

    testWidgets('mid-save failure and share failure show error and re-enable',
        (tester) async {
      var saveAttempts = 0;
      final service = HukamnamaShareService(
        renderPages: ({required pages, required palette}) async => [
          for (var i = 0; i < pages.length; i++) Uint8List.fromList([i]),
        ],
        shareFiles: (_) async {
          throw StateError('share failed');
        },
        saveImageBytes: (bytes, {required name}) async {
          saveAttempts++;
          if (saveAttempts == 2) throw StateError('disk full');
        },
        getTempDirectory: () async => tempRoot,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.resolve(const ThemeConfig(themeId: 'green')),
          home: HukamnamaShareScreen(
            data: fixtures['normal']!,
            onShare: (ctx, pages, palette) => service.share(
              ctx,
              pages: pages,
              palette: palette,
              date: '2026-12-31',
            ),
            onSave: (ctx, pages, palette) => service.save(
              ctx,
              pages: pages,
              palette: palette,
              date: '2026-12-31',
            ),
          ),
        ),
      );
      await _waitForLoaded(tester);

      await tester.tap(find.text('Save'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(
        find.text('Could not make the image. Please try again.'),
        findsOneWidget,
      );
      expect(find.textContaining('saved to your phone'), findsNothing);
      expect(
        tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
        isNotNull,
      );

      // Remove the save error snack bar immediately before triggering share failure.
      ScaffoldMessenger.of(
        tester.element(find.byType(HukamnamaShareScreen)),
      ).removeCurrentSnackBar();
      await tester.pump();
      expect(
        find.text('Could not make the image. Please try again.'),
        findsNothing,
      );

      await tester.tap(find.text('Share 2 images'));
      await tester.pump();
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
        if (find
            .text('Could not make the image. Please try again.')
            .evaluate()
            .isNotEmpty) {
          break;
        }
      }
      expect(
        find.text('Could not make the image. Please try again.'),
        findsOneWidget,
      );
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNotNull,
      );
    });
  });

  group('HukamnamaScreen integration', () {
    testWidgets('opens preview once on double tap, closes, and resets on reopen',
        (tester) async {
      tester.view.physicalSize = const Size(390, 844) * 2;
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.resolve(const ThemeConfig(themeId: 'green')),
          home: HukamnamaScreen(data: fixtures['normal']!),
        ),
      );
      await tester.pump();

      final shareIcon = find.byIcon(Icons.share_rounded);
      await tester.tap(shareIcon);
      await tester.tap(shareIcon, warnIfMissed: false);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await _waitForLoaded(tester);

      expect(find.byType(HukamnamaShareScreen), findsOneWidget);
      final route = ModalRoute.of(
        tester.element(find.byType(HukamnamaShareScreen)),
      ) as MaterialPageRoute<void>;
      expect(route.fullscreenDialog, isTrue);

      // Change selection and colour.
      await tester.tap(find.text('Explanation'));
      await tester.pump();
      await tester.tap(find.text('Purple'));
      await tester.pump();
      expect(find.text('Share 1 image'), findsOneWidget);

      // Close returns to HukamnamaScreen.
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(find.byType(HukamnamaShareScreen), findsNothing);
      expect(find.byType(HukamnamaScreen), findsOneWidget);

      // Reopen resets selection and colour to app theme.
      await tester.tap(shareIcon);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await _waitForLoaded(tester);

      expect(find.text('Share 2 images'), findsOneWidget);
      final handle = tester.ensureSemantics();
      try {
        expect(
          tester.getSemantics(find.text('Green')),
          matchesSemantics(
            isButton: true,
            isSelected: true,
            hasSelectedState: true,
            hasTapAction: true,
            label: 'Green',
          ),
        );
        expect(
          tester.getSemantics(find.text('Purple')),
          matchesSemantics(
            isButton: true,
            isSelected: false,
            hasSelectedState: true,
            hasTapAction: true,
            label: 'Purple',
          ),
        );
      } finally {
        handle.dispose();
      }
    });
  });
}
