import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:just_audio/just_audio.dart';
import 'package:nitnem/controllers/mini_player_controller.dart';
import 'package:nitnem/controllers/prayer_controller.dart';
import 'package:nitnem/models/content_item.dart';
import 'package:nitnem/services/audio_playback_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:nitnem/services/transcript_sync_engine.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeAudioPlayer extends Fake implements AudioPlayer {
  final _positionController = StreamController<Duration>.broadcast();
  final _durationController = StreamController<Duration?>.broadcast();
  final _playingController = StreamController<bool>.broadcast();
  final _speedController = StreamController<double>.broadcast();
  final _processingStateController = StreamController<ProcessingState>.broadcast();

  bool _playing = false;
  ProcessingState _processingState = ProcessingState.idle;
  Duration? _duration = Duration.zero;
  Duration _position = Duration.zero;
  double _speed = 1.0;

  int setAudioSourceCalls = 0;
  int playCalls = 0;
  int pauseCalls = 0;
  int stopCalls = 0;
  final List<Duration> seekCalls = [];
  Duration artificialLoadDelay = Duration.zero;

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
    setAudioSourceCalls++;
    _processingState = ProcessingState.loading;
    if (artificialLoadDelay > Duration.zero) {
      await Future<void>.delayed(artificialLoadDelay);
    }
    _duration = const Duration(minutes: 5);
    _position = initialPosition ?? Duration.zero;
    _processingState = ProcessingState.ready;
    _durationController.add(_duration);
    _positionController.add(_position);
    return _duration;
  }

  @override
  Future<void> play() async {
    playCalls++;
    _playing = true;
    _playingController.add(true);
  }

  @override
  Future<void> pause() async {
    pauseCalls++;
    _playing = false;
    _playingController.add(false);
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    _playing = false;
    _processingState = ProcessingState.idle;
    _position = Duration.zero;
    _playingController.add(false);
    _positionController.add(Duration.zero);
  }

  @override
  Future<void> seek(Duration? position, {int? index}) async {
    final target = position ?? Duration.zero;
    seekCalls.add(target);
    _position = target;
    _positionController.add(target);
  }

  @override
  Future<void> setSpeed(double speed) async {
    _speed = speed;
    _speedController.add(_speed);
  }

  Future<void> closeStreams() async {
    await _positionController.close();
    await _durationController.close();
    await _playingController.close();
    await _speedController.close();
    await _processingStateController.close();
  }
}

ContentItem _makePrayerItem(String id, String title) {
  return ContentItem(
    id: id,
    type: ContentType.prayer,
    titles: LocalizedTitles(en: title, pa: title, hi: title),
    enabled: true,
    activeTrackId: 'default',
    tracks: const {},
    categoryId: 'nitnem',
    displayOrder: 1,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeAudioPlayer fakePlayer;
  late AudioPlaybackService playbackService;
  late MiniPlayerController miniController;
  late Directory tempDir;

  setUp(() async {
    Get.testMode = true;
    Get.reset();
    SharedPreferences.setMockInitialValues({});
    await SharedPrefsService.init();

    tempDir = Directory.systemTemp.createTempSync('nitnem_player_test_');
    fakePlayer = FakeAudioPlayer();
    Get.put<AudioPlayer>(fakePlayer, permanent: true);
    playbackService = Get.put<AudioPlaybackService>(
      AudioPlaybackService(),
      permanent: true,
    );
    miniController = Get.put<MiniPlayerController>(
      MiniPlayerController(),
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

  group('AudioPlaybackService', () {
    test('latest loadAudio wins when concurrent loads occur', () async {
      fakePlayer.artificialLoadDelay = const Duration(milliseconds: 30);

      final first = playbackService.loadAudio(
        audioPath: 'https://example.com/a.mp3',
        isLocalFile: false,
        title: 'Prayer A',
        artworkUri: null,
        contentId: 'prayer-a',
      );
      final second = playbackService.loadAudio(
        audioPath: 'https://example.com/b.mp3',
        isLocalFile: false,
        title: 'Prayer B',
        artworkUri: null,
        contentId: 'prayer-b',
      );

      final results = await Future.wait([first, second]);
      expect(results, equals([false, true]));
      expect(playbackService.currentContentKey, equals('prayer-b'));
      expect(playbackService.isLoadedFor('prayer-b'), isTrue);
      expect(playbackService.isLoadedFor('prayer-a'), isFalse);
    });

    test('play seeks to zero when track is completed', () async {
      await playbackService.loadAudio(
        audioPath: 'https://example.com/a.mp3',
        isLocalFile: false,
        title: 'Prayer A',
        artworkUri: null,
        contentId: 'prayer-a',
      );
      fakePlayer.setCompleted();

      await playbackService.play();

      expect(fakePlayer.seekCalls, contains(Duration.zero));
      expect(fakePlayer.playCalls, equals(1));
    });
  });

  group('MiniPlayerController', () {
    test('preserves playback state when re-selecting same prayer, resets on different prayer', () async {
      final itemA = _makePrayerItem('japji', 'Japji Sahib');
      final itemB = _makePrayerItem('jaap', 'Jaap Sahib');

      final argsA = PrayerNavArgs(
        title: 'Japji Sahib',
        audioPath: '/tmp/a.mp3',
        transcriptPath: '/tmp/a.json',
        contentItem: itemA,
        currentLang: 'en',
      );
      final argsB = PrayerNavArgs(
        title: 'Jaap Sahib',
        audioPath: '/tmp/b.mp3',
        transcriptPath: '/tmp/b.json',
        contentItem: itemB,
        currentLang: 'en',
      );

      miniController.setCurrentPrayer(
        title: 'Japji Sahib',
        hasAudio: true,
        navArgs: argsA,
      );
      await fakePlayer.play();
      fakePlayer.emitPosition(const Duration(seconds: 2));
      await Future<void>.delayed(Duration.zero);

      expect(miniController.hasPlayedEnough.value, isTrue);
      expect(miniController.isActive.value, isTrue);

      // Re-selecting same prayer must NOT reset active state
      miniController.setCurrentPrayer(
        title: 'Japji Sahib',
        hasAudio: true,
        navArgs: argsA,
      );
      expect(miniController.hasPlayedEnough.value, isTrue);
      expect(miniController.isActive.value, isTrue);

      // Selecting different prayer stops previous audio and resets flags
      miniController.setCurrentPrayer(
        title: 'Jaap Sahib',
        hasAudio: true,
        navArgs: argsB,
      );
      expect(fakePlayer.stopCalls, greaterThanOrEqualTo(1));
      expect(miniController.hasPlayedEnough.value, isFalse);
      expect(miniController.isActive.value, isFalse);
      expect(miniController.navArgs?.contentItem?.id, equals('jaap'));
    });

    test('expand and collapse update state and dismiss clears navArgs', () {
      final args = PrayerNavArgs(
        title: 'Japji Sahib',
        audioPath: '/tmp/a.mp3',
        transcriptPath: '/tmp/a.json',
        contentItem: _makePrayerItem('japji', 'Japji Sahib'),
        currentLang: 'en',
      );

      miniController.setCurrentPrayer(
        title: 'Japji Sahib',
        hasAudio: true,
        navArgs: args,
      );
      miniController.expand();
      expect(miniController.isExpanded.value, isTrue);
      expect(miniController.expandProgress.value, equals(1.0));

      miniController.collapse();
      expect(miniController.isExpanded.value, isFalse);
      expect(miniController.expandProgress.value, equals(0.0));

      miniController.dismiss();
      expect(miniController.navArgs, isNull);
      expect(miniController.isActive.value, isFalse);
    });
  });

  group('PrayerController', () {
    test('deduplicates concurrent loadContent calls and reloads audio after switching prayers', () async {
      final audioA = File('${tempDir.path}/a.mp3')..writeAsBytesSync([1, 2, 3]);
      final transA = File('${tempDir.path}/a.json')
        ..writeAsStringSync('[{"start":0,"end":2,"pa":"test","en":"test","hi":"test"}]');

      final audioB = File('${tempDir.path}/b.mp3')..writeAsBytesSync([4, 5, 6]);
      final transB = File('${tempDir.path}/b.json')
        ..writeAsStringSync('[{"start":0,"end":2,"pa":"test b","en":"test b","hi":"test b"}]');

      final itemA = _makePrayerItem('japji', 'Japji Sahib');
      final itemB = _makePrayerItem('jaap', 'Jaap Sahib');

      final ctrlA = Get.put(
        PrayerController(
          transcriptSyncEngine: const TranscriptSyncEngine(),
          audioReady: Future<void>.value(),
        ),
        tag: 'japji',
      );
      ctrlA.prayerTitle.value = 'Japji Sahib';

      // Simulate rapid animation-frame calls to loadContent
      await Future.wait([
        ctrlA.loadContent(
          audioPath: audioA.path,
          transcriptPath: transA.path,
          audioIsLocalFile: true,
          transcriptIsLocalFile: true,
          item: itemA,
          currentLang: 'en',
        ),
        ctrlA.loadContent(
          audioPath: audioA.path,
          transcriptPath: transA.path,
          audioIsLocalFile: true,
          transcriptIsLocalFile: true,
          item: itemA,
          currentLang: 'en',
        ),
      ]);

      expect(fakePlayer.setAudioSourceCalls, equals(1));
      expect(ctrlA.hasAudio.value, isTrue);
      expect(playbackService.isLoadedFor('japji'), isTrue);

      // Play prayer A
      ctrlA.togglePlayback();
      await Future<void>.delayed(Duration.zero);
      expect(fakePlayer.playing, isTrue);

      // Re-calling loadContent for A while still active does NOT reload or pause
      await ctrlA.loadContent(
        audioPath: audioA.path,
        transcriptPath: transA.path,
        audioIsLocalFile: true,
        transcriptIsLocalFile: true,
        item: itemA,
        currentLang: 'en',
      );
      expect(fakePlayer.setAudioSourceCalls, equals(1));
      expect(fakePlayer.playing, isTrue);

      // Now switch to prayer B
      final ctrlB = Get.put(
        PrayerController(
          transcriptSyncEngine: const TranscriptSyncEngine(),
          audioReady: Future<void>.value(),
        ),
        tag: 'jaap',
      );
      ctrlB.prayerTitle.value = 'Jaap Sahib';

      await ctrlB.loadContent(
        audioPath: audioB.path,
        transcriptPath: transB.path,
        audioIsLocalFile: true,
        transcriptIsLocalFile: true,
        item: itemB,
        currentLang: 'en',
      );
      expect(fakePlayer.setAudioSourceCalls, equals(2));
      expect(playbackService.isLoadedFor('jaap'), isTrue);

      // Re-open prayer A: ctrlA already has _contentLoaded=true, MUST reload A's audio!
      await ctrlA.loadContent(
        audioPath: audioA.path,
        transcriptPath: transA.path,
        audioIsLocalFile: true,
        transcriptIsLocalFile: true,
        item: itemA,
        currentLang: 'en',
      );
      expect(fakePlayer.setAudioSourceCalls, equals(3));
      expect(playbackService.isLoadedFor('japji'), isTrue);
    });
  });
}
