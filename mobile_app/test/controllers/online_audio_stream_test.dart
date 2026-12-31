import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:just_audio/just_audio.dart';
import 'package:nitnem/controllers/mini_player_controller.dart';
import 'package:nitnem/models/content_item.dart';
import 'package:nitnem/services/audio_playback_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeStreamAudioPlayer extends Fake implements AudioPlayer {
  final _positionController = StreamController<Duration>.broadcast();
  final _durationController = StreamController<Duration?>.broadcast();
  final _playingController = StreamController<bool>.broadcast();
  final _speedController = StreamController<double>.broadcast();
  final _processingStateController = StreamController<ProcessingState>.broadcast();

  bool _playing = false;
  ProcessingState _processingState = ProcessingState.idle;
  Duration? _duration = const Duration(minutes: 7);
  double _speed = 1.0;

  int seekCalls = 0;
  int speedCalls = 0;
  AudioSource? lastSource;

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

  void emitProcessingState(ProcessingState state) {
    _processingState = state;
    _processingStateController.add(state);
  }

  @override
  Future<Duration?> setAudioSource(
    AudioSource source, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
  }) async {
    lastSource = source;
    _processingState = ProcessingState.ready;
    _processingStateController.add(ProcessingState.ready);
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
    seekCalls++;
    _positionController.add(position ?? Duration.zero);
  }

  @override
  Future<void> setSpeed(double speed) async {
    speedCalls++;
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeStreamAudioPlayer fakePlayer;
  late AudioPlaybackService playbackService;

  setUp(() async {
    Get.testMode = true;
    Get.reset();
    SharedPreferences.setMockInitialValues({});
    await SharedPrefsService.init();

    fakePlayer = _FakeStreamAudioPlayer();
    Get.put<AudioPlayer>(fakePlayer, permanent: true);
    playbackService = Get.put(AudioPlaybackService(), permanent: true);
  });

  tearDown(() async {
    await fakePlayer.closeStreams();
    Get.reset();
  });

  test('ContentItem parses shabad and audio_stream fields cleanly', () {
    final shabad = ContentItem.fromMap({
      'id': 'shabad-1',
      'type': 'shabad',
      'titles': {'en': 'Shabad One', 'pa': 'ਸ਼ਬਦ', 'hi': 'शबद'},
      'enabled': false,
      'stream_enabled': true,
      'audio_url': 'https://archive.org/download/test/shabad.mp3',
      'artist': 'Bhai Harjinder Singh Ji',
      'source_name': 'Archive.org',
      'duration_seconds': 315,
      'categoryId': 'shabads',
      'displayOrder': 1,
    });

    expect(shabad.type, ContentType.shabad);
    expect(shabad.enabled, isTrue);
    expect(shabad.isOnlineAudio, isTrue);
    expect(shabad.isLiveAudio, isFalse);
    expect(shabad.resolvedAudioUrl, 'https://archive.org/download/test/shabad.mp3');
    expect(shabad.artist, 'Bhai Harjinder Singh Ji');
    expect(shabad.sourceName, 'Archive.org');
    expect(shabad.durationSeconds, 315);
    expect(shabad.toMap()['enabled'], isFalse);
    expect(shabad.toMap()['stream_enabled'], isTrue);

    final live = ContentItem.fromMap({
      'id': 'sgpc-live',
      'type': 'audio_stream',
      'titles': {'en': 'Harmandir Sahib Live', 'pa': 'ਲਾਈਵ', 'hi': 'लाइव'},
      'enabled': false,
      'stream_enabled': true,
      'audio_url': 'https://live.sgpc.net:8443/;stream.mp3',
      'artist': 'SGPC Sri Amritsar',
      'source_name': 'SGPC Live',
      'categoryId': 'live',
      'displayOrder': 2,
    });

    expect(live.type, ContentType.audio_stream);
    expect(live.enabled, isTrue);
    expect(live.isOnlineAudio, isTrue);
    expect(live.isLiveAudio, isTrue);
    expect(live.toMap()['type'], 'audio_stream');
    expect(live.toMap()['enabled'], isFalse);
    expect(live.toMap()['stream_enabled'], isTrue);
  });

  test('AudioPlaybackService guards seek and speed on live streams', () async {
    final loaded = await playbackService.loadAudio(
      audioPath: 'https://live.sgpc.net:8443/;stream.mp3',
      isLocalFile: false,
      title: 'Sri Harmandir Sahib Live',
      artworkUri: null,
      contentId: 'sgpc-live',
      artist: 'SGPC Sri Amritsar',
      isLive: true,
    );

    expect(loaded, isTrue);
    expect(playbackService.isLive.value, isTrue);
    expect(playbackService.totalDuration.value, Duration.zero);
    expect(playbackService.currentArtist.value, 'SGPC Sri Amritsar');

    playbackService.seek(const Duration(seconds: 30));
    playbackService.skipForward();
    playbackService.skipBackward();
    playbackService.changePlaybackSpeed(1.25);

    expect(fakePlayer.seekCalls, 0);
    expect(fakePlayer.speedCalls, 0);
  });

  test('AudioPlaybackService tracks buffering state and allows seek for shabads', () async {
    final loaded = await playbackService.loadAudio(
      audioPath: 'https://archive.org/download/test/shabad.mp3',
      isLocalFile: false,
      title: 'So Satgur Pyara',
      artworkUri: null,
      contentId: 'shabad-1',
      artist: 'Bhai Harjinder Singh Ji',
      isLive: false,
    );

    expect(loaded, isTrue);
    expect(playbackService.isLive.value, isFalse);
    expect(playbackService.totalDuration.value, const Duration(minutes: 7));

    fakePlayer.emitProcessingState(ProcessingState.buffering);
    await Future<void>.delayed(Duration.zero);
    expect(playbackService.isBuffering.value, isTrue);

    fakePlayer.emitProcessingState(ProcessingState.ready);
    await Future<void>.delayed(Duration.zero);
    expect(playbackService.isBuffering.value, isFalse);

    playbackService.skipForward();
    expect(fakePlayer.seekCalls, 1);
  });

  test('MiniPlayerController tracks live and shabad metadata', () {
    final miniCtrl = Get.put(MiniPlayerController(), permanent: true);

    miniCtrl.setCurrentPrayer(
      title: 'Harmandir Sahib Live',
      hasAudio: true,
      navArgs: const PrayerNavArgs(
        title: 'Harmandir Sahib Live',
        audioPath: 'https://live.sgpc.net:8443/;stream.mp3',
        transcriptPath: '',
        isOnlineAudio: true,
        isLiveStream: true,
        artist: 'SGPC Sri Amritsar',
        sourceName: 'SGPC Live',
        autoPlay: true,
      ),
    );

    expect(miniCtrl.isLive.value, isTrue);
    expect(miniCtrl.isOnlineAudio.value, isTrue);
    expect(miniCtrl.subtitle.value, 'SGPC Sri Amritsar');

    miniCtrl.dismiss();
    expect(miniCtrl.isLive.value, isFalse);
    expect(miniCtrl.isOnlineAudio.value, isFalse);
    expect(miniCtrl.subtitle.value, isEmpty);
  });
}
