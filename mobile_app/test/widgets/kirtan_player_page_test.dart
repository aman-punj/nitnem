import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:just_audio/just_audio.dart';
import 'package:nitnem/bindings/di.dart';
import 'package:nitnem/controllers/font_size_controller.dart';
import 'package:nitnem/controllers/home_controller.dart';
import 'package:nitnem/controllers/kirtan_queue_controller.dart';
import 'package:nitnem/controllers/language_controller.dart';
import 'package:nitnem/controllers/mini_player_controller.dart';
import 'package:nitnem/core/design_system/models/theme_config.dart';
import 'package:nitnem/core/design_system/theme/app_theme.dart';
import 'package:nitnem/core/design_system/widgets/expandable_player_overlay.dart';
import 'package:nitnem/models/content_item.dart';
import 'package:nitnem/screens/stream_player_page.dart';
import 'package:nitnem/services/audio_playback_service.dart';
import 'package:nitnem/services/localization_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../controllers/kirtan_queue_test.dart' show FakePlaylistAudioPlayer;

ContentItem _item(String id,
        {ContentType type = ContentType.shabad,
        String? title,
        String artist = 'Bhai Harjinder Singh Ji'}) =>
    ContentItem(
      id: id,
      type: type,
      titles: LocalizedTitles(
        en: title ?? 'Title $id',
        pa: 'ਸਿਰਲੇਖ $id',
        hi: '',
      ),
      enabled: true,
      audioUrl: 'https://example.com/$id.mp3',
      artist: artist,
      categoryId: 'shabads',
      displayOrder: 1,
    );

/// Google Fonts asks the network for faces the tests do not need. A request
/// that never answers keeps that from failing a test that waits on real time.
class _SilentHttp extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _SilentClient();
}

class _SilentClient extends Fake implements HttpClient {
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) =>
      Completer<HttpClientRequest>().future;

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = _SilentHttp();

  late FakePlaylistAudioPlayer player;
  late AudioPlaybackService service;
  late MiniPlayerController mini;
  late KirtanQueueController queue;

  /// Set to hold the page's load where it looks up its artwork.
  Completer<void>? artworkGate;

  Future<void> setUpApp(String lang) async {
    Get.testMode = true;
    Get.reset();
    SharedPreferences.setMockInitialValues({'language': lang});
    await SharedPrefsService.resetForTest();
    LocalizationService.debugLanguage = lang;
    DependencyInjection.markAudioBackgroundReady();
    artworkGate = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async {
        await artworkGate?.future;
        throw PlatformException(code: 'none');
      },
    );
    player = FakePlaylistAudioPlayer();
    Get.put<AudioPlayer>(player, permanent: true);
    Get.put(FontSizeController(), permanent: true);
    Get.put(LanguageController(), permanent: true);
    service = Get.put(AudioPlaybackService(), permanent: true);
    mini = Get.put(MiniPlayerController(), permanent: true);
    queue = Get.put(KirtanQueueController(random: Random(1)), permanent: true);
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> open(
    WidgetTester tester,
    ContentItem item, {
    List<ContentItem>? items,
    double scale = 1.0,
  }) async {
    if (items != null) queue.prepareQueue(items, currentItem: item);
    final args = HomeController.buildOnlineAudioNavArgs(
        item: item, lang: LocalizationService.languageCode);
    mini.setCurrentPrayer(title: args.title, hasAudio: true, navArgs: args);
    mini.expand();
    await tester.pumpWidget(
      GetMaterialApp(
        theme: AppTheme.resolve(
          const ThemeConfig(themeId: 'sacred_radiance_light', amoled: false),
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const ExpandablePlayerOverlay(child: SizedBox.expand()),
      ),
    );
    await settle(tester);
  }

  /// Ends every timer and stream before the test's own checks for them.
  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
    Get.reset();
    await tester.runAsync(player.closeStreams);
  }

  /// The page's own button, not the mini player's.
  Finder playButton(IconData icon) => find.byWidgetPredicate(
      (w) => w is Icon && w.icon == icon && w.size == 34);

  State pageState(WidgetTester tester) =>
      tester.state(find.byType(StreamPlayerPage));

  testWidgets('quick taps move one each, also across a track change',
      (tester) async {
    await tester.runAsync(() => setUpApp('en'));
    final items = [for (var i = 0; i < 9; i++) _item('s$i')];
    await open(tester, items.first, items: items);
    expect(service.currentContentKey, 's0');
    final page = pageState(tester);
    // The player reports a new item after the next tap has already begun.
    player.indexLag = const Duration(milliseconds: 100);

    Future<void> fourTaps(IconData icon) async {
      var gesture =
          await tester.startGesture(tester.getCenter(find.byIcon(icon)));
      await gesture.up();
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        gesture =
            await tester.startGesture(tester.getCenter(find.byIcon(icon)));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump();
        await gesture.up();
      }
      await settle(tester);
    }

    await fourTaps(Icons.skip_next_rounded);
    expect(service.currentContentKey, 's4');
    await fourTaps(Icons.skip_previous_rounded);
    expect(service.currentContentKey, 's0');
    expect(pageState(tester), same(page));
    expect(player.setAudioSourcesCalls, 1);
    await close(tester);
  });

  testWidgets('live kirtan and a prayer get a page of their own',
      (tester) async {
    await tester.runAsync(() => setUpApp('en'));
    final items = [_item('a'), _item('b')];
    await open(tester, items.first, items: items);
    final first = pageState(tester);
    await open(tester, items.last, items: items);
    expect(pageState(tester), same(first));

    await open(tester, _item('live', type: ContentType.youtube_live));
    final live = pageState(tester);
    expect(live, isNot(same(first)));
    await open(tester, _item('p', type: ContentType.prayer));
    expect(pageState(tester), isNot(same(live)));
    await close(tester);
  });

  testWidgets('a track change during a pending load loads only the newest, once',
      (tester) async {
    await tester.runAsync(() => setUpApp('en'));
    artworkGate = Completer<void>();
    final items = [_item('a'), _item('b'), _item('c')];
    await open(tester, items[0], items: items);
    await open(tester, items[1], items: items);
    await open(tester, items[2], items: items);
    expect(player.setAudioSourcesCalls, 0);
    await tester.runAsync(() async => artworkGate!.complete());
    await settle(tester);
    expect(player.setAudioSourcesCalls, 1);
    expect(service.currentContentKey, 'c');
    await close(tester);
  });

  testWidgets('a slider drag does not seek the next track', (tester) async {
    await tester.runAsync(() => setUpApp('en'));
    final items = [_item('a'), _item('b')];
    await open(tester, items.first, items: items);
    final gesture =
        await tester.startGesture(tester.getCenter(find.byType(Slider)));
    await gesture.moveBy(const Offset(30, 0));
    await tester.pump();
    player.simulateTrackEnded();
    await settle(tester);
    final seeks = player.seekPositions.length;
    await gesture.moveBy(const Offset(30, 0));
    await gesture.up();
    await settle(tester);
    expect(service.currentContentKey, 'b');
    expect(player.seekPositions.length, seeks);
    await close(tester);
  });

  testWidgets('Play after Stop in the notification keeps the place',
      (tester) async {
    await tester.runAsync(() => setUpApp('en'));
    final items = [_item('a'), _item('b')];
    await open(tester, items.first, items: items);
    player.emitPosition(const Duration(seconds: 36));
    await settle(tester);
    await tester.runAsync(player.simulateNotificationStop);
    await settle(tester);
    expect(find.text('00:36'), findsOneWidget);
    await tester.tap(playButton(Icons.play_arrow_rounded));
    await settle(tester);
    expect(player.playing, isTrue);
    expect(service.currentPosition.value, const Duration(seconds: 36));
    await close(tester);
  });

  // Normal text and no error. A long title, so the artwork has to give way.
  for (final lang in ['en', 'pa']) {
    for (final size in const [
      Size(360, 640),
      Size(360, 720),
      Size(375, 667),
      Size(411, 890),
    ]) {
      testWidgets(
          'title shows without scrolling: $lang ${size.width.toInt()}x'
          '${size.height.toInt()}', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.view.padding = const FakeViewPadding(top: 24, bottom: 34);
        addTearDown(tester.view.reset);
        await tester.runAsync(() => setUpApp(lang));
        // The test font is about twice as wide as the real one.
        final item = _item('a', title: 'So Satgur Pyara');
        await open(tester, item, items: [item, _item('b')]);
        expect(tester.takeException(), isNull);

        final view = tester.getRect(find.byType(SingleChildScrollView).first);
        for (final text in [item.titles.getForLanguage(lang), item.artist!]) {
          expect(find.text(text).hitTestable(), findsOneWidget);
          final rect = tester.getRect(find.text(text));
          expect(rect.top, greaterThanOrEqualTo(view.top - 0.5));
          expect(rect.bottom, lessThanOrEqualTo(view.bottom + 0.5));
        }
        // Large phones keep the artwork at its usual size.
        if (size.height > 800) {
          final art = find.byWidgetPredicate((w) =>
              w is Container && w.constraints?.maxWidth == 188);
          expect(tester.getRect(art).height, 188);
        }
        await close(tester);
      });
    }
  }

  for (final lang in ['en', 'pa']) {
    for (final size in const [Size(320, 568), Size(360, 640), Size(411, 890)]) {
      for (final scale in [1.0, 1.3, 2.0]) {
        testWidgets(
            'error box covers nothing: $lang ${size.width.toInt()}x'
            '${size.height.toInt()} at $scale', (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          tester.view.padding = const FakeViewPadding(top: 24);
          addTearDown(tester.view.reset);
          await tester.runAsync(() => setUpApp(lang));
          // The test font is about twice as wide as the real one, so this
          // wraps like a long shabad title.
          final item = _item('a', title: 'So Satgur Pyara', artist: 'SGPC');
          await open(tester, item, items: [item, _item('b')], scale: scale);
          service.errorTextKey.value = 'offline.turn_on_internet';
          await settle(tester);
          expect(tester.takeException(), isNull);

          Rect rect(Finder f) => tester.getRect(f);
          final play = playButton(Icons.play_arrow_rounded).evaluate().isEmpty
              ? playButton(Icons.pause_rounded)
              : playButton(Icons.play_arrow_rounded);
          // Play is fully on screen without scrolling.
          expect(rect(play).bottom, lessThanOrEqualTo(size.height));
          expect(play.hitTestable(), findsOneWidget);

          final title = find.text(item.titles.getForLanguage(lang));
          final error = find.text(tr('offline.turn_on_internet'));
          final artist = find.text(item.artist!);
          expect(rect(error).top, greaterThanOrEqualTo(rect(artist).bottom));
          expect(rect(artist).top, greaterThanOrEqualTo(rect(title).bottom));
          if (scale == 1.0) {
            // Title and artist show whole.
            expect(rect(title).top, greaterThanOrEqualTo(24 + kToolbarHeight));
            expect(artist.hitTestable(), findsOneWidget);
          }
          // Title and artist scroll into view; they are never stuck cut off.
          final view = find.byType(SingleChildScrollView).first;
          for (final target in [title, artist]) {
            await tester.ensureVisible(target);
            await tester.pump();
            expect(rect(target).top,
                greaterThanOrEqualTo(rect(view).top - 0.5));
            expect(rect(target).top, lessThan(rect(view).bottom));
          }
          // Retry needs no scrolling; Speed may.
          final retry = find.text(tr('stream.retry'));
          expect(retry.hitTestable(), findsOneWidget);
          expect(rect(retry).top,
              greaterThanOrEqualTo(rect(view).bottom - 0.5));
          final speed = find.text('1.0x');
          await tester.ensureVisible(speed);
          await tester.pump();
          expect(speed.hitTestable(), findsOneWidget);
          await close(tester);
        });
      }
    }
  }
}
