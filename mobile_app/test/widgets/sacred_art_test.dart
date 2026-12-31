import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/font_size_controller.dart';
import 'package:nitnem/controllers/streak_controller.dart';
import 'package:nitnem/core/design_system/models/theme_config.dart';
import 'package:nitnem/core/design_system/theme/app_theme.dart';
import 'package:nitnem/core/design_system/theme/sacred_art.dart';
import 'package:nitnem/core/design_system/widgets/sacred_arches.dart';
import 'package:nitnem/core/design_system/widgets/sacred_home_hero.dart';
import 'package:nitnem/models/content_item.dart';
import 'package:nitnem/models/hukamnama_model.dart';
import 'package:nitnem/screens/hukamnama_screen.dart';
import 'package:nitnem/screens/streak_screen.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

ContentItem _prayer(String id, String en, {String pa = ''}) {
  return ContentItem(
    id: id,
    type: ContentType.prayer,
    titles: LocalizedTitles(en: en, pa: pa.isEmpty ? en : pa, hi: en),
    enabled: true,
    categoryId: 'nitnem',
  );
}

HukamnamaModel _sampleHukamnama() {
  return const HukamnamaModel(
    date: '2026-12-13',
    source: 'Sri Darbar Sahib, Amritsar, Ang 723',
    gurmukhi: 'ਤਿਲੰਗ ਘਰੁ ੨ ਮਹਲਾ ੫ ॥\nਤੁਧੁ ਬਿਨੁ ਦੂਜਾ ਨਾਹੀ ਕੋਇ ॥',
    translationPunjabi: 'ਹੇ ਪ੍ਰਭੂ! ਤੈਥੋਂ ਬਿਨਾਂ ਕੋਈ ਦੂਜਾ ਨਹੀਂ ਹੈ।',
    translationEnglish: 'Without You, there is no other.',
  );
}

/// The Home header at its full height, as [ListingScreen] shows it.
Widget _homeHeader({
  required int totalPrayers,
  required int litCount,
  required ContentItem? nextPrayer,
  required String currentLang,
  required ValueChanged<ContentItem> onPlay,
}) {
  return Builder(
    builder: (context) {
      final media = MediaQuery.of(context);
      final cs = Theme.of(context).colorScheme;
      final delegate = SacredHomeHeaderDelegate.measure(
        art: SacredArt.maybeOf(context)!,
        dayBand: DayBand.morning,
        screenHeight: media.size.height,
        topInset: kToolbarHeight,
        width: media.size.width,
        devicePixelRatio: media.devicePixelRatio,
        textScaler: media.textScaler,
        textDirection: TextDirection.ltr,
        totalPrayers: totalPrayers,
        litCount: litCount,
        nextPrayer: nextPrayer,
        currentLang: currentLang,
        onPlay: onPlay,
        onSurface: cs.onSurface,
        surface: cs.surface,
      );
      return SizedBox(
        height: delegate.maxExtent,
        child: CustomScrollView(
          slivers: [SliverPersistentHeader(pinned: true, delegate: delegate)],
        ),
      );
    },
  );
}

ThemeData _theme(String id) => AppTheme.resolve(ThemeConfig(themeId: id));

double _contrastRatio(Color a, Color b) {
  final l1 = math.max(a.computeLuminance(), b.computeLuminance());
  final l2 = math.min(a.computeLuminance(), b.computeLuminance());
  return (l1 + 0.05) / (l2 + 0.05);
}

Color _sampleLitCenter(SacredArt art, double ny) {
  final d = (ny - 0.85).abs() / 0.95;
  if (d <= 0.4) return Color.lerp(art.litInner, art.litMid, d / 0.4)!;
  return Color.lerp(art.litMid, art.litOuter, ((d - 0.4) / 0.6).clamp(0, 1))!;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    Get.testMode = true;
    Get.reset();
    SharedPreferences.setMockInitialValues({});
    await SharedPrefsService.resetForTest();
    Get.put<FontSizeController>(FontSizeController(), permanent: true);
  });

  tearDown(() {
    Get.reset();
  });

  testWidgets('SacredArt extension resolves for all four themes and fallback',
      (tester) async {
    SacredArt? captured;

    Future<void> pumpWithTheme(String themeId) async {
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(themeId),
          theme: _theme(themeId),
          home: Builder(
            builder: (context) {
              captured = SacredArt.maybeOf(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      await tester.pump();
    }

    await pumpWithTheme('sacred_radiance_light');
    expect(captured, same(SacredArt.light));

    await pumpWithTheme('sacred_radiance_dark');
    expect(captured, same(SacredArt.dark));

    await pumpWithTheme('unknown_id');
    expect(captured, same(SacredArt.dark));

    await pumpWithTheme('green');
    expect(captured, same(SacredArt.green));

    await pumpWithTheme('purple');
    expect(captured, same(SacredArt.purple));
  });

  group('contrast checks for light and dark art', () {
    for (final (label, themeId, art) in [
      ('light', 'sacred_radiance_light', SacredArt.light),
      ('dark', 'sacred_radiance_dark', SacredArt.dark),
    ]) {
      test('$label meets 4.5:1 on room, skies, accents, and glowing arch', () {
        final cs = _theme(themeId).colorScheme;

        for (final band in DayBand.values) {
          final sky = art.pageGradientForBand(band).colors.first;
          expect(
            _contrastRatio(art.heroLabel, sky),
            greaterThanOrEqualTo(4.5),
            reason: '$label heroLabel on $band',
          );
          expect(
            _contrastRatio(cs.onSurface, sky),
            greaterThanOrEqualTo(4.5),
            reason: '$label onSurface on $band',
          );
        }

        for (final room in [art.roomInner, art.roomMid, art.roomOuter]) {
          final composited = Color.alphaBlend(room, art.pageStops[1]);
          expect(
            _contrastRatio(art.highlight, composited),
            greaterThanOrEqualTo(4.5),
            reason: '$label highlight on room',
          );
          expect(
            _contrastRatio(art.prayerText, composited),
            greaterThanOrEqualTo(4.5),
            reason: '$label prayerText on room',
          );
        }

        expect(
          _contrastRatio(art.onAccent, art.accentTop),
          greaterThanOrEqualTo(4.5),
          reason: '$label onAccent on accentTop',
        );
        expect(
          _contrastRatio(art.onAccent, art.accentBottom),
          greaterThanOrEqualTo(4.5),
          reason: '$label onAccent on accentBottom',
        );

        for (final ny in [0.25, 0.35, 0.5, 0.7, 0.85]) {
          expect(
            _contrastRatio(art.onGlow, _sampleLitCenter(art, ny)),
            greaterThanOrEqualTo(4.5),
            reason: '$label onGlow on lit arch at ny=$ny',
          );
        }
      });
    }
  });

  group('dayBandForTime and selectHeroPrayer', () {
    final japji = _prayer('japji-sahib', 'Japji Sahib', pa: 'ਜਪੁਜੀ ਸਾਹਿਬ');
    final jaap = _prayer('jaap-sahib', 'Jaap Sahib', pa: 'ਜਾਪੁ ਸਾਹਿਬ');
    final rehras = _prayer('rehras-sahib', 'Rehras Sahib', pa: 'ਰਹਿਰਾਸ ਸਾਹਿਬ');
    final sohila = _prayer('kirtan-sohila', 'Kirtan Sohila', pa: 'ਕੀਰਤਨ ਸੋਹਿਲਾ');
    final fullList = [japji, jaap, rehras, sohila];

    test('covers every band and boundary edge', () {
      expect(dayBandForTime(DateTime(2026, 12, 13, 2, 59)), DayBand.night);
      expect(dayBandForTime(DateTime(2026, 12, 13, 3, 0)), DayBand.dawn);
      expect(dayBandForTime(DateTime(2026, 12, 13, 6, 59)), DayBand.dawn);
      expect(dayBandForTime(DateTime(2026, 12, 13, 7, 0)), DayBand.morning);
      expect(dayBandForTime(DateTime(2026, 12, 13, 11, 59)), DayBand.morning);
      expect(dayBandForTime(DateTime(2026, 12, 13, 12, 0)), DayBand.afternoon);
      expect(dayBandForTime(DateTime(2026, 12, 13, 15, 59)), DayBand.afternoon);
      expect(dayBandForTime(DateTime(2026, 12, 13, 16, 0)), DayBand.evening);
      expect(dayBandForTime(DateTime(2026, 12, 13, 19, 59)), DayBand.evening);
      expect(dayBandForTime(DateTime(2026, 12, 13, 20, 0)), DayBand.night);
    });

    test('prefers Rehras at evening and Sohila at night', () {
      expect(
        selectHeroPrayer(
          now: DateTime(2026, 12, 13, 16, 0),
          nitnem: fullList,
          allPrayers: fullList,
          completedIds: {},
        ),
        same(rehras),
      );
      expect(
        selectHeroPrayer(
          now: DateTime(2026, 12, 13, 20, 0),
          nitnem: fullList,
          allPrayers: fullList,
          completedIds: {},
        ),
        same(sohila),
      );
      final altRehras = _prayer('evening-bani', 'Rehras Sahib');
      expect(
        selectHeroPrayer(
          now: DateTime(2026, 12, 13, 18, 30),
          nitnem: [japji, altRehras],
          allPrayers: [japji, altRehras],
          completedIds: {},
        ),
        same(altRehras),
      );
    });

    test('falls back to non-evening/night prayer, then any undone, then null', () {
      expect(
        selectHeroPrayer(
          now: DateTime(2026, 12, 13, 8, 0),
          nitnem: [rehras, sohila, jaap],
          allPrayers: [rehras, sohila, jaap],
          completedIds: {},
        ),
        same(jaap),
      );
      expect(
        selectHeroPrayer(
          now: DateTime(2026, 12, 13, 17, 0),
          nitnem: [japji, jaap, rehras, sohila],
          allPrayers: [japji, jaap, rehras, sohila],
          completedIds: {'rehras-sahib'},
        ),
        same(japji),
      );
      expect(
        selectHeroPrayer(
          now: DateTime(2026, 12, 13, 17, 0),
          nitnem: [japji, jaap],
          allPrayers: [japji, jaap],
          completedIds: {},
        ),
        same(japji),
      );
      expect(
        selectHeroPrayer(
          now: DateTime(2026, 12, 13, 22, 0),
          nitnem: [japji, jaap],
          allPrayers: [japji, jaap],
          completedIds: {'japji-sahib'},
        ),
        same(jaap),
      );
      expect(
        selectHeroPrayer(
          now: DateTime(2026, 12, 13, 9, 0),
          nitnem: [rehras, sohila],
          allPrayers: [rehras, sohila],
          completedIds: {},
        ),
        same(rehras),
      );
      for (final (hour, expected) in [(9, null), (17, rehras)]) {
        expect(
          selectHeroPrayer(
            now: DateTime(2026, 12, 13, hour),
            nitnem: [japji, jaap],
            allPrayers: [japji, jaap, rehras, _prayer('sukhmani', 'Sukhmani')],
            completedIds: {'japji-sahib', 'jaap-sahib'},
          ),
          same(expected),
        );
      }
      expect(
        selectHeroPrayer(
          now: DateTime(2026, 12, 13, 17, 0),
          nitnem: fullList,
          allPrayers: fullList,
          completedIds: fullList.map((p) => p.id).toSet(),
        ),
        isNull,
      );
    });
  });

  testWidgets('Journey and Hukamnama show sacred arches in all four themes',
      (tester) async {
    final now = DateTime(2026, 12, 13, 10, 0);
    final streakCtrl = Get.put(
      StreakController(prefs: SharedPrefsService.instance, nowProvider: () => now),
      permanent: true,
    );
    await streakCtrl.recordPrayerCompletion('japji-sahib');
    final data = _sampleHukamnama();

    for (final themeId in [
      'sacred_radiance_light',
      'sacred_radiance_dark',
      'green',
      'purple',
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey('journey-$themeId'),
          theme: _theme(themeId),
          home: const StreakScreen(),
        ),
      );
      await tester.pump();
      expect(find.byType(StreakArches), findsOneWidget, reason: themeId);

      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey('hukamnama-$themeId'),
          theme: _theme(themeId),
          home: HukamnamaScreen(data: data),
        ),
      );
      await tester.pump();
      expect(find.byType(ArchFrieze), findsOneWidget, reason: themeId);

      final sourceText = find.text(data.source);
      final headerContainer = tester.widget<Container>(
        find.ancestor(of: sourceText, matching: find.byType(Container)).first,
      );
      expect(headerContainer.constraints?.minWidth, double.infinity);
    }
  });

  testWidgets(
      'Collapsing header works at t=0, 0.5, 1 across sizes, scales, and long names',
      (tester) async {
    final longPrayer = _prayer(
      'long-bani',
      'Tav Prasad Savaiye Very Long Sacred Prayer Title',
      pa: 'ਤ੍ਵ ਪ੍ਰਸਾਦਿ ਸਵੱਯੇ ਬਹੁਤ ਲੰਮਾ ਪਾਵਨ ਬਾਣੀ ਨਾਮ',
    );
    final sizes = [
      const Size(320, 568),
      const Size(390, 844),
      const Size(820, 1180),
    ];

    for (final size in sizes) {
      await tester.binding.setSurfaceSize(size);
      for (final textScale in [1.0, 1.5]) {
        var playTaps = 0;
        final scrollController = ScrollController();
        addTearDown(scrollController.dispose);

        await tester.pumpWidget(
          MaterialApp(
            key: ValueKey('collapse-${size.width}-$textScale'),
            theme: _theme('sacred_radiance_light'),
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                devicePixelRatio: 3.0,
                textScaler: TextScaler.linear(textScale),
              ),
              child: Scaffold(
                body: CustomScrollView(
                  controller: scrollController,
                  slivers: [
                    SliverLayoutBuilder(
                      builder: (context, constraints) {
                        final cs = Theme.of(context).colorScheme;
                        final media = MediaQuery.of(context);
                        return SliverPersistentHeader(
                          pinned: true,
                          delegate: SacredHomeHeaderDelegate.measure(
                            art: SacredArt.light,
                            dayBand: DayBand.morning,
                            screenHeight: media.size.height,
                            topInset: kToolbarHeight,
                            width: constraints.crossAxisExtent,
                            devicePixelRatio: media.devicePixelRatio,
                            textScaler: media.textScaler,
                            textDirection: TextDirection.ltr,
                            totalPrayers: 7,
                            litCount: 3,
                            nextPrayer: longPrayer,
                            currentLang: 'pa',
                            onPlay: (_) => playTaps++,
                            onSurface: cs.onSurface,
                            surface: cs.surface,
                          ),
                        );
                      },
                    ),
                    SliverList.builder(
                      itemCount: 30,
                      itemBuilder: (_, i) => ListTile(title: Text('Row $i')),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull,
            reason: 't=0 size=$size scale=$textScale');

        final headerFinder = find.byType(SliverPersistentHeader);
        final playFinder = find.byIcon(Icons.play_arrow_rounded);
        expect(playFinder, findsOneWidget);

        // Compute scroll range from the delegate.
        final headerWidget = tester.widget<SliverPersistentHeader>(headerFinder);
        final range =
            headerWidget.delegate.maxExtent - headerWidget.delegate.minExtent;

        // Scroll to t = 0.5
        scrollController.jumpTo(range * 0.5);
        await tester.pump();
        expect(tester.takeException(), isNull,
            reason: 't=0.5 size=$size scale=$textScale');
        expect(playFinder, findsOneWidget);

        // Scroll to t = 1.0 (collapsed) and verify header stays pinned and play works
        scrollController.jumpTo(range + 120);
        await tester.pump();
        expect(tester.takeException(), isNull,
            reason: 't=1 size=$size scale=$textScale');
        expect(playFinder, findsOneWidget);
        expect(tester.getTopLeft(playFinder).dy, greaterThanOrEqualTo(0));

        // Closed, the header ends on the arcade's gold trim: no cut arches.
        final arcade = tester.getRect(find.byType(ArcadeScene));
        final headerTop = tester.getTopLeft(find.byType(CustomScrollView)).dy;
        expect(
          arcade.top + ArcadeScene.trimBottom(arcade.height),
          closeTo(headerTop + headerWidget.delegate.minExtent + 0.5, 0.01),
          reason: 'closed edge size=$size scale=$textScale',
        );
        // The crenels stay clear of the title row's play button.
        expect(
          arcade.top + ArcadeScene.crenelTop(arcade.height),
          greaterThanOrEqualTo(tester.getBottomLeft(playFinder).dy),
        );
        await tester.tap(playFinder);
        expect(playTaps, 1);

        // List content remains visible below the pinned header.
        expect(find.byType(ListTile), findsWidgets);
      }
    }

    await tester.binding.setSurfaceSize(null);
  });

  test('header extents snap to whole device pixels and sheet overlaps seam', () {
    final prayer = _prayer('japji', 'Japji Sahib', pa: 'ਜਪੁਜੀ ਸਾਹਿਬ');

    for (final dpr in [2.625, 3.0]) {
      final delegate = SacredHomeHeaderDelegate.measure(
        art: SacredArt.dark,
        dayBand: DayBand.evening,
        screenHeight: 844,
        topInset: 96,
        width: 390,
        devicePixelRatio: dpr,
        textScaler: const TextScaler.linear(1.15),
        textDirection: TextDirection.ltr,
        totalPrayers: 5,
        litCount: 2,
        nextPrayer: prayer,
        currentLang: 'pa',
        onPlay: (_) {},
        onSurface: _theme('sacred_radiance_dark').colorScheme.onSurface,
        surface: _theme('sacred_radiance_dark').colorScheme.surface,
      );

      expect(
        (delegate.maxExtent * dpr - (delegate.maxExtent * dpr).round()).abs(),
        lessThan(1e-9),
        reason: 'maxExtent whole device pixels at dpr=$dpr',
      );
      expect(
        (delegate.minExtent * dpr - (delegate.minExtent * dpr).round()).abs(),
        lessThan(1e-9),
        reason: 'minExtent whole device pixels at dpr=$dpr',
      );
      expect(delegate.minExtent, greaterThanOrEqualTo(58));
      expect(delegate.minExtent, lessThanOrEqualTo(66));
    }
  });

  testWidgets('pinned header bottom sheet cap overlaps the list surface top',
      (tester) async {
    final prayer = _prayer('japji', 'Japji Sahib', pa: 'ਜਪੁਜੀ ਸਾਹਿਬ');
    final cs = _theme('green').colorScheme;

    await tester.pumpWidget(
      MaterialApp(
        theme: _theme('green'),
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              SliverLayoutBuilder(
                builder: (context, constraints) => SliverPersistentHeader(
                  pinned: true,
                  delegate: SacredHomeHeaderDelegate.measure(
                    art: SacredArt.green,
                    dayBand: DayBand.night,
                    screenHeight: 844,
                    topInset: 96,
                    width: constraints.crossAxisExtent,
                    devicePixelRatio: 2.625,
                    textScaler: TextScaler.noScaling,
                    textDirection: TextDirection.ltr,
                    totalPrayers: 5,
                    litCount: 2,
                    nextPrayer: prayer,
                    currentLang: 'pa',
                    onPlay: (_) {},
                    onSurface: cs.onSurface,
                    surface: cs.surface,
                  ),
                ),
              ),
              DecoratedSliver(
                decoration: BoxDecoration(color: cs.surface),
                sliver: const SliverToBoxAdapter(
                  child: SizedBox(key: ValueKey('list_top'), height: 400),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();

    final listTop = tester.getTopLeft(find.byKey(const ValueKey('list_top'))).dy;
    final capBox = tester
        .widgetList<DecoratedBox>(find.byType(DecoratedBox))
        .firstWhere((box) {
      final dec = box.decoration;
      return dec is BoxDecoration && dec.borderRadius != null;
    });
    final capBottom = tester.getBottomLeft(find.byWidget(capBox)).dy;
    expect(capBottom, greaterThanOrEqualTo(listTop + 1.0));
  });

  testWidgets('Painters and hero handle 320x568, 390x844, 820x1180 at 1.5x text scale',
      (tester) async {
    final now = DateTime(2026, 12, 13, 18, 0);
    final streakCtrl = Get.put(
      StreakController(prefs: SharedPrefsService.instance, nowProvider: () => now),
      permanent: true,
    );
    await streakCtrl.recordPrayerCompletion('japji-sahib');
    Get.find<FontSizeController>().setFontSizeStep(2);

    final sizes = [
      const Size(320, 568),
      const Size(390, 844),
      const Size(820, 1180),
    ];

    for (final size in sizes) {
      await tester.binding.setSurfaceSize(size);

      for (final total in [1, 7, 12]) {
        final prayers = List.generate(
          total,
          (i) => _prayer('bani-$i', 'Bani $i', pa: 'ਬਾਣੀ $i'),
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: _theme('green'),
            home: MediaQuery(
              data: MediaQueryData(
                size: size,
                textScaler: const TextScaler.linear(1.5),
              ),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: Column(
                    children: [
                      _homeHeader(
                        totalPrayers: total,
                        litCount: total > 1 ? total ~/ 2 : 0,
                        nextPrayer: prayers.first,
                        currentLang: 'en',
                        onPlay: (_) {},
                      ),
                      const SizedBox(height: 160, child: PrayerArch()),
                      const ArchFrieze(),
                      const StreakArches(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text('12'),
                            Text('Days Streak'),
                            Text('Completed today'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull, reason: 'size=$size total=$total');
      }

      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey('journey-size-${size.width}'),
          theme: _theme('purple'),
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: const TextScaler.linear(1.5),
            ),
            child: const StreakScreen(),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'Journey size=$size');

      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey('hukamnama-size-${size.width}'),
          theme: _theme('purple'),
          home: MediaQuery(
            data: MediaQueryData(
              size: size,
              textScaler: const TextScaler.linear(1.5),
            ),
            child: HukamnamaScreen(data: _sampleHukamnama()),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull, reason: 'Hukamnama size=$size');
    }

    await tester.binding.setSurfaceSize(null);
  });

  testWidgets('Home header shows semantics for 1, 7, 12 prayers and hides play when all done',
      (tester) async {
    for (final (total, lit) in [(1, 0), (7, 3), (12, 6)]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: _theme('green'),
          home: Scaffold(
            body: _homeHeader(
              totalPrayers: total,
              litCount: lit,
              nextPrayer: _prayer('japji', 'Japji Sahib'),
              currentLang: 'en',
              onPlay: (_) {},
            ),
          ),
        ),
      );
      await tester.pump();
      expect(
        find.bySemanticsLabel('$lit of $total banis done today'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    }

    await tester.pumpWidget(
      MaterialApp(
        theme: _theme('purple'),
        home: Scaffold(
          body: _homeHeader(
            totalPrayers: 5,
            litCount: 5,
            nextPrayer: null,
            currentLang: 'en',
            onPlay: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text("Today's nitnem is complete"), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
    expect(find.bySemanticsLabel('5 of 5 banis done today'), findsOneWidget);
  });

  test('prayer lines are hidden until they clear the arch crown', () {
    for (final size in const [Size(320, 380), Size(411, 640), Size(820, 900)]) {
      final audio = PrayerArch.textFade(size, fadeBottom: true);
      final stops = audio.stops!;
      for (var i = 1; i < stops.length; i++) {
        expect(stops[i], greaterThanOrEqualTo(stops[i - 1]), reason: '$size');
      }
      expect(audio.colors[1], Colors.transparent);
      expect(stops[2], lessThan(0.38));
      expect(audio.colors.last, Colors.transparent);
      expect(
        PrayerArch.textFade(size, fadeBottom: false).colors.last,
        Colors.white,
      );
    }
  });
}
