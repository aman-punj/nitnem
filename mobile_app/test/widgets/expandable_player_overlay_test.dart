import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:just_audio/just_audio.dart';
import 'package:nitnem/controllers/font_size_controller.dart';
import 'package:nitnem/controllers/mini_player_controller.dart';
import 'package:nitnem/controllers/prayer_controller.dart';
import 'package:nitnem/core/design_system/models/theme_config.dart';
import 'package:nitnem/core/design_system/theme/app_theme.dart';
import 'package:nitnem/core/design_system/widgets/expandable_player_overlay.dart';
import 'package:nitnem/core/design_system/widgets/mini_player_bar.dart';
import 'package:nitnem/core/design_system/widgets/sacred_mode_toggle.dart';
import 'package:nitnem/screens/prayer_page.dart';
import 'package:nitnem/models/content_item.dart';
import 'package:nitnem/services/audio_playback_service.dart';
import 'package:nitnem/services/local_content_service.dart';
import 'package:nitnem/services/prayer_asset_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:nitnem/services/transcript_sync_engine.dart';
import 'package:nitnem/services/transcript_sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAudioPlayer extends Fake implements AudioPlayer {
  final _positionController = StreamController<Duration>.broadcast();
  final _durationController = StreamController<Duration?>.broadcast();
  final _playingController = StreamController<bool>.broadcast();
  final _speedController = StreamController<double>.broadcast();
  final _processingStateController = StreamController<ProcessingState>.broadcast();

  bool _playing = false;
  ProcessingState _processingState = ProcessingState.ready;
  Duration? _duration = const Duration(minutes: 5);

  @override
  Stream<Duration> get positionStream => _positionController.stream;

  @override
  Stream<Duration?> get durationStream => _durationController.stream;

  @override
  Stream<bool> get playingStream => _playingController.stream;

  @override
  Stream<double> get speedStream => _speedController.stream;

  @override
  Stream<ProcessingState> get processingStateStream => _processingStateController.stream;

  @override
  Stream<int?> get currentIndexStream => const Stream.empty();

  @override
  Stream<PlayerException> get errorStream => const Stream.empty();

  @override
  int? get currentIndex => null;

  @override
  bool get playing => _playing;

  @override
  ProcessingState get processingState => _processingState;

  @override
  Duration? get duration => _duration;

  void emitPosition(Duration pos) => _positionController.add(pos);

  @override
  Future<Duration?> setAudioSource(
    AudioSource source, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
  }) async {
    _processingState = ProcessingState.ready;
    _duration = const Duration(minutes: 5);
    _durationController.add(_duration);
    return _duration;
  }

  @override
  Future<void> play() async {
    _playing = true;
    _playingController.add(true);
  }

  @override
  Future<void> pause() async {
    _playing = false;
    _playingController.add(false);
  }

  @override
  Future<void> stop() async {
    _playing = false;
    _processingState = ProcessingState.idle;
    _playingController.add(false);
  }

  @override
  Future<void> seek(Duration? position, {int? index}) async {
    _positionController.add(position ?? Duration.zero);
  }

  Future<void> closeStreams() async {
    await _positionController.close();
    await _durationController.close();
    await _playingController.close();
    await _speedController.close();
    await _processingStateController.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeAudioPlayer fakePlayer;
  late MiniPlayerController miniCtrl;
  late Directory tempDir;

  setUp(() async {
    Get.testMode = true;
    Get.reset();
    SharedPreferences.setMockInitialValues({});
    await SharedPrefsService.init();

    tempDir = Directory.systemTemp.createTempSync('nitnem_overlay_test_');
    fakePlayer = _FakeAudioPlayer();
    Get.put<FontSizeController>(FontSizeController(), permanent: true);
    Get.put<AudioPlayer>(fakePlayer, permanent: true);
    Get.put<AudioPlaybackService>(AudioPlaybackService(), permanent: true);
    miniCtrl = Get.put<MiniPlayerController>(
      MiniPlayerController(),
      permanent: true,
    );

    final localContent = LocalContentService(SharedPrefsService.instance);
    Get.put<LocalContentService>(localContent, permanent: true);
    Get.put<TranscriptSyncService>(
      TranscriptSyncService(localContent, PrayerAssetService()),
      permanent: true,
    );
  });

  tearDown(() async {
    Get.reset();
    await fakePlayer.closeStreams();
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  testWidgets('MiniPlayerBar has Material ancestor, no yellow underline, and morphs to full screen on tap', (tester) async {
    final audioFile = File('${tempDir.path}/a.mp3')..writeAsBytesSync([1, 2, 3]);
    final transFile = File('${tempDir.path}/a.json')
      ..writeAsStringSync('[{"start":0,"end":2,"pa":"Satnam","en":"Satnam","hi":"Satnam"}]');

    const item = ContentItem(
      id: 'japji',
      type: ContentType.prayer,
      titles: LocalizedTitles(en: 'Japji Sahib', pa: 'ਜਪੁਜੀ ਸਾਹਿਬ', hi: 'Japji'),
      enabled: true,
      activeTrackId: 'default',
      tracks: {},
      categoryId: 'nitnem',
      displayOrder: 1,
    );

    final prayerCtrl = Get.put(
      PrayerController(
        transcriptSyncEngine: const TranscriptSyncEngine(),
        audioReady: Future<void>.value(),
      ),
      tag: 'japji',
    );
    prayerCtrl.prayerTitle.value = 'Japji Sahib';

    final navArgs = PrayerNavArgs(
      title: 'Japji Sahib',
      audioPath: audioFile.path,
      transcriptPath: transFile.path,
      audioIsLocalFile: true,
      transcriptIsLocalFile: true,
      contentItem: item,
      currentLang: 'en',
    );

    miniCtrl.setCurrentPrayer(
      title: 'Japji Sahib',
      hasAudio: true,
      navArgs: navArgs,
    );
    await tester.runAsync(() async {
      await prayerCtrl.loadContent(
        audioPath: audioFile.path,
        transcriptPath: transFile.path,
        audioIsLocalFile: true,
        transcriptIsLocalFile: true,
        item: item,
        currentLang: 'en',
      );
      await fakePlayer.play();
      fakePlayer.emitPosition(const Duration(seconds: 3));
      await Future<void>.delayed(Duration.zero);
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.resolve(
          const ThemeConfig(themeId: 'sacred_radiance_light', amoled: false),
        ),
        home: const ExpandablePlayerOverlay(
          child: Scaffold(body: Center(child: Text('Home'))),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // Verify MiniPlayerBar is docked and every Text inside it has a Material ancestor
    final miniFinder = find.byType(MiniPlayerBar);
    expect(miniFinder, findsOneWidget);
    final titleFinder = find.descendant(
      of: miniFinder,
      matching: find.text('Japji Sahib'),
    );
    expect(titleFinder, findsOneWidget);
    expect(
      find.ancestor(of: titleFinder, matching: find.byType(Material)),
      findsWidgets,
    );

    // Tapping MiniPlayerBar expands the player continuously to full screen
    await tester.tap(titleFinder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(miniCtrl.isExpanded.value, isTrue);
    expect(miniCtrl.expandProgress.value, equals(1.0));

    // Collapsing returns smoothly back to the docked MiniPlayerBar
    miniCtrl.collapse();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(miniCtrl.isExpanded.value, isFalse);
    expect(miniCtrl.expandProgress.value, equals(0.0));
    expect(find.byType(MiniPlayerBar), findsOneWidget);

    // Dragging MiniPlayerBar upward past miniOpacity == 0 (e.g. ~45% height) and releasing
    // must NOT get stuck halfway — it must complete expansion to 1.0.
    final dragStart = tester.getCenter(find.byType(MiniPlayerBar));
    final gesture = await tester.startGesture(dragStart);
    await gesture.moveBy(const Offset(0, -120));
    await tester.pump();
    await gesture.moveBy(const Offset(0, -150));
    await tester.pump();
    expect(miniCtrl.expandProgress.value, greaterThan(0.25));
    expect(miniCtrl.expandProgress.value, lessThan(1.0));
    await gesture.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(miniCtrl.isExpanded.value, isTrue);
    expect(miniCtrl.expandProgress.value, equals(1.0));

    // Verify SacredModeToggle is compact (34px) in the AppBar and switches LISTEN <-> READ
    final toggleFinder = find.byType(SacredModeToggle);
    expect(toggleFinder, findsOneWidget);
    expect(tester.getSize(toggleFinder).height, lessThanOrEqualTo(36.0));
    expect(find.text('LISTEN'), findsOneWidget);
    expect(prayerCtrl.primaryMode.value, equals(PrimaryMode.audio));

    await tester.tap(toggleFinder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(prayerCtrl.primaryMode.value, equals(PrimaryMode.focus));
    expect(find.text('READ'), findsOneWidget);

    await tester.tap(toggleFinder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    expect(prayerCtrl.primaryMode.value, equals(PrimaryMode.audio));
    expect(find.text('LISTEN'), findsOneWidget);

    // Let PrayerController's 5s header-hide timer settle before test teardown
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('crossing 1s playback (hasPlayedEnough) preserves PrayerPage state and scroll position', (tester) async {
    final audioFile = File('${tempDir.path}/chaupai.mp3')..writeAsBytesSync([1, 2, 3]);
    final transFile = File('${tempDir.path}/chaupai.json')
      ..writeAsStringSync(
        '{"segments":['
        '{"startTime":0.0,"endTime":0.5,"pa":"Line 0"},'
        '{"startTime":0.5,"endTime":1.5,"pa":"Line 1"},'
        '{"startTime":1.5,"endTime":3.0,"pa":"Line 2"},'
        '{"startTime":3.0,"endTime":4.5,"pa":"Line 3"},'
        '{"startTime":4.5,"endTime":6.0,"pa":"Line 4"},'
        '{"startTime":6.0,"endTime":8.0,"pa":"Line 5"}'
        ']}',
      );

    const item = ContentItem(
      id: 'chaupai_sahib',
      type: ContentType.prayer,
      titles: LocalizedTitles(en: 'Chaupai Sahib', pa: 'ਚੌਪਈ ਸਾਹਿਬ', hi: 'चौपाई साहिब'),
      enabled: true,
      activeTrackId: 'track_1',
      tracks: {},
      categoryId: 'Nitnem',
      displayOrder: 2,
    );

    final prayerCtrl = Get.put(
      PrayerController(
        transcriptSyncEngine: const TranscriptSyncEngine(),
        audioReady: Future<void>.value(),
      ),
      tag: 'chaupai_sahib',
    );
    prayerCtrl.prayerTitle.value = 'Chaupai Sahib';

    final navArgs = PrayerNavArgs(
      title: 'Chaupai Sahib',
      audioPath: audioFile.path,
      transcriptPath: transFile.path,
      audioIsLocalFile: true,
      transcriptIsLocalFile: true,
      contentItem: item,
      currentLang: 'pa',
    );

    miniCtrl.setCurrentPrayer(
      title: 'Chaupai Sahib',
      hasAudio: true,
      navArgs: navArgs,
    );
    miniCtrl.expand();

    await tester.runAsync(() async {
      await prayerCtrl.loadContent(
        audioPath: audioFile.path,
        transcriptPath: transFile.path,
        audioIsLocalFile: true,
        transcriptIsLocalFile: true,
        item: item,
        currentLang: 'pa',
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.resolve(
          const ThemeConfig(themeId: 'sacred_radiance_light', amoled: false),
        ),
        home: const ExpandablePlayerOverlay(
          child: Scaffold(body: Center(child: Text('Home'))),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(miniCtrl.hasPlayedEnough.value, isFalse);
    final State stateBefore1s = tester.state(find.byType(PrayerPage));

    // Start playback and advance into segment 1 before 1.0s
    await tester.runAsync(() async {
      await fakePlayer.play();
      fakePlayer.emitPosition(const Duration(milliseconds: 700));
      await Future<void>.delayed(Duration.zero);
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));

    final line1Before = tester.getTopLeft(find.text('Line 1')).dy;

    // Cross the 1.0s mark so `hasPlayedEnough` flips false -> true
    await tester.runAsync(() async {
      fakePlayer.emitPosition(const Duration(milliseconds: 1100));
      await Future<void>.delayed(Duration.zero);
    });
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(miniCtrl.hasPlayedEnough.value, isTrue);
    final State stateAfter1s = tester.state(find.byType(PrayerPage));
    expect(identical(stateBefore1s, stateAfter1s), isTrue);

    final line1After = tester.getTopLeft(find.text('Line 1')).dy;
    expect(line1After, closeTo(line1Before, 1.0));

    // Let PrayerController's 5s header-hide timer settle before test teardown
    await tester.pump(const Duration(seconds: 5));
  });
}
