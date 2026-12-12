import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:just_audio/just_audio.dart';
import 'package:nitnem/controllers/mini_player_controller.dart';
import 'package:nitnem/controllers/prayer_controller.dart';
import 'package:nitnem/controllers/streak_controller.dart';
import 'package:nitnem/models/content_item.dart';
import 'package:nitnem/services/audio_playback_service.dart';
import 'package:nitnem/services/prayer_completion_tracker.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:nitnem/services/transcript_sync_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestAudioPlayer extends Fake implements AudioPlayer {
  final _positionController = StreamController<Duration>.broadcast();
  final _durationController = StreamController<Duration?>.broadcast();
  final _playingController = StreamController<bool>.broadcast();
  final _speedController = StreamController<double>.broadcast();
  final _processingStateController =
      StreamController<ProcessingState>.broadcast();

  bool _playing = false;
  ProcessingState _processingState = ProcessingState.idle;
  Duration? _duration = const Duration(seconds: 100);
  Duration _position = Duration.zero;

  @override
  Stream<Duration> get positionStream => _positionController.stream;

  @override
  Stream<Duration?> get durationStream => _durationController.stream;

  @override
  Stream<bool> get playingStream => _playingController.stream;

  @override
  Stream<double> get speedStream => _speedController.stream;

  @override
  Stream<ProcessingState> get processingStateStream =>
      _processingStateController.stream;

  @override
  bool get playing => _playing;

  @override
  ProcessingState get processingState => _processingState;

  @override
  Duration? get duration => _duration;

  void emitPosition(Duration pos) {
    _position = pos;
    _positionController.add(pos);
  }

  void setCompleted() {
    _playing = false;
    _processingState = ProcessingState.completed;
    _processingStateController.add(ProcessingState.completed);
    _playingController.add(false);
  }

  @override
  Future<Duration?> setAudioSource(
    AudioSource source, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
  }) async {
    _processingState = ProcessingState.ready;
    _duration = const Duration(seconds: 100);
    _position = initialPosition ?? Duration.zero;
    _durationController.add(_duration);
    _positionController.add(_position);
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
    final target = position ?? Duration.zero;
    _position = target;
    _positionController.add(target);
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

  group('PrayerCompletionTracker', () {
    test('audio mode requires both completion and >= 60% active listening time', () {
      var now = DateTime(2026, 12, 13, 6, 0, 0);
      final tracker = PrayerCompletionTracker(
        prayerId: 'japji',
        totalSegments: 10,
        audioDuration: const Duration(seconds: 100),
        nowProvider: () => now,
      );

      expect(tracker.requiredActiveDuration, equals(const Duration(seconds: 60)));

      // Scrubbing straight to the end after 5 seconds must NOT complete
      tracker.setActive(true);
      now = now.add(const Duration(seconds: 5));
      tracker.recordAudioProgress(
        position: const Duration(seconds: 99),
        total: const Duration(seconds: 100),
        completed: true,
      );
      expect(tracker.checkAndMarkCompleted(), isFalse);

      // Listening for >= 60 seconds total and reaching completion succeeds
      now = now.add(const Duration(seconds: 55));
      expect(tracker.checkAndMarkCompleted(), isTrue);
      // Idempotent on subsequent checks
      expect(tracker.checkAndMarkCompleted(), isFalse);
    });

    test('read mode requires top-to-bottom scroll and >= 60% of audio length', () {
      var now = DateTime(2026, 12, 13, 6, 0, 0);
      final tracker = PrayerCompletionTracker(
        prayerId: 'japji',
        totalSegments: 20,
        audioDuration: const Duration(seconds: 100),
        nowProvider: () => now,
      );

      // Sitting at top for 70s without reaching bottom does NOT complete
      tracker.setActive(true);
      tracker.recordVisibleBounds(minVisibleSegment: 0, maxVisibleSegment: 4);
      now = now.add(const Duration(seconds: 70));
      expect(tracker.checkAndMarkCompleted(), isFalse);

      // Scrolling to bottom completes immediately once >= 60% time was spent
      tracker.recordVisibleBounds(
        minVisibleSegment: 15,
        maxVisibleSegment: 19,
        sawBottom: true,
      );
      expect(tracker.checkAndMarkCompleted(), isTrue);
    });

    test('read mode rejects jumping straight to bottom without starting at top', () {
      var now = DateTime(2026, 12, 13, 6, 0, 0);
      final tracker = PrayerCompletionTracker(
        prayerId: 'jaap',
        totalSegments: 30,
        audioDuration: const Duration(seconds: 100),
        nowProvider: () => now,
      );

      tracker.setActive(true);
      tracker.recordVisibleBounds(minVisibleSegment: 20, maxVisibleSegment: 29, sawBottom: true);
      now = now.add(const Duration(seconds: 80));
      expect(tracker.checkAndMarkCompleted(), isFalse);

      // Visiting top afterward satisfies top-to-bottom
      tracker.recordVisibleBounds(minVisibleSegment: 0, maxVisibleSegment: 4, sawTop: true);
      expect(tracker.checkAndMarkCompleted(), isTrue);
    });

    test('falls back to line count * 4s when audio is unavailable', () {
      var now = DateTime(2026, 12, 13, 6, 0, 0);
      final tracker = PrayerCompletionTracker(
        prayerId: 'sohila',
        totalSegments: 10, // 10 * 4s = 40s -> 60% = 24s
        audioDuration: null,
        nowProvider: () => now,
      );

      expect(tracker.referenceDuration, equals(const Duration(seconds: 40)));
      expect(tracker.requiredActiveDuration, equals(const Duration(seconds: 24)));

      tracker.setActive(true);
      tracker.recordVisibleBounds(
        minVisibleSegment: 0,
        maxVisibleSegment: 9,
        sawTop: true,
        sawBottom: true,
      );
      now = now.add(const Duration(seconds: 23));
      expect(tracker.checkAndMarkCompleted(), isFalse);

      now = now.add(const Duration(seconds: 1));
      expect(tracker.checkAndMarkCompleted(), isTrue);
    });

    test('combines active listen time from start and read time to bottom', () {
      var now = DateTime(2026, 12, 13, 6, 0, 0);
      final tracker = PrayerCompletionTracker(
        prayerId: 'rehras',
        totalSegments: 20,
        audioDuration: const Duration(seconds: 100),
        nowProvider: () => now,
      );

      // Listen for 35s from start
      tracker.setActive(true);
      tracker.recordAudioProgress(
        position: const Duration(seconds: 5),
        total: const Duration(seconds: 100),
        completed: false,
      );
      now = now.add(const Duration(seconds: 35));
      tracker.setActive(false);

      // Pause for 5 minutes (must not count)
      now = now.add(const Duration(minutes: 5));

      // Switch to read mode for 25s and reach bottom (35 + 25 = 60s)
      tracker.setActive(true);
      now = now.add(const Duration(seconds: 25));
      tracker.recordVisibleBounds(minVisibleSegment: 15, maxVisibleSegment: 19);
      expect(tracker.checkAndMarkCompleted(), isTrue);
    });
  });

  group('StreakController', () {
    setUp(() async {
      Get.testMode = true;
      Get.reset();
      SharedPreferences.setMockInitialValues({});
      await SharedPrefsService.resetForTest();
    });

    tearDown(() {
      Get.reset();
    });

    test('increments streak once per day, tracks best, resets after missed day, and persists', () async {
      var now = DateTime(2026, 12, 10, 7, 0);
      final prefs = SharedPrefsService.instance;

      var ctrl = StreakController(prefs: prefs, nowProvider: () => now);
      ctrl.onInit();

      expect(ctrl.currentStreak.value, equals(0));
      expect(ctrl.isCompletedToday.value, isFalse);

      // Day 1: Japji Sahib
      final res1 = await ctrl.recordPrayerCompletion('japji-sahib');
      expect(res1.newlyCompletedPrayerToday, isTrue);
      expect(res1.streakIncremented, isTrue);
      expect(res1.newStreak, equals(1));
      expect(ctrl.currentStreak.value, equals(1));
      expect(ctrl.bestStreak.value, equals(1));
      expect(ctrl.totalCompletions.value, equals(1));
      expect(ctrl.isPrayerCompletedToday('japji-sahib'), isTrue);

      // Day 1: 2nd prayer (Rehras) marks tile done without double-incrementing streak
      final res2 = await ctrl.recordPrayerCompletion('rehras-sahib');
      expect(res2.newlyCompletedPrayerToday, isTrue);
      expect(res2.streakIncremented, isFalse);
      expect(res2.newStreak, equals(1));
      expect(ctrl.totalCompletions.value, equals(2));
      expect(ctrl.isPrayerCompletedToday('rehras-sahib'), isTrue);

      // Duplicate same prayer same day is no-op
      final resDup = await ctrl.recordPrayerCompletion('japji-sahib');
      expect(resDup.newlyCompletedPrayerToday, isFalse);
      expect(ctrl.totalCompletions.value, equals(2));

      // Day 2: consecutive day increments streak to 2
      now = DateTime(2026, 12, 11, 8, 0);
      ctrl.refreshForToday();
      expect(ctrl.currentStreak.value, equals(1));
      expect(ctrl.isCompletedToday.value, isFalse);
      expect(ctrl.isPrayerCompletedToday('japji-sahib'), isFalse);

      final resDay2 = await ctrl.recordPrayerCompletion('japji-sahib');
      expect(resDay2.streakIncremented, isTrue);
      expect(ctrl.currentStreak.value, equals(2));
      expect(ctrl.bestStreak.value, equals(2));

      // Reload controller from SharedPreferences on Day 2
      ctrl.onClose();
      ctrl = StreakController(prefs: prefs, nowProvider: () => now);
      ctrl.onInit();
      expect(ctrl.currentStreak.value, equals(2));
      expect(ctrl.bestStreak.value, equals(2));
      expect(ctrl.isCompletedToday.value, isTrue);
      expect(ctrl.isPrayerCompletedToday('japji-sahib'), isTrue);

      // Skip Day 3 -> on Day 4 effective streak resets to 0, best remains 2
      now = DateTime(2026, 12, 13, 8, 0);
      ctrl.refreshForToday();
      expect(ctrl.currentStreak.value, equals(0));
      expect(ctrl.bestStreak.value, equals(2));

      final resDay4 = await ctrl.recordPrayerCompletion('sohila');
      expect(resDay4.newStreak, equals(1));
      expect(ctrl.bestStreak.value, equals(2));
      ctrl.onClose();
    });
  });

  group('PrayerController + StreakController integration', () {
    late _TestAudioPlayer fakePlayer;
    late Directory tempDir;

    setUp(() async {
      Get.testMode = true;
      Get.reset();
      SharedPreferences.setMockInitialValues({});
      await SharedPrefsService.resetForTest();

      tempDir = Directory.systemTemp.createTempSync('nitnem_streak_test_');
      fakePlayer = _TestAudioPlayer();
      Get.put<AudioPlayer>(fakePlayer, permanent: true);
      Get.put<AudioPlaybackService>(AudioPlaybackService(), permanent: true);
      Get.put<MiniPlayerController>(MiniPlayerController(), permanent: true);
    });

    tearDown(() async {
      Get.reset();
      await fakePlayer.closeStreams();
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('completing full audio after >= 60% elapsed time increments StreakController', () async {
      var now = DateTime(2026, 12, 13, 6, 0, 0);
      final streakCtrl = Get.put(
        StreakController(prefs: SharedPrefsService.instance, nowProvider: () => now),
        permanent: true,
      );

      final audioFile = File('${tempDir.path}/a.mp3')..writeAsBytesSync([1, 2, 3]);
      final transFile = File('${tempDir.path}/a.json')
        ..writeAsStringSync('[{"start":0,"end":100,"pa":"Satnam","en":"Satnam","hi":"Satnam"}]');

      const item = ContentItem(
        id: 'japji-sahib',
        type: ContentType.prayer,
        titles: LocalizedTitles(en: 'Japji Sahib', pa: 'ਜਪੁਜੀ ਸਾਹਿਬ', hi: 'Japji'),
        enabled: true,
        activeTrackId: 'default',
        tracks: {},
      );

      final prayerCtrl = Get.put(
        PrayerController(
          transcriptSyncEngine: const TranscriptSyncEngine(),
          audioReady: Future<void>.value(),
          streakController: streakCtrl,
          nowProvider: () => now,
        ),
        tag: 'japji-sahib',
      );
      prayerCtrl.prayerTitle.value = 'Japji Sahib';

      await prayerCtrl.loadContent(
        audioPath: audioFile.path,
        transcriptPath: transFile.path,
        audioIsLocalFile: true,
        transcriptIsLocalFile: true,
        item: item,
        currentLang: 'en',
      );

      // Start playback
      prayerCtrl.togglePlayback();
      await Future<void>.delayed(Duration.zero);

      // Only 10s elapsed, even if completed -> does not count
      now = now.add(const Duration(seconds: 10));
      fakePlayer.emitPosition(const Duration(seconds: 99));
      await Future<void>.delayed(Duration.zero);
      expect(streakCtrl.currentStreak.value, equals(0));

      // Replay/continue until >= 60s elapsed and audio completes
      now = now.add(const Duration(seconds: 55));
      fakePlayer.setCompleted();
      await Future<void>.delayed(Duration.zero);

      expect(streakCtrl.currentStreak.value, equals(1));
      expect(streakCtrl.isPrayerCompletedToday('japji-sahib'), isTrue);
    });
  });
}
