import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:just_audio/just_audio.dart';
import 'package:nitnem/controllers/font_size_controller.dart';
import 'package:nitnem/controllers/mini_player_controller.dart';
import 'package:nitnem/controllers/prayer_controller.dart';
import 'package:nitnem/controllers/settings_controller.dart';
import 'package:nitnem/core/design_system/models/theme_config.dart';
import 'package:nitnem/core/design_system/theme/app_theme.dart';
import 'package:nitnem/models/local_sync_metadata.dart';
import 'package:nitnem/services/audio_playback_service.dart';
import 'package:nitnem/services/cache_service.dart';
import 'package:nitnem/services/local_content_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:nitnem/services/transcript_sync_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAudioPlayer extends Fake implements AudioPlayer {
  int stops = 0;
  @override
  bool get playing => false;
  @override
  ProcessingState get processingState => ProcessingState.idle;
  @override
  Stream<bool> get playingStream => const Stream.empty();
  @override
  Stream<Duration> get positionStream => const Stream.empty();
  @override
  Stream<Duration?> get durationStream => const Stream.empty();
  @override
  Stream<ProcessingState> get processingStateStream => const Stream.empty();
  @override
  Stream<double> get speedStream => const Stream.empty();
  @override
  Stream<int?> get currentIndexStream => const Stream.empty();
  @override
  Stream<PlayerException> get errorStream => const Stream.empty();
  @override
  int? get currentIndex => null;
  @override
  Future<void> stop() async => stops++;
}

class _FakeCacheService extends CacheService {
  bool fail = false;
  @override
  Future<String> getStorageUsage() async => '0.0 MB';
  @override
  Future<void> clearPrayerPlaybackCache() async {
    if (fail) throw Exception('nope');
    prayerCacheGeneration++;
  }
}

void main() {
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');

  test('deletes audio but keeps text, streak and settings',
      () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final docs = Directory.systemTemp.createTempSync('nitnem_cache_test');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(pathProvider, (_) async => docs.path);
    addTearDown(() {
      messenger.setMockMethodCallHandler(pathProvider, null);
      docs.deleteSync(recursive: true);
    });
    for (final track in ['old', 'latest']) {
      File('${docs.path}/prayers/japji/$track/audio.mp3')
        ..createSync(recursive: true)
        ..writeAsStringSync('audio');
    }
    final text = File('${docs.path}/prayers/japji/latest/transcript_pa.json')
      ..writeAsStringSync('[]');
    SharedPreferences.setMockInitialValues({
      'nitnem_streak_data': '{"currentStreak":7}',
      'keep_awake': false,
      'content_catalog': '[]',
      'sync_metadata_japji': jsonEncode(LocalSyncMetadata(
        contentId: 'japji',
        activeTrackId: 'latest',
        audioVersion: 3,
        audioLocalPath: '${docs.path}/prayers/japji/latest/audio.mp3',
        transcriptVersions: const {'pa': 2},
        transcriptLocalPaths: {'pa': text.path},
      ).toMap()),
      'sync_metadata_audio_only': '{"content_id":"audio_only"}',
    });
    await SharedPrefsService.resetForTest();

    await CacheService().clearPrayerPlaybackCache();

    final files = Directory('${docs.path}/prayers')
        .listSync(recursive: true)
        .whereType<File>();
    expect(files.map((f) => f.path), [text.path]);
    expect(await CacheService().getStorageUsage(), '0.0 MB');
    final synced = LocalContentService(SharedPrefsService.instance)
        .getSyncMetadata('japji')!;
    expect(synced.transcriptPathFor('pa'), text.path);
    expect(synced.audioLocalPath, isNull);
    // Out of date, so the next sync downloads both again.
    expect(synced.audioVersion, 0);
    expect(synced.transcriptVersions, isEmpty);
    expect(SharedPrefsService.instance.getKeys(), {
      'nitnem_streak_data',
      'keep_awake',
      'content_catalog',
      'sync_metadata_japji',
    });
    expect(SharedPrefsService.instance.getString('nitnem_streak_data'),
        '{"currentStreak":7}');
  });

  group('from settings', () {
    late _FakeAudioPlayer player;
    late _FakeCacheService cache;

    Future<void> start(WidgetTester tester, {bool online = false}) async {
      SharedPreferences.setMockInitialValues({});
      await SharedPrefsService.resetForTest();
      addTearDown(() async {
        await Get.delete<MiniPlayerController>(force: true);
        await Get.delete<SettingsController>(force: true);
        Get.reset();
      });
      cache = _FakeCacheService();
      player = _FakeAudioPlayer();
      Get.put(FontSizeController());
      Get.put<CacheService>(cache);
      Get.put<AudioPlayer>(player);
      Get.put(AudioPlaybackService());
      Get.put(SettingsController());
      Get.put(MiniPlayerController()).setCurrentPrayer(
        title: 'Japji Sahib',
        hasAudio: true,
        navArgs: PrayerNavArgs(
          title: 'Japji Sahib',
          audioPath: 'a.mp3',
          transcriptPath: 'a.json',
          isOnlineAudio: online,
        ),
      );
      await tester.pumpWidget(GetMaterialApp(
        theme: AppTheme.resolve(
          const ThemeConfig(themeId: 'sacred_radiance_light', amoled: false),
        ),
        home: const Scaffold(),
      ));
    }

    Future<void> clear(WidgetTester tester) async {
      await Get.find<SettingsController>().clearPrayerCache();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
    }

    testWidgets('closes the prayer and shows the app-themed message',
        (tester) async {
      await start(tester);
      await clear(tester);
      expect(Get.find<MiniPlayerController>().navArgs, isNull);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text('Audio cleared. Prayer text and your streak are safe.'),
          findsOneWidget);
      expect(Get.isSnackbarOpen, isFalse);
    });

    testWidgets('leaves an online stream playing', (tester) async {
      await start(tester, online: true);
      await clear(tester);
      expect(Get.find<MiniPlayerController>().navArgs, isNotNull);
      expect(player.stops, 0);
    });

    testWidgets('shows a themed error and can be retried', (tester) async {
      await start(tester);
      cache.fail = true;
      await clear(tester);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.textContaining('Could not clear'), findsOneWidget);
      expect(Get.find<SettingsController>().isClearingCache.value, isFalse);
    });

    testWidgets('a reopened prayer reads its new transcript', (tester) async {
      await start(tester);
      final dir = Directory.systemTemp.createTempSync('nitnem_transcript');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/t.json');
      void write(String text) =>
          file.writeAsStringSync('[{"id":1,"start":0,"end":1,"pa":"$text"}]');
      final prayer = Get.put(PrayerController(
        transcriptSyncEngine: const TranscriptSyncEngine(),
        audioReady: Future.value(),
      ));
      Future<void> load() => tester.runAsync(() => prayer.loadContent(
            audioPath: '',
            transcriptPath: file.path,
            audioIsLocalFile: false,
            transcriptIsLocalFile: true,
            currentLang: 'pa',
          ));

      write('old');
      await load();
      write('new');
      await load();
      expect(prayer.segments.single.pa, 'old');

      await clear(tester);
      await load();
      expect(prayer.segments.single.pa, 'new');
      await Get.delete<PrayerController>(force: true);
    });
  });
}
