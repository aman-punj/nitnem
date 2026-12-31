import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart' show MediaItem;
import 'package:nitnem/controllers/font_size_controller.dart';
import 'package:nitnem/controllers/home_controller.dart';
import 'package:nitnem/controllers/kirtan_queue_controller.dart';
import 'package:nitnem/controllers/language_controller.dart';
import 'package:nitnem/controllers/mini_player_controller.dart';
import 'package:nitnem/core/design_system/models/theme_config.dart';
import 'package:nitnem/core/design_system/theme/app_theme.dart';
import 'package:nitnem/core/design_system/widgets/mini_player_bar.dart';
import 'package:nitnem/models/content_category.dart';
import 'package:nitnem/models/content_item.dart';
import 'package:nitnem/screens/stream_player_page.dart';
import 'package:nitnem/services/analytics_service.dart';
import 'package:nitnem/services/audio_playback_service.dart';
import 'package:nitnem/services/connectivity_service.dart';
import 'package:nitnem/services/firebase_category_service.dart';
import 'package:nitnem/services/firebase_content_service.dart';
import 'package:nitnem/services/local_content_service.dart';
import 'package:nitnem/services/localization_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:nitnem/services/transcript_sync_service.dart';
import 'package:nitnem/controllers/app_info_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakePlaylistAudioPlayer extends Fake implements AudioPlayer {
  final _positionController = StreamController<Duration>.broadcast();
  final _durationController = StreamController<Duration?>.broadcast();
  final _playingController = StreamController<bool>.broadcast();
  final _speedController = StreamController<double>.broadcast();
  final _processingStateController = StreamController<ProcessingState>.broadcast();
  final _currentIndexController = StreamController<int?>.broadcast();
  final _errorController = StreamController<PlayerException>.broadcast();

  final List<AudioSource> playlist = [];
  int? _currentIndex;
  bool _playing = false;
  ProcessingState _processingState = ProcessingState.idle;
  final Duration _duration = const Duration(minutes: 4);
  Duration _position = Duration.zero;
  Duration buffered = Duration.zero;
  double _speed = 1.0;

  int stopCalls = 0;
  int playCalls = 0;
  int pauseCalls = 0;
  int setAudioSourcesCalls = 0;
  int removeRangeCalls = 0;
  int addSourcesCalls = 0;
  int seekToNextCalls = 0;
  int seekToPreviousCalls = 0;
  final List<Duration> seekPositions = [];

  Duration artificialLoadDelay = Duration.zero;
  Duration artificialRemoveDelay = Duration.zero;
  Duration artificialSeekDelay = Duration.zero;
  /// How long the native player takes over a seek or a playlist edit.
  Duration nativeDelay = Duration.zero;
  final Set<String> failTrackIds = {};
  /// A server that takes the request and never answers.
  final Set<String> hangTrackIds = {};
  /// The index is reported some time after seek() has returned.
  Duration indexLag = Duration.zero;
  bool emitStaleIndexDuringLoad = false;
  bool emitErrorDuringFailedLoad = false;
  bool simulateAndroidAutoAdvanceOnCompletedAdd = false;
  bool _playWhenReady = false;
  int autoAdvanceCount = 0;
  Completer<void>? _loadInFlight;
  bool _loadsPoisoned = false;

  /// The player's last error, cleared as ExoPlayer clears it.
  int? errorCode;

  @override
  PlaybackEvent get playbackEvent => PlaybackEvent(errorCode: errorCode);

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
  Stream<int?> get currentIndexStream => _currentIndexController.stream;

  @override
  Stream<PlayerException> get errorStream => _errorController.stream;

  @override
  int? get currentIndex => _currentIndex;

  @override
  bool get playing => _playing;

  @override
  ProcessingState get processingState => _processingState;

  @override
  Duration? get duration => _duration;

  @override
  Duration get bufferedPosition => buffered;

  @override
  double get speed => _speed;

  List<String> get playlistKeys => playlist.map((s) {
        final tag = (s as UriAudioSource).tag;
        if (tag is MediaItem) {
          return tag.id.replaceFirst('shabad_', '');
        }
        return s.uri.toString();
      }).toList();

  List<String> get playlistTitles => playlist.map((s) {
        final tag = (s as UriAudioSource).tag;
        return tag is MediaItem ? tag.title : '';
      }).toList();

  /// Simulates native ExoPlayer reaching end of track when nothing follows
  /// (playWhenReady/playing may still be true until paused).
  void simulateNativeCompleted({bool keepPlayingFlag = false}) {
    _playing = keepPlayingFlag;
    _playWhenReady = true;
    _processingState = ProcessingState.completed;
    _playingController.add(_playing);
    _processingStateController.add(ProcessingState.completed);
  }

  /// Mirrors just_audio_background.dart play(): jumps to index 0 if completed.
  Future<void> simulateNotificationPlay() async {
    if (_processingState == ProcessingState.completed) {
      await seek(Duration.zero, index: 0);
    }
    await play();
  }

  /// Mirrors just_audio_background.dart skipToPrevious().
  Future<void> simulateNotificationPrevious() async {
    if (_currentIndex != null && _currentIndex! > 0) {
      await seek(Duration.zero, index: _currentIndex! - 1);
    }
  }

  /// Mirrors just_audio_background.dart skipToNext().
  Future<void> simulateNotificationNext() async {
    if (_currentIndex != null && _currentIndex! + 1 < playlist.length) {
      await seek(Duration.zero, index: _currentIndex! + 1);
    }
  }

  void emitPosition(Duration pos) {
    _position = pos;
    _positionController.add(pos);
  }

  void simulateTrackEnded() {
    if (_currentIndex != null && _currentIndex! + 1 < playlist.length) {
      _currentIndex = _currentIndex! + 1;
      _position = Duration.zero;
      _processingState = ProcessingState.ready;
      _currentIndexController.add(_currentIndex);
      _positionController.add(_position);
      _durationController.add(_duration);
      _processingStateController.add(ProcessingState.ready);
    } else {
      _playing = false;
      _processingState = ProcessingState.completed;
      _playingController.add(false);
      _processingStateController.add(ProcessingState.completed);
    }
  }

  void simulateAdvanceTo(int index) {
    _currentIndex = index;
    _position = Duration.zero;
    _processingState = ProcessingState.ready;
    _currentIndexController.add(index);
    _positionController.add(Duration.zero);
    _durationController.add(_duration);
  }

  /// Mirrors Android AudioPlayer.java:944-955 (`sendError` switches to idle).
  void emitError(String message, {int? index, bool switchToIdle = true}) {
    final errIdx = index ?? _currentIndex;
    errorCode = 500;
    if (switchToIdle) {
      _processingState = ProcessingState.idle;
      _playing = false;
      _processingStateController.add(ProcessingState.idle);
      _playingController.add(false);
    }
    _errorController.add(PlayerException(500, message, errIdx));
  }

  /// Stop in the notification: the native player is released behind the app's
  /// back and reports idle at whatever position it last noted.
  Future<void> simulateNotificationStop() async {
    _playing = false;
    _playWhenReady = false;
    _playingController.add(false);
    // With playing off, the old position shows before the player goes idle.
    _positionController.add(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    errorCode = null;
    _position = Duration.zero;
    emitProcessingState(ProcessingState.idle);
    _positionController.add(Duration.zero);
  }

  void emitProcessingState(ProcessingState state) {
    _processingState = state;
    _processingStateController.add(state);
  }

  void emitNotificationPause() {
    _playing = false;
    _playWhenReady = false;
    _playingController.add(false);
  }

  @override
  Future<Duration?> setAudioSource(
    AudioSource source, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
  }) async {
    playlist
      ..clear()
      ..add(source);
    _currentIndex = 0;
    _position = initialPosition ?? Duration.zero;
    _processingState = ProcessingState.ready;
    _durationController.add(_duration);
    _currentIndexController.add(0);
    return _duration;
  }

  @override
  Future<Duration?> setAudioSources(
    List<AudioSource> audioSources, {
    bool preload = true,
    int? initialIndex,
    Duration? initialPosition,
    ShuffleOrder? shuffleOrder,
  }) async {
    setAudioSourcesCalls++;
    final startIdx = (initialIndex ?? 0).clamp(0, audioSources.length - 1);
    final tag = (audioSources[startIdx] as UriAudioSource).tag;
    final key = tag is MediaItem ? tag.id.replaceFirst('shabad_', '') : '';

    if (emitStaleIndexDuringLoad) {
      // Simulate ExoPlayer/AVPlayer emitting index 0 before initialIndex settles.
      _currentIndex = 0;
      _currentIndexController.add(0);
    }
    // Seen on Android: overlapping loads fail the newer one and every load
    // after it with "Loading interrupted", until stop().
    if (_loadInFlight != null) _loadsPoisoned = true;
    final aborted = _loadInFlight = Completer<void>();
    if (artificialLoadDelay > Duration.zero) {
      await Future.any(
          [Future<void>.delayed(artificialLoadDelay), aborted.future]);
    }
    if (hangTrackIds.contains(key)) {
      _currentIndex = startIdx;
      emitProcessingState(ProcessingState.loading);
      await aborted.future;
    }
    if (identical(_loadInFlight, aborted)) _loadInFlight = null;
    if (_loadsPoisoned || aborted.isCompleted) {
      throw PlayerInterruptedException('Loading interrupted');
    }
    if (failTrackIds.contains(key)) {
      if (emitErrorDuringFailedLoad) {
        _errorController.add(PlayerException(404, 'Stream error $key', startIdx));
      }
      throw PlayerException(404, 'Failed to load $key', startIdx);
    }

    playlist
      ..clear()
      ..addAll(audioSources);
    _currentIndex = startIdx;
    _position = initialPosition ?? Duration.zero;
    _processingState = ProcessingState.ready;
    _currentIndexController.add(_currentIndex);
    _positionController.add(_position);
    _durationController.add(_duration);
    _processingStateController.add(ProcessingState.ready);
    return _duration;
  }

  @override
  Future<void> removeAudioSourceRange(int start, int end) async {
    removeRangeCalls++;
    await Future<void>.delayed(nativeDelay);
    if (artificialRemoveDelay > Duration.zero) {
      await Future<void>.delayed(artificialRemoveDelay);
    }
    playlist.removeRange(start, end);
  }

  @override
  Future<void> addAudioSources(List<AudioSource> audioSources) async {
    addSourcesCalls++;
    await Future<void>.delayed(nativeDelay);
    playlist.addAll(audioSources);
    // Model Android AudioPlayer.java onTimelineChanged when STATE_ENDED.
    if (simulateAndroidAutoAdvanceOnCompletedAdd &&
        _processingState == ProcessingState.completed &&
        _playWhenReady &&
        _currentIndex != null &&
        _currentIndex! + 1 < playlist.length) {
      autoAdvanceCount++;
      _currentIndex = _currentIndex! + 1;
      _playing = true;
      _processingState = ProcessingState.ready;
      _currentIndexController.add(_currentIndex);
      _playingController.add(true);
      _processingStateController.add(ProcessingState.ready);
    }
  }

  @override
  Future<void> insertAudioSources(int index, List<AudioSource> audioSources) async {
    playlist.insertAll(index, audioSources);
  }

  @override
  Future<void> seekToNext() async {
    seekToNextCalls++;
    if (artificialSeekDelay > Duration.zero) {
      await Future<void>.delayed(artificialSeekDelay);
    }
    if (_currentIndex != null && _currentIndex! + 1 < playlist.length) {
      await seek(Duration.zero, index: _currentIndex! + 1);
    }
  }

  @override
  Future<void> seekToPrevious() async {
    seekToPreviousCalls++;
    if (artificialSeekDelay > Duration.zero) {
      await Future<void>.delayed(artificialSeekDelay);
    }
    if (_currentIndex != null && _currentIndex! > 0) {
      await seek(Duration.zero, index: _currentIndex! - 1);
    }
  }

  @override
  Future<void> seek(Duration? position, {int? index}) async {
    // Mirrors Android AudioPlayer.java:1029: seek() is a silent no-op while
    // idle or loading.
    if (_processingState == ProcessingState.idle ||
        _processingState == ProcessingState.loading) {
      return;
    }
    // Seen on Android: seeking onto a broken item reports an error, leaves the
    // player idle and never completes.
    if (index != null &&
        failTrackIds.contains(playlistKeys[index])) {
      _currentIndex = index;
      _currentIndexController.add(index);
      scheduleMicrotask(() => emitError('Source error', index: index));
      return Completer<void>().future;
    }
    if (index != null && hangTrackIds.contains(playlistKeys[index])) {
      _currentIndex = index;
      _position = Duration.zero;
      _currentIndexController.add(index);
      _positionController.add(Duration.zero);
      emitProcessingState(ProcessingState.buffering);
      return Completer<void>().future;
    }
    if (nativeDelay > Duration.zero) {
      await Future<void>.delayed(nativeDelay);
    }
    final target = position ?? Duration.zero;
    seekPositions.add(target);
    _position = target;
    if (_processingState == ProcessingState.completed) {
      _processingState = ProcessingState.ready;
      _processingStateController.add(ProcessingState.ready);
    }
    if (index != null && indexLag > Duration.zero) {
      Timer(indexLag, () {
        _currentIndex = index;
        _currentIndexController.add(index);
      });
    } else if (index != null) {
      _currentIndex = index;
      _currentIndexController.add(index);
    }
    _positionController.add(target);
  }

  @override
  Future<void> play() async {
    playCalls++;
    _playing = true;
    _playWhenReady = true;
    _processingState = ProcessingState.ready;
    _playingController.add(true);
    _processingStateController.add(ProcessingState.ready);
  }

  @override
  Future<void> pause() async {
    pauseCalls++;
    _playing = false;
    _playWhenReady = false;
    _playingController.add(false);
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    _loadsPoisoned = false;
    _loadInFlight?.complete();
    _loadInFlight = null;
    _playing = false;
    _playWhenReady = false;
    _processingState = ProcessingState.idle;
    _position = Duration.zero;
    _playingController.add(false);
  }

  @override
  Future<void> setSpeed(double speed) async {
    _speed = speed;
    _speedController.add(speed);
  }

  Future<void> closeStreams() async {
    await _positionController.close();
    await _durationController.close();
    await _playingController.close();
    await _speedController.close();
    await _processingStateController.close();
    await _currentIndexController.close();
    await _errorController.close();
  }
}

ContentItem _shabad(
  String id, {
  String artist = 'Bhai Harjinder Singh Ji',
  bool enabled = true,
  String? audioUrl,
  int order = 1,
}) {
  return ContentItem(
    id: id,
    type: ContentType.shabad,
    titles: LocalizedTitles(en: 'Title $id', pa: 'ਸਿਰਲੇਖ $id', hi: ''),
    enabled: enabled,
    audioUrl: audioUrl ?? 'https://example.com/$id.mp3',
    artist: artist,
    categoryId: 'shabads',
    displayOrder: order,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakePlaylistAudioPlayer fakePlayer;
  late AudioPlaybackService playbackService;
  late MiniPlayerController miniCtrl;
  late KirtanQueueController queueCtrl;
  late _SwitchableConnectivity net;

  Future<void> setUpApp() async {
    Get.testMode = true;
    Get.reset();
    SharedPreferences.setMockInitialValues({'language': 'en'});
    await SharedPrefsService.resetForTest();

    fakePlayer = FakePlaylistAudioPlayer();
    net = _SwitchableConnectivity();
    Get.put<ConnectivityService>(net, permanent: true);
    Get.put<AudioPlayer>(fakePlayer, permanent: true);
    Get.put<FontSizeController>(FontSizeController(), permanent: true);
    Get.put<LanguageController>(LanguageController(), permanent: true);
    playbackService = Get.put(AudioPlaybackService(), permanent: true);
    miniCtrl = Get.put(MiniPlayerController(), permanent: true);
    queueCtrl = Get.put(KirtanQueueController(random: Random(42)), permanent: true);
  }

  setUp(setUpApp);

  tearDown(() async {
    await fakePlayer.closeStreams();
    Get.reset();
  });

  Future<void> startQueue(List<ContentItem> items, ContentItem current) async {
    queueCtrl.prepareQueue(items, currentItem: current);
    final navArgs = HomeController.buildOnlineAudioNavArgs(
      item: current,
      lang: 'en',
      autoPlay: true,
    );
    miniCtrl.setCurrentPrayer(
      title: navArgs.title,
      hasAudio: true,
      navArgs: navArgs,
    );
    miniCtrl.expand();
    await queueCtrl.loadCurrentQueue(
      fallbackItem: current,
      fallbackUrl: current.resolvedAudioUrl,
      fallbackTitle: navArgs.title,
      fallbackArtist: current.artist ?? '',
      autoPlay: true,
    );
  }

  test('1. tapping a shabad keeps screen order starting at it and earlier tracks are reachable via Previous', () async {
    final items = [_shabad('a'), _shabad('b'), _shabad('c'), _shabad('d')];
    await startQueue(items, items[2]);

    expect(fakePlayer.playlistKeys, ['a', 'b', 'c', 'd']);
    expect(queueCtrl.currentItem?.id, 'c');
    expect(queueCtrl.hasPrevious.value, isTrue);
    expect(queueCtrl.hasNext.value, isTrue);
    expect(fakePlayer.stopCalls, 0);

    await queueCtrl.previous();
    await Future<void>.delayed(Duration.zero);
    expect(queueCtrl.currentItem?.id, 'b');
    expect(playbackService.isLoadedFor('b'), isTrue);
  });

  test('2. ends with auto-play on: next plays automatically without stopping', () async {
    final items = [_shabad('a'), _shabad('b'), _shabad('c')];
    await startQueue(items, items[0]);
    fakePlayer.emitPosition(const Duration(seconds: 2));
    await Future<void>.delayed(Duration.zero);

    expect(miniCtrl.hasPlayedEnough.value, isTrue);
    expect(miniCtrl.isActive.value, isTrue);
    expect(miniCtrl.isExpanded.value, isTrue);

    final stopBefore = fakePlayer.stopCalls;
    fakePlayer.simulateTrackEnded();
    await Future<void>.delayed(Duration.zero);

    expect(queueCtrl.currentItem?.id, 'b');
    expect(miniCtrl.navArgs?.contentItem?.id, 'b');
    expect(miniCtrl.prayerTitle.value, 'Title b');
    expect(miniCtrl.hasPlayedEnough.value, isTrue);
    expect(miniCtrl.isActive.value, isTrue);
    expect(miniCtrl.isExpanded.value, isTrue);
    expect(playbackService.isLoadedFor('b'), isTrue);
    expect(fakePlayer.stopCalls, stopBefore);
  });

  test('3. ends with auto-play off: stops natively, Next still works, turning on adds upcoming without interruption', () async {
    final items = [_shabad('a'), _shabad('b'), _shabad('c')];
    await queueCtrl.setAutoPlay(false);
    await startQueue(items, items[0]);

    // Nothing upcoming in native playlist.
    expect(fakePlayer.playlistKeys, ['a']);
    expect(queueCtrl.hasNext.value, isTrue);

    fakePlayer.simulateTrackEnded();
    await Future<void>.delayed(Duration.zero);
    expect(playbackService.isPlaying.value, isFalse);
    expect(playbackService.isCompleted.value, isTrue);
    expect(queueCtrl.currentItem?.id, 'a');

    // Next still works even though native playlist had no upcoming items.
    await queueCtrl.next();
    await Future<void>.delayed(Duration.zero);
    expect(queueCtrl.currentItem?.id, 'b');
    expect(playbackService.isPlaying.value, isTrue);
    // Still nothing upcoming after b while auto-play is off.
    expect(fakePlayer.playlistKeys, ['a', 'b']);

    // Turning auto-play ON while playing adds upcoming without stopping audio.
    final stopBefore = fakePlayer.stopCalls;
    await queueCtrl.setAutoPlay(true);
    expect(fakePlayer.playlistKeys, ['a', 'b', 'c']);
    expect(fakePlayer.stopCalls, stopBefore);
    expect(playbackService.isPlaying.value, isTrue);
  });

  test('4. last shabad ends: stops with no loop; play() restarts current track', () async {
    final items = [_shabad('a'), _shabad('b')];
    await startQueue(items, items[1]);
    expect(queueCtrl.hasNext.value, isFalse);

    fakePlayer.simulateTrackEnded();
    await Future<void>.delayed(Duration.zero);
    expect(playbackService.isPlaying.value, isFalse);
    expect(playbackService.isCompleted.value, isTrue);
    expect(queueCtrl.currentItem?.id, 'b');

    await playbackService.play();
    expect(fakePlayer.seekPositions.last, Duration.zero);
    expect(queueCtrl.currentItem?.id, 'b');
  });

  test('5. Previous: after 3s restarts current; before 3s goes back; on first restarts', () async {
    final items = [_shabad('a'), _shabad('b'), _shabad('c')];
    await startQueue(items, items[1]);

    // After 3 seconds: restart current.
    fakePlayer.emitPosition(const Duration(seconds: 4));
    await Future<void>.delayed(Duration.zero);
    await queueCtrl.previous();
    expect(queueCtrl.currentItem?.id, 'b');
    expect(fakePlayer.seekPositions.last, Duration.zero);

    // Before 3 seconds: go back one.
    fakePlayer.emitPosition(const Duration(seconds: 2));
    await Future<void>.delayed(Duration.zero);
    await queueCtrl.previous();
    await Future<void>.delayed(Duration.zero);
    expect(queueCtrl.currentItem?.id, 'a');

    // On first track: restart even before 3 seconds.
    fakePlayer.emitPosition(const Duration(seconds: 1));
    await Future<void>.delayed(Duration.zero);
    await queueCtrl.previous();
    expect(queueCtrl.currentItem?.id, 'a');
    expect(fakePlayer.seekPositions.last, Duration.zero);
  });

  test('6 & 7. Shuffle mixes only upcoming uninterrupted with no loss/dup; turning off restores list order', () async {
    final items = [
      _shabad('1'),
      _shabad('2'),
      _shabad('3'),
      _shabad('4'),
      _shabad('5'),
      _shabad('6'),
    ];
    await startQueue(items, items[1]); // current = '2'
    final stopBefore = fakePlayer.stopCalls;

    await queueCtrl.setShuffle(true);
    final shuffled = fakePlayer.playlistKeys;
    expect(fakePlayer.stopCalls, stopBefore);
    expect(shuffled[0], '1'); // preceding untouched
    expect(shuffled[1], '2'); // current untouched
    expect(shuffled.sublist(2).toSet(), {'3', '4', '5', '6'});
    expect(shuffled.length, 6);
    expect(shuffled.sublist(2), isNot(equals(['3', '4', '5', '6'])));

    // Turning shuffle off restores upcoming to list order after current.
    await queueCtrl.setShuffle(false);
    expect(fakePlayer.playlistKeys, ['1', '2', '3', '4', '5', '6']);
    expect(queueCtrl.playOrder.map((e) => e.id).toList(),
        ['1', '2', '3', '4', '5', '6']);
  });

  test('8. failed shabads skip up to 2 consecutive failures, then show error', () async {
    final items = [_shabad('a'), _shabad('b'), _shabad('c'), _shabad('d')];
    fakePlayer.failTrackIds.addAll(['a', 'b', 'c']);
    await startQueue(items, items[0]);

    // Fails a (1), skips to b (fails, 2), skips to c (fails, hits max=2 -> error)
    expect(playbackService.errorTextKey.value, 'player.error_load');
    expect(fakePlayer.setAudioSourcesCalls, 3);

    // Mid-playback idle error on errorStream recovers via setAudioSources (not seek)
    // and skips up to 2 consecutive failures before stopping with error.
    fakePlayer.failTrackIds
      ..clear()
      ..addAll(['b', 'c']);
    await startQueue(items, items[0]);
    expect(playbackService.errorTextKey.value, isNull);
    fakePlayer.emitPosition(const Duration(seconds: 30));
    await Future<void>.delayed(Duration.zero);

    // Preload error for 'b' reported with playing track's index (0) ->
    // skips 'b' (1) and 'c' (2), lands on good 'd'.
    fakePlayer.emitError('HTTP 404', index: 0);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(queueCtrl.currentItem?.id, 'd');
    expect(playbackService.errorTextKey.value, isNull);
    expect(playbackService.isPlaying.value, isTrue);
  });

  test('9. opening a prayer or live stream clears the queue and hides shabad controls', () async {
    final items = [_shabad('a'), _shabad('b')];
    await startQueue(items, items[0]);
    expect(queueCtrl.playOrder, hasLength(2));

    await playbackService.loadAudio(
      audioPath: 'https://example.com/live.mp3',
      isLocalFile: false,
      title: 'Live',
      artworkUri: null,
      contentId: 'live-1',
      artist: 'SGPC',
      isLive: true,
    );
    expect(playbackService.isQueueActive, isFalse);
    expect(playbackService.currentQueueKey.value, isNull);
    expect(playbackService.hasNext.value, isFalse);
    expect(playbackService.hasPrevious.value, isFalse);

    miniCtrl.dismiss();
    expect(queueCtrl.playOrder, isEmpty);
  });

  test('10. shuffle and auto-play choices persist across restart', () async {
    await queueCtrl.setAutoPlay(false);
    await queueCtrl.setShuffle(true);

    expect(SharedPrefsService.getBool(KirtanQueueController.kAutoPlayKey), isFalse);
    expect(SharedPrefsService.getBool(KirtanQueueController.kShuffleKey), isTrue);

    await Get.delete<KirtanQueueController>(force: true);
    final restarted = Get.put(KirtanQueueController(random: Random(42)));
    expect(restarted.autoPlay.value, isFalse);
    expect(restarted.shuffle.value, isTrue);
  });

  test('rapid Next taps advance cleanly without skipping out of bounds', () async {
    fakePlayer.artificialSeekDelay = const Duration(milliseconds: 10);
    final items = [_shabad('a'), _shabad('b'), _shabad('c')];
    await startQueue(items, items[0]);

    await Future.wait([
      queueCtrl.next(),
      queueCtrl.next(),
      queueCtrl.next(),
      queueCtrl.next(),
    ]);
    await Future<void>.delayed(const Duration(milliseconds: 5));

    expect(queueCtrl.currentItem?.id, 'c');
    expect(queueCtrl.hasNext.value, isFalse);
  });

  test('tapping another shabad while one is loading lets only the latest win', () async {
    fakePlayer.artificialLoadDelay = const Duration(milliseconds: 25);
    final items = [_shabad('a'), _shabad('b'), _shabad('c')];
    queueCtrl.prepareQueue(items, currentItem: items[0]);

    final first = playbackService.loadQueue(
      items.map((e) => QueueTrack(key: e.id, url: e.resolvedAudioUrl, title: e.titles.en, artist: e.artist ?? '')).toList(),
      startIndex: 0,
    );
    final second = playbackService.loadQueue(
      items.map((e) => QueueTrack(key: e.id, url: e.resolvedAudioUrl, title: e.titles.en, artist: e.artist ?? '')).toList(),
      startIndex: 2,
    );

    final results = await Future.wait([first, second]);
    expect(results, [false, true]);
    expect(playbackService.currentContentKey, 'c');
    expect(playbackService.isLoadedFor('c'), isTrue);
    expect(playbackService.isLoadedFor('a'), isFalse);
  });

  test('toggling shuffle/auto-play right as a track changes does not corrupt upcoming tracks', () async {
    final items = [_shabad('a'), _shabad('b'), _shabad('c'), _shabad('d')];
    await startQueue(items, items[0]);

    fakePlayer.artificialRemoveDelay = const Duration(milliseconds: 20);
    final toggleFuture = queueCtrl.setAutoPlay(false);

    // Track changes while removeAudioSourceRange is in flight.
    fakePlayer.simulateAdvanceTo(1);
    await toggleFuture;
    await Future<void>.delayed(Duration.zero);

    expect(queueCtrl.currentItem?.id, 'b');
    expect(playbackService.isLoadedFor('b'), isTrue);
  });

  test('isLoadedFor(newKey) is already true when currentQueueKey notifies listeners', () async {
    final items = [_shabad('a'), _shabad('b')];
    await startQueue(items, items[0]);

    bool? loadedWhenNotified;
    final sub = playbackService.currentQueueKey.listen((key) {
      if (key == 'b') {
        loadedWhenNotified = playbackService.isLoadedFor('b');
      }
    });

    fakePlayer.simulateTrackEnded();
    await Future<void>.delayed(Duration.zero);
    await sub.cancel();

    expect(loadedWhenNotified, isTrue);
  });

  test('playback speed carries over between shabads', () async {
    final items = [_shabad('a'), _shabad('b')];
    await startQueue(items, items[0]);

    playbackService.changePlaybackSpeed(1.5);
    expect(playbackService.playbackSpeed.value, 1.5);

    fakePlayer.simulateTrackEnded();
    await Future<void>.delayed(Duration.zero);
    expect(playbackService.playbackSpeed.value, 1.5);
    expect(fakePlayer.speed, 1.5);
  });

  test('HomeController.filterPlayableShabadQueue filters invalid entries and always keeps tapped item', () {
    final tapped = _shabad('tap', audioUrl: 'https://example.com/tap.mp3');
    final valid = _shabad('ok', audioUrl: 'https://example.com/ok.mp3');
    final disabled = _shabad('off', enabled: false);
    final emptyUrl = _shabad('empty', audioUrl: '');
    final httpUrl = _shabad('http', audioUrl: 'http://example.com/x.mp3');
    const live = ContentItem(
      id: 'live',
      type: ContentType.audio_stream,
      titles: LocalizedTitles(en: 'Live', pa: 'ਲਾਈਵ', hi: ''),
      enabled: true,
      audioUrl: 'https://example.com/live.mp3',
    );

    final filtered = HomeController.filterPlayableShabadQueue(
      tapped,
      [valid, disabled, emptyUrl, httpUrl, live],
      requireHttps: true,
    );

    expect(filtered.map((e) => e.id).toList(), ['ok', 'tap']);
  });

  testWidgets('StreamPlayerPage shabad controls fit at 320px with large text, disable Next on last, and hide for live streams', (tester) async {
    final items = [_shabad('a'), _shabad('b')];
    await startQueue(items, items[1]); // last track -> Next disabled

    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.resolve(
          const ThemeConfig(themeId: 'sacred_radiance_dark', amoled: true),
        ),
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 740),
            textScaler: TextScaler.linear(2.0),
          ),
          child: StreamPlayerPage(
            title: 'Title b',
            audioUrl: 'https://example.com/b.mp3',
            artist: 'Bhai Harjinder Singh Ji',
            contentItem: items[1],
            isLive: false,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byIcon(Icons.skip_previous_rounded), findsOneWidget);
    expect(find.byIcon(Icons.skip_next_rounded), findsOneWidget);
    expect(find.byIcon(Icons.shuffle_rounded), findsOneWidget);
    expect(find.byIcon(Icons.playlist_play_rounded), findsOneWidget);
    final nextButton = tester.widget<IconButton>(
      find.ancestor(
        of: find.byIcon(Icons.skip_next_rounded),
        matching: find.byType(IconButton),
      ),
    );
    expect(nextButton.onPressed, isNull);
    final prevButton = tester.widget<IconButton>(
      find.ancestor(
        of: find.byIcon(Icons.skip_previous_rounded),
        matching: find.byType(IconButton),
      ),
    );
    expect(prevButton.onPressed, isNotNull);
    expect(tester.takeException(), isNull);

    // Live stream hides Previous, Next, Shuffle, and Auto-play.
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.resolve(
          const ThemeConfig(themeId: 'sacred_radiance_dark', amoled: true),
        ),
        home: const MediaQuery(
          data: MediaQueryData(size: Size(320, 740)),
          child: StreamPlayerPage(
            title: 'Live Kirtan',
            audioUrl: 'https://example.com/live.mp3',
            artist: 'SGPC',
            isLive: true,
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.byIcon(Icons.skip_previous_rounded), findsNothing);
    expect(find.byIcon(Icons.skip_next_rounded), findsNothing);
    expect(find.byIcon(Icons.shuffle_rounded), findsNothing);
    expect(find.byIcon(Icons.playlist_play_rounded), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 400.0]) {
    testWidgets('live stream: the lock stays clear of Pause at ${width.toInt()}px',
        (tester) async {
      tester.view.physicalSize = Size(width, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await setUpApp();
      await playbackService.loadAudio(
        audioPath: 'https://example.com/live.mp3',
        isLocalFile: false,
        title: 'Live Kirtan',
        artworkUri: null,
        contentId: 'https://example.com/live.mp3',
        isLive: true,
      );
      await playbackService.play();
      await tester.pumpWidget(MaterialApp(
        theme: AppTheme.resolve(
          const ThemeConfig(themeId: 'sacred_radiance_dark', amoled: true),
        ),
        home: const StreamPlayerPage(
          title: 'Live Kirtan',
          audioUrl: 'https://example.com/live.mp3',
          isLive: true,
        ),
      ));
      await tester.pump();

      final pause = find.byIcon(Icons.pause_rounded);
      final lock = find.byIcon(Icons.lock_open_rounded);
      final pauseRect = tester.getRect(
          find.ancestor(of: pause, matching: find.byType(Container)).first);
      final lockRect = tester.getRect(
          find.ancestor(of: lock, matching: find.byType(IconButton)));
      expect(pauseRect.overlaps(lockRect), isFalse);
      expect(pauseRect.center.dx, width / 2);
      expect(lockRect.left, lessThan(40));

      await tester.tapAt(pauseRect.center);
      await tester.pump();
      expect(fakePlayer.playing, isFalse);
      expect(miniCtrl.allowBackgroundPlay.value, isTrue);
    });
  }

  group('no internet is not a broken link', () {
    // Stop and reload: what iOS does. Android is in the next group.
    setUp(() => playbackService.keepsWaiting = false);

    final items = [
      _shabad('so'),
      _shabad('aukhi'),
      _shabad('t1'),
      _shabad('t2'),
    ];
    const at = Duration(minutes: 2);
    const offlineKey = 'offline.turn_on_internet';

    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 60));

    Future<void> start([int index = 0]) async {
      await startQueue(items, items[index]);
      playbackService.reconnectDelay = const Duration(milliseconds: 10);
      await settle();
    }

    void goOffline() {
      net.set(false);
      fakePlayer.failTrackIds.addAll(items.map((e) => e.id));
    }

    Future<void> reconnect() async {
      fakePlayer.failTrackIds.clear();
      net.set(true);
      await settle();
    }

    Future<void> dropAt(Duration position) async {
      fakePlayer.emitPosition(position);
      await Future<void>.delayed(Duration.zero);
      goOffline();
      fakePlayer.emitError('Source error');
      await settle();
    }

    void expectHeld(String id, Duration position) {
      expect(queueCtrl.currentItem?.id, id);
      expect(miniCtrl.prayerTitle.value, 'Title $id');
      expect(playbackService.errorTextKey.value, offlineKey);
      expect(playbackService.currentPosition.value, position);
      expect(playbackService.isBuffering.value, isFalse);
      expect(playbackService.isPlaying.value, isFalse);
    }

    void expectPlaying(String id, Duration position) {
      expect(queueCtrl.currentItem?.id, id);
      expect(playbackService.errorTextKey.value, isNull);
      expect(playbackService.isPlaying.value, isTrue);
      expect(playbackService.currentPosition.value, position);
    }

    test('an error offline stays on the shabad; reconnecting continues it once',
        () async {
      await start();
      final loads = fakePlayer.setAudioSourcesCalls;
      await dropAt(at);
      expectHeld('so', at);
      expect(fakePlayer.setAudioSourcesCalls, loads);

      await reconnect();
      expectPlaying('so', at);
      net.set(false);
      net.set(true);
      await settle();
      expect(fakePlayer.setAudioSourcesCalls, loads + 1);
    });

    test('Play while still offline holds again, then continues', () async {
      await start();
      await dropAt(at);
      await playbackService.play();
      await settle();
      expectHeld('so', at);
      await reconnect();
      expectPlaying('so', at);
    });

    test('reloading the held shabad keeps its position', () async {
      await start();
      await dropAt(at);
      fakePlayer.failTrackIds.clear();
      net.online = true;
      await queueCtrl.reloadCurrentTrack(
        fallbackItem: items[0],
        fallbackUrl: items[0].resolvedAudioUrl,
        fallbackTitle: items[0].titles.en,
        fallbackArtist: '',
        autoPlay: true,
      );
      await settle();
      expectPlaying('so', at);
    });

    test('a shabad that played to its end offline stops on the next at 0:00',
        () async {
      await start();
      await dropAt(const Duration(minutes: 4));
      expectHeld('aukhi', Duration.zero);
      await reconnect();
      expectPlaying('aukhi', Duration.zero);
    });

    test('Next and Previous offline move one shabad', () async {
      await start(1);
      await dropAt(at);
      await queueCtrl.next();
      await settle();
      expectHeld('t1', Duration.zero);
      await queueCtrl.previous();
      await settle();
      expectHeld('aukhi', Duration.zero);
    });

    test('Next that fails in the player offline moves one shabad', () async {
      await start();
      goOffline();
      unawaited(queueCtrl.next());
      await settle();
      expectHeld('aukhi', Duration.zero);
    });

    test('a shabad opened offline starts when the internet returns', () async {
      await start();
      goOffline();
      await startQueue(items, items[2]);
      await settle();
      expectHeld('t1', Duration.zero);
      await reconnect();
      expectPlaying('t1', Duration.zero);
    });

    Future<DateTime Function(Duration)> heldWithClock() async {
      await start();
      var time = DateTime(2026, 1, 1, 12);
      playbackService.now = () => time;
      await dropAt(at);
      return (passed) => time = time.add(passed);
    }

    test('a drop of 1 min 50 s continues by itself', () async {
      final wait = await heldWithClock();
      wait(const Duration(seconds: 110));
      await reconnect();
      expectPlaying('so', at);
    });

    test('after 2 min 10 s it stays held until Play', () async {
      final wait = await heldWithClock();
      wait(const Duration(seconds: 130));
      await reconnect();
      expectHeld('so', at);
      await playbackService.play();
      await settle();
      expectPlaying('so', at);
    });

    test('after 2 min 10 s Retry still continues from the position', () async {
      final wait = await heldWithClock();
      wait(const Duration(seconds: 130));
      await reconnect();
      await queueCtrl.reloadCurrentTrack(
        fallbackItem: items[0],
        fallbackUrl: items[0].resolvedAudioUrl,
        fallbackTitle: items[0].titles.en,
        fallbackArtist: '',
        autoPlay: true,
      );
      await settle();
      expectPlaying('so', at);
    });

    test('a failed resume does not restart the 2 minutes', () async {
      final wait = await heldWithClock();
      wait(const Duration(seconds: 100));
      net.set(true); // Back, but the link still fails and the net drops again.
      net.online = false;
      await settle();
      await playbackService.play();
      await settle();
      expectHeld('so', at);
      wait(const Duration(seconds: 30));
      await reconnect();
      expectHeld('so', at);
    });

    test('a failed attempt is tried again, and never skips', () async {
      await start();
      playbackService.retryDelay = const Duration(milliseconds: 10);
      await dropAt(at);
      net.set(true); // Reported online, but the address does not resolve yet.
      await settle();
      expect(queueCtrl.currentItem?.id, 'so');
      final loads = fakePlayer.setAudioSourcesCalls;
      await settle();
      expect(fakePlayer.setAudioSourcesCalls, greaterThan(loads));
      expect(queueCtrl.currentItem?.id, 'so');
      fakePlayer.failTrackIds.clear();
      await settle();
      expectPlaying('so', at);
    });

    test('the attempts end with the 2 minutes', () async {
      await start();
      var time = DateTime(2026, 1, 1, 12);
      playbackService.now = () => time;
      playbackService.retryDelay = const Duration(milliseconds: 10);
      await dropAt(at);
      net.set(true);
      await settle();
      time = time.add(const Duration(seconds: 121));
      await settle();
      final loads = fakePlayer.setAudioSourcesCalls;
      await settle();
      expect(fakePlayer.setAudioSourcesCalls, loads);
      expect(playbackService.isWaitingToResume.value, isFalse);
      expect(queueCtrl.currentItem?.id, 'so');
      expect(playbackService.currentPosition.value, at);
    });

    test('Pause while held cancels the restart, Play wants it again', () async {
      await start();
      await dropAt(at);
      expect(playbackService.isWaitingToResume.value, isTrue);
      expect(miniCtrl.showsPause, isTrue);
      await playbackService.togglePlayback();
      expect(miniCtrl.showsPause, isFalse);
      final loads = fakePlayer.setAudioSourcesCalls;
      await reconnect();
      expect(fakePlayer.setAudioSourcesCalls, loads);
      expect(fakePlayer.playing, isFalse);
      await playbackService.togglePlayback();
      await settle();
      expectPlaying('so', at);
    });

    testWidgets('Next onto a server that never answers skips after 30 s',
        (tester) async {
      await setUpApp();
      await startQueue(items, items[0]);
      fakePlayer.hangTrackIds.add('aukhi');
      unawaited(queueCtrl.next());
      for (var i = 0; i < 25; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(queueCtrl.currentItem?.id, 'aukhi');
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(queueCtrl.currentItem?.id, 't1');
      expect(playbackService.errorTextKey.value, isNull);
      expect(fakePlayer.playing, isTrue);
    });

    testWidgets('a natural end onto a server that never answers skips',
        (tester) async {
      await setUpApp();
      await startQueue(items, items[0]);
      fakePlayer.hangTrackIds.add('aukhi');
      fakePlayer.simulateAdvanceTo(1);
      fakePlayer.emitProcessingState(ProcessingState.buffering);
      for (var i = 0; i < 35; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(queueCtrl.currentItem?.id, 't1');
      expect(playbackService.errorTextKey.value, isNull);
    });

    testWidgets('Previous onto a server that never answers skips backwards',
        (tester) async {
      await setUpApp();
      await startQueue(items, items[2]);
      fakePlayer.hangTrackIds.add('aukhi');
      unawaited(queueCtrl.previous());
      for (var i = 0; i < 35; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(queueCtrl.currentItem?.id, 'so');
      expect(playbackService.errorTextKey.value, isNull);
    });

    testWidgets('every quick Next and Previous counts with a late index',
        (tester) async {
      await setUpApp();
      final many = [for (var i = 0; i < 7; i++) _shabad('s$i')];
      await startQueue(many, many[0]);
      fakePlayer.indexLag = const Duration(milliseconds: 50);
      for (var i = 0; i < 4; i++) {
        unawaited(queueCtrl.next());
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pump(const Duration(seconds: 1));
      expect(queueCtrl.currentItem?.id, 's4');
      for (var i = 0; i < 3; i++) {
        unawaited(queueCtrl.previous());
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pump(const Duration(seconds: 1));
      expect(queueCtrl.currentItem?.id, 's1');
    });

    test('no restart after a pause', () async {
      await start();
      await dropAt(at);
      await playbackService.pause();
      final loads = fakePlayer.setAudioSourcesCalls;
      await reconnect();
      expect(fakePlayer.setAudioSourcesCalls, loads);
      expect(fakePlayer.playing, isFalse);
      await playbackService.play();
      await settle();
      expectPlaying('so', at);
    });

    test('no restart after opening something else', () async {
      await start();
      await dropAt(at);
      await playbackService.loadAudio(
        audioPath: 'https://example.com/prayer.mp3',
        isLocalFile: false,
        title: 'Japji',
        artworkUri: null,
      );
      final loads = fakePlayer.setAudioSourcesCalls;
      final plays = fakePlayer.playCalls;
      await reconnect();
      expect(fakePlayer.setAudioSourcesCalls, loads);
      expect(fakePlayer.playCalls, plays);
    });

    test('locking with background play off cancels the restart', () async {
      await start();
      await dropAt(at);
      miniCtrl.allowBackgroundPlay.value = false;
      miniCtrl.didChangeAppLifecycleState(AppLifecycleState.paused);
      await reconnect();
      expect(fakePlayer.playing, isFalse);
    });

    test('a drop just after a skip began goes back to where it started',
        () async {
      await start();
      fakePlayer.emitPosition(at);
      await Future<void>.delayed(Duration.zero);
      fakePlayer.artificialLoadDelay = const Duration(milliseconds: 30);
      fakePlayer.emitError('Source error');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      goOffline();
      await settle();
      expectHeld('so', at);
    });

    test('a failed connectivity check is not offline: a broken link skips',
        () async {
      await start();
      net.throws = true;
      fakePlayer.failTrackIds.add('aukhi');
      fakePlayer.emitPosition(at);
      await Future<void>.delayed(Duration.zero);
      fakePlayer.emitError('Source error');
      await settle();
      expect(queueCtrl.currentItem?.id, 't1');
      expect(playbackService.errorTextKey.value, isNull);
    });

    testWidgets('a stall at the end offline stops on the next, no further',
        (tester) async {
      await setUpApp();
      await startQueue(items, items[0]);
      fakePlayer.emitPosition(const Duration(minutes: 4));
      goOffline();
      fakePlayer.emitProcessingState(ProcessingState.buffering);
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expectHeld('aukhi', Duration.zero);
      await playbackService.pause();
    });

    testWidgets('the screen Retry and Play continue from the held position',
        (tester) async {
      await setUpApp();
      await startQueue(items, items[0]);
      fakePlayer.emitPosition(at);
      await tester.pump();
      goOffline();
      fakePlayer.emitError('Source error');
      await tester.pump();
      for (final target in [Icons.refresh_rounded, Icons.play_arrow_rounded]) {
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.resolve(
            const ThemeConfig(themeId: 'sacred_radiance_dark', amoled: true),
          ),
          home: StreamPlayerPage(
            title: 'Title so',
            audioUrl: items[0].resolvedAudioUrl,
            contentItem: items[0],
          ),
        ));
        await tester.pump();
        fakePlayer.failTrackIds.clear();
        net.online = true;
        // Held and still wanted, the button offers Pause; that gives Play.
        if (target == Icons.play_arrow_rounded) {
          await tester.tap(find.byIcon(Icons.pause_rounded));
          await tester.pump();
          expectHeld('so', at);
        }
        await tester.ensureVisible(find.byIcon(target));
        await tester.tap(find.byIcon(target));
        await tester.pump();
        expectPlaying('so', at);
        goOffline();
        fakePlayer.emitError('Source error');
        await tester.pump();
        expectHeld('so', at);
      }
      await playbackService.pause();
    });
  });

  for (final lang in ['en', 'pa']) {
    for (final size in const [Size(320, 640), Size(360, 740)]) {
      testWidgets(
          'Retry is fully visible at ${size.width.toInt()}x${size.height.toInt()} in $lang',
          (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        await setUpApp();
        Get.find<LanguageController>().currentLang.value = lang;
        LocalizationService.debugLanguage = lang;
        addTearDown(() => LocalizationService.debugLanguage = 'en');
        final item = _shabad('so');
        await startQueue([item], item);
        playbackService.errorTextKey.value = 'offline.turn_on_internet';

        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.resolve(
            const ThemeConfig(themeId: 'sacred_radiance_dark', amoled: true),
          ),
          home: StreamPlayerPage(
            title: 'So Satgur Pyara Mere Naal Hai',
            gurmukhiTitle: 'ਸੋ ਸਤਿਗੁਰੁ ਪਿਆਰਾ ਮੇਰੈ ਨਾਲਿ ਹੈ',
            artist: 'Bhai Harjinder Singh Ji (Sri Nagar Wale)',
            audioUrl: item.resolvedAudioUrl,
            contentItem: item,
          ),
        ));
        await tester.pump();

        final retry = find.ancestor(
            of: find.byIcon(Icons.refresh_rounded),
            matching: find.byWidgetPredicate((w) => w is TextButton));
        expect(retry.hitTestable(), findsOneWidget);
        expect(tester.getRect(retry).bottom,
            lessThanOrEqualTo(tester.getRect(find.byType(Slider)).top));
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final lang in ['en', 'pa']) {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('the player fits 320x569 at text $scale in $lang',
          (tester) async {
        tester.view.physicalSize = const Size(320, 569);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        await setUpApp();
        Get.find<LanguageController>().currentLang.value = lang;
        LocalizationService.debugLanguage = lang;
        addTearDown(() => LocalizationService.debugLanguage = 'en');
        final item = _shabad('so');
        await startQueue([item], item);
        playbackService.errorTextKey.value = 'offline.turn_on_internet';

        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.resolve(
            const ThemeConfig(themeId: 'sacred_radiance_dark', amoled: true),
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: StreamPlayerPage(
            title: 'So Satgur Pyara Mere Naal Hai',
            gurmukhiTitle: 'ਸੋ ਸਤਿਗੁਰੁ ਪਿਆਰਾ ਮੇਰੈ ਨਾਲਿ ਹੈ',
            artist: 'Bhai Harjinder Singh Ji (Sri Nagar Wale)',
            audioUrl: item.resolvedAudioUrl,
            contentItem: item,
          ),
        ));
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(find.text('So Satgur Pyara Mere Naal Hai'), findsOneWidget);
        for (final icon in [
          Icons.refresh_rounded,
          Icons.pause_rounded,
          Icons.play_arrow_rounded,
        ]) {
          final found = find.byIcon(icon);
          if (found.evaluate().isEmpty) continue;
          await tester.ensureVisible(found);
          await tester.pump();
          expect(found.hitTestable(), findsOneWidget);
        }
        expect(find.text('1.0x').evaluate(), isNotEmpty);
        await tester.ensureVisible(find.text('1.0x'));
        await tester.pump();
        expect(find.text('1.0x').hitTestable(), findsOneWidget);
      });
    }

    testWidgets('the mini player fits large text in $lang', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await setUpApp();
      LocalizationService.debugLanguage = lang;
      addTearDown(() => LocalizationService.debugLanguage = 'en');
      final item = _shabad('so');
      await startQueue([item], item);
      miniCtrl.isActive.value = true;
      for (final scale in [1.35, 2.0, 3.1]) {
        await tester.pumpWidget(MaterialApp(
          theme: AppTheme.resolve(
            const ThemeConfig(themeId: 'sacred_radiance_dark', amoled: true),
          ),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: const Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: MiniPlayerBar(),
            ),
          ),
        ));
        await tester.pump();
        expect(tester.takeException(), isNull, reason: 'scale $scale');
      }
    });
  }

  testWidgets('Shuffle and Auto-play are announced as enabled', (tester) async {
    await setUpApp();
    final item = _shabad('so');
    await startQueue([item], item);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.resolve(
        const ThemeConfig(themeId: 'sacred_radiance_dark', amoled: true),
      ),
      home: StreamPlayerPage(
        title: 'Title so',
        audioUrl: item.resolvedAudioUrl,
        contentItem: item,
      ),
    ));
    await tester.pump();
    for (final icon in [Icons.shuffle_rounded, Icons.playlist_play_rounded]) {
      final chip = tester.widget<Semantics>(find
          .ancestor(
            of: find.byIcon(icon),
            matching: find.byWidgetPredicate(
                (w) => w is Semantics && w.properties.toggled != null),
          )
          .first);
      expect(chip.properties.enabled, isTrue);
    }
  });

  group('Android keeps the player waiting offline', () {
    final items = [_shabad('so'), _shabad('aukhi'), _shabad('t1')];
    const at = Duration(minutes: 2);
    const offlineKey = 'offline.turn_on_internet';
    // The watch runs once a second.
    Future<void> tick() =>
        Future<void>.delayed(const Duration(milliseconds: 1200));

    Future<void> drop([Duration position = at]) async {
      await startQueue(items, items[0]);
      await playbackService.play();
      playbackService.keepsWaiting = true;
      fakePlayer.emitPosition(position);
      await Future<void>.delayed(Duration.zero);
      net.set(false);
      fakePlayer.emitProcessingState(ProcessingState.buffering);
      await tick();
    }

    Future<void> ready() async {
      net.set(true);
      fakePlayer.emitProcessingState(ProcessingState.ready);
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }

    test('running out of audio waits without stop() and then continues',
        () async {
      final stops = fakePlayer.stopCalls;
      await drop();
      final loads = fakePlayer.setAudioSourcesCalls;
      expect(playbackService.isWaitingForNetwork, isTrue);
      expect(playbackService.errorTextKey.value, offlineKey);
      expect(playbackService.isBuffering.value, isFalse);
      expect(playbackService.isPlaying.value, isTrue);
      expect(playbackService.currentPosition.value, at);
      expect(fakePlayer.stopCalls, stops);

      await ready();
      expect(playbackService.isWaitingForNetwork, isFalse);
      expect(playbackService.errorTextKey.value, isNull);
      expect(fakePlayer.setAudioSourcesCalls, loads);
      expect(queueCtrl.currentItem?.id, 'so');
    });

    test('nothing playing in 2 minutes releases the player, Play resumes',
        () async {
      await drop();
      final stops = fakePlayer.stopCalls;
      playbackService.now =
          () => DateTime.now().add(const Duration(minutes: 3));
      await tick();
      expect(fakePlayer.stopCalls, stops + 1);
      expect(playbackService.isWaitingForNetwork, isTrue);
      expect(playbackService.isResumePending, isFalse);
      expect(playbackService.currentPosition.value, at);

      net.set(true);
      await playbackService.play();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(playbackService.errorTextKey.value, isNull);
      expect(playbackService.currentPosition.value, at);
      expect(playbackService.isPlaying.value, isTrue);
      await playbackService.pause();
    });

    test('Pause while waiting stays paused; Play wants it again', () async {
      await drop();
      await playbackService.togglePlayback();
      expect(fakePlayer.playing, isFalse);
      expect(playbackService.isResumePending, isFalse);
      await playbackService.togglePlayback();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      // The fake's play() reports ready; real ExoPlayer stays buffering.
      expect(fakePlayer.playing, isTrue);
      fakePlayer.emitProcessingState(ProcessingState.buffering);
      await tick();
      await playbackService.pause();
      final plays = fakePlayer.playCalls;
      await ready();
      expect(fakePlayer.playing, isFalse);
      expect(fakePlayer.playCalls, plays);
    });

    test('Next while waiting moves one shabad by seek and waits there',
        () async {
      await drop();
      final stops = fakePlayer.stopCalls;
      final loads = fakePlayer.setAudioSourcesCalls;
      fakePlayer.emitProcessingState(ProcessingState.buffering);
      await playbackService.next();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(queueCtrl.currentItem?.id, 'aukhi');
      expect(playbackService.errorTextKey.value, offlineKey);
      expect(fakePlayer.stopCalls, stops);
      expect(fakePlayer.setAudioSourcesCalls, loads);
      await playbackService.previous();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(queueCtrl.currentItem?.id, 'so');
      await ready();
    });

    test('a drop at a natural end waits on the next shabad at 0:00', () async {
      await drop(const Duration(minutes: 4));
      expect(fakePlayer.currentIndex, 1);
      expect(queueCtrl.currentItem?.id, 'aukhi');
      expect(playbackService.currentPosition.value, Duration.zero);
      expect(playbackService.errorTextKey.value, offlineKey);
      await ready();
    });

    test('only queue shabads opt in; prayers and live do not', () async {
      await startQueue(items, items[0]);
      expect(
          fakePlayer.playlist
              .every((s) => (s as ProgressiveAudioSource).retryOnNetworkError),
          isTrue);
      for (final live in [false, true]) {
        await playbackService.loadAudio(
          audioPath: 'https://example.com/a.mp3',
          isLocalFile: false,
          title: 'A',
          artworkUri: null,
          isLive: live,
        );
        final source = fakePlayer.playlist.single as ProgressiveAudioSource;
        expect(source.retryOnNetworkError, isFalse);
      }
    });
  });

  group('architect review fixes', () {
    test('1. loadQueue ignores errorStream and stale index events emitted during setAudioSources', () async {
      final items = [_shabad('a'), _shabad('b'), _shabad('c'), _shabad('d')];
      final emittedKeys = <String?>[];
      final sub = playbackService.currentQueueKey.listen(emittedKeys.add);

      fakePlayer.emitStaleIndexDuringLoad = true;
      fakePlayer.emitErrorDuringFailedLoad = true;
      fakePlayer.failTrackIds.add('b');

      // Start at 'b' (fails once, must skip ONLY to 'c' — never double-skip to 'd').
      await startQueue(items, items[1]);
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      expect(fakePlayer.seekToNextCalls, 0);
      expect(queueCtrl.currentItem?.id, 'c');
      expect(playbackService.currentContentKey, 'c');
      expect(emittedKeys, isNot(contains('a')));
      expect(emittedKeys.last, 'c');
      expect(playbackService.errorTextKey.value, isNull);
    });

    test('2a. toggle during track change reconciles native upcoming list to the new track', () async {
      final items = [_shabad('a'), _shabad('b'), _shabad('c'), _shabad('d')];
      await startQueue(items, items[0]);

      fakePlayer.artificialRemoveDelay = const Duration(milliseconds: 20);
      final toggleFuture = queueCtrl.setAutoPlay(false);

      // Track advances from 'a' to 'b' while removeAudioSourceRange is in flight.
      fakePlayer.simulateAdvanceTo(1);
      await toggleFuture;
      await Future<void>.delayed(Duration.zero);

      expect(queueCtrl.currentItem?.id, 'b');
      expect(queueCtrl.autoPlay.value, isFalse);
      // Reconciled against 'b': nothing upcoming in the native playlist!
      expect(fakePlayer.playlistKeys, ['a', 'b']);
    });

    test('2b. superseded toggle recovers even when the first toggle abandons add after remove', () async {
      final items = [_shabad('a'), _shabad('b'), _shabad('c'), _shabad('d')];
      await startQueue(items, items[0]);

      fakePlayer.artificialRemoveDelay = const Duration(milliseconds: 20);
      final firstToggle = queueCtrl.setShuffle(true);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      final secondToggle = queueCtrl.setShuffle(false);

      await Future.wait([firstToggle, secondToggle]);

      expect(queueCtrl.shuffle.value, isFalse);
      expect(fakePlayer.playlistKeys, ['a', 'b', 'c', 'd']);
      expect(queueCtrl.playOrder.map((e) => e.id).toList(),
          ['a', 'b', 'c', 'd']);
    });

    test('3. toggling auto-play/shuffle while completed never starts playback; Next plays next, Play restarts current', () async {
      final items = [_shabad('a'), _shabad('b'), _shabad('c')];
      await queueCtrl.setAutoPlay(false);
      await startQueue(items, items[0]);

      fakePlayer.simulateAndroidAutoAdvanceOnCompletedAdd = true;
      fakePlayer.simulateTrackEnded();
      await Future<void>.delayed(Duration.zero);
      expect(playbackService.isCompleted.value, isTrue);
      expect(playbackService.isPlaying.value, isFalse);
      expect(fakePlayer.playlistKeys, ['a']);

      // Toggle auto-play ON and shuffle ON while completed: must rest at 0:00
      // (ready + paused) and never auto-advance or start playback.
      final playCallsBefore = fakePlayer.playCalls;
      await queueCtrl.setAutoPlay(true);
      await queueCtrl.setShuffle(true);
      await Future<void>.delayed(Duration.zero);
      expect(fakePlayer.autoAdvanceCount, 0);
      expect(fakePlayer.playCalls, playCallsBefore);
      expect(queueCtrl.currentItem?.id, 'a');
      expect(playbackService.isPlaying.value, isFalse);
      expect(fakePlayer.playlistKeys.length, 3);
      expect(fakePlayer.playlistKeys.sublist(1).toSet(), {'b', 'c'});

      // Play restarts current track at 0:00.
      await playbackService.play();
      await Future<void>.delayed(Duration.zero);
      expect(queueCtrl.currentItem?.id, 'a');
      expect(fakePlayer.seekPositions.last, Duration.zero);
      expect(playbackService.isPlaying.value, isTrue);

      // Complete again with auto-play off, toggle ON, then tap Next -> plays next shabad.
      await queueCtrl.setShuffle(false);
      await queueCtrl.setAutoPlay(false);
      fakePlayer.simulateTrackEnded();
      await Future<void>.delayed(Duration.zero);
      expect(playbackService.isCompleted.value, isTrue);

      await queueCtrl.setAutoPlay(true);
      await Future<void>.delayed(Duration.zero);
      expect(fakePlayer.autoAdvanceCount, 0);
      expect(playbackService.isPlaying.value, isFalse);

      await queueCtrl.next();
      await Future<void>.delayed(Duration.zero);
      expect(queueCtrl.currentItem?.id, 'b');
      expect(playbackService.isPlaying.value, isTrue);
      expect(fakePlayer.playlistKeys, ['a', 'b', 'c']);
    });

    test('4. re-tapping already-loaded shabad resumes if paused, restarts if completed, and updates upcoming list without stopping', () async {
      final connectivity = Get.put<ConnectivityService>(_FakeConnectivityService());
      Get.put<AnalyticsService>(_FakeAnalyticsService());
      final homeCtrl = Get.put(
        HomeController(
          firebaseContentService: _FakeFirebaseContentService(),
          firebaseCategoryService: _FakeFirebaseCategoryService(),
          localContentService: LocalContentService(SharedPrefsService.instance),
          syncService: _FakeTranscriptSyncService(),
          appInfoController: _FakeAppInfoController(),
        ),
      );
      expect(connectivity.isConnected, isTrue);

      final items = [_shabad('a'), _shabad('b'), _shabad('c'), _shabad('d')];
      await startQueue(items, items[1]); // playing 'b' from [a, b, c, d]
      expect(fakePlayer.playlistKeys, ['a', 'b', 'c', 'd']);

      // Case A: playing from a different list -> updates upcoming without stopping audio.
      final stopBefore = fakePlayer.stopCalls;
      homeCtrl.onContentTap(items[1], queue: [items[1], items[3]]);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(fakePlayer.stopCalls, stopBefore);
      expect(playbackService.isPlaying.value, isTrue);
      expect(fakePlayer.playlistKeys, ['a', 'b', 'd']);

      // Case B: paused -> tapping resumes playback.
      await playbackService.pause();
      expect(playbackService.isPlaying.value, isFalse);
      homeCtrl.onContentTap(items[1], queue: [items[1], items[3]]);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(playbackService.isPlaying.value, isTrue);
      expect(fakePlayer.stopCalls, stopBefore);

      // Case C: completed -> tapping restarts from 0:00 and plays.
      await queueCtrl.setAutoPlay(false);
      fakePlayer.simulateTrackEnded();
      await Future<void>.delayed(Duration.zero);
      expect(playbackService.isCompleted.value, isTrue);
      homeCtrl.onContentTap(items[1], queue: [items[1], items[2]]);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(fakePlayer.seekPositions.last, Duration.zero);
      expect(playbackService.isPlaying.value, isTrue);
      expect(playbackService.isCompleted.value, isFalse);
    });
  });

  group('emulator bug fixes (native events)', () {
    test('B1: auto-play off -> ends -> notification Play -> auto-play on -> advances and notification Next works', () async {
      final items = [_shabad('a'), _shabad('b'), _shabad('c')];
      await queueCtrl.setAutoPlay(false);
      await startQueue(items, items[0]);
      expect(fakePlayer.playlistKeys, ['a']);

      fakePlayer.simulateNativeCompleted(keepPlayingFlag: true);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(fakePlayer.processingState, ProcessingState.ready);
      expect(fakePlayer.playing, isFalse);

      // Notification Play replays 'a' directly (no controller calls).
      await fakePlayer.simulateNotificationPlay();
      fakePlayer.emitPosition(const Duration(seconds: 1));
      await Future<void>.delayed(Duration.zero);
      expect(playbackService.isCompleted.value, isFalse);
      expect(playbackService.isPlaying.value, isTrue);

      // Now turn Auto-play ON: upcoming tracks must be in the native playlist immediately.
      await queueCtrl.setAutoPlay(true);
      await Future<void>.delayed(Duration.zero);
      expect(fakePlayer.playlistKeys, ['a', 'b', 'c']);

      // Notification Next advances to 'b'.
      await fakePlayer.simulateNotificationNext();
      await Future<void>.delayed(Duration.zero);
      expect(queueCtrl.currentItem?.id, 'b');

      // Seeking to end advances natively to 'c'.
      fakePlayer.simulateTrackEnded();
      await Future<void>.delayed(Duration.zero);
      expect(queueCtrl.currentItem?.id, 'c');
    });

    test('B2: auto-play off -> notification Previous prunes upcoming so track stops at end', () async {
      final items = [_shabad('a'), _shabad('b'), _shabad('c')];
      await queueCtrl.setAutoPlay(false);
      await startQueue(items, items[0]);

      // Advance to 'b' (native playlist now ['a', 'b']).
      await queueCtrl.next();
      await Future<void>.delayed(Duration.zero);
      expect(fakePlayer.playlistKeys, ['a', 'b']);

      // Notification/headset Previous directly on native player (bypasses controller).
      await fakePlayer.simulateNotificationPrevious();
      await Future<void>.delayed(const Duration(milliseconds: 5));

      expect(queueCtrl.currentItem?.id, 'a');
      // Invariant enforced by index event: nothing remains after 'a'.
      expect(fakePlayer.playlistKeys, ['a']);

      fakePlayer.simulateTrackEnded();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(queueCtrl.currentItem?.id, 'a');
      expect(fakePlayer.playing, isFalse);
    });

    test('B3: after non-first track ends, notification Play replays current track (not index 0)', () async {
      final items = [_shabad('a'), _shabad('b'), _shabad('c')];
      await queueCtrl.setAutoPlay(false);
      await startQueue(items, items[1]); // current = 'b' (index 1)
      expect(fakePlayer.playlistKeys, ['a', 'b']);

      fakePlayer.simulateNativeCompleted(keepPlayingFlag: true);
      await Future<void>.delayed(const Duration(milliseconds: 5));

      // Player rests ready + paused at index 1, so notification Play stays on 'b'.
      expect(fakePlayer.processingState, ProcessingState.ready);
      expect(fakePlayer.currentIndex, 1);
      await fakePlayer.simulateNotificationPlay();
      await Future<void>.delayed(Duration.zero);
      expect(queueCtrl.currentItem?.id, 'b');
      expect(fakePlayer.currentIndex, 1);
      expect(playbackService.isPlaying.value, isTrue);
    });

    test('B4: after track ends with native playing still true, service pauses & resets so UI shows Play and one tap replays', () async {
      final items = [_shabad('a')];
      await startQueue(items, items[0]);

      fakePlayer.simulateNativeCompleted(keepPlayingFlag: true);
      await Future<void>.delayed(const Duration(milliseconds: 5));

      // Rested ready + paused at 0:00 -> button shows Play (isPlaying == false).
      expect(playbackService.isPlaying.value, isFalse);
      expect(fakePlayer.processingState, ProcessingState.ready);
      expect(fakePlayer.seekPositions.last, Duration.zero);

      // Single tap on togglePlayback starts playing immediately.
      await playbackService.togglePlayback();
      await Future<void>.delayed(Duration.zero);
      expect(playbackService.isPlaying.value, isTrue);
      expect(playbackService.isCompleted.value, isFalse);
    });

    test('B6: switching app language refreshes queued notification titles without interrupting playback', () async {
      final items = [_shabad('a'), _shabad('b'), _shabad('c')];
      await startQueue(items, items[0]);
      final stopBefore = fakePlayer.stopCalls;
      expect(fakePlayer.playlistTitles, ['Title a', 'Title b', 'Title c']);

      final langCtrl = Get.find<LanguageController>();
      langCtrl.currentLang.value = 'pa';
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(fakePlayer.stopCalls, stopBefore);
      expect(playbackService.isPlaying.value, isTrue);
      expect(fakePlayer.playlistTitles.sublist(1), ['ਸਿਰਲੇਖ b', 'ਸਿਰਲੇਖ c']);
      expect(miniCtrl.prayerTitle.value, 'ਸਿਰਲੇਖ a');
    });

    test('prayer and live streams are NOT paused/rewound on completed', () async {
      await playbackService.loadAudio(
        audioPath: 'https://example.com/prayer.mp3',
        isLocalFile: false,
        title: 'Japji Sahib',
        artworkUri: null,
        contentId: 'japji',
        isLive: false,
      );
      final pauseBefore = fakePlayer.pauseCalls;
      final seeksBefore = fakePlayer.seekPositions.length;

      fakePlayer.simulateNativeCompleted(keepPlayingFlag: false);
      await Future<void>.delayed(const Duration(milliseconds: 5));

      expect(fakePlayer.pauseCalls, pauseBefore);
      expect(fakePlayer.seekPositions.length, seeksBefore);
      expect(fakePlayer.processingState, ProcessingState.completed);
    });

    test('isCompleted resets from native play, position move, and index change', () async {
      final items = [_shabad('a'), _shabad('b')];
      await queueCtrl.setAutoPlay(false);
      await startQueue(items, items[0]);

      fakePlayer.simulateNativeCompleted();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      expect(playbackService.isCompleted.value, isTrue);

      // Position move clears it (even from notification scrubber).
      fakePlayer.emitPosition(const Duration(seconds: 12));
      await Future<void>.delayed(Duration.zero);
      expect(playbackService.isCompleted.value, isFalse);
    });
  });

  group('B7 idle error recovery', () {
    test('drag near end with bad next skips via setAudioSources (not silent seek no-op) and plays good track', () async {
      final items = [_shabad('good0'), _shabad('bad1'), _shabad('good2')];
      await startQueue(items, items[0]);
      fakePlayer.failTrackIds.add('bad1');

      // Drag near end, then ExoPlayer reports 404 on preload (errIdx still 0, state -> idle).
      playbackService.seek(const Duration(minutes: 3, seconds: 59));
      fakePlayer.emitPosition(const Duration(minutes: 3, seconds: 59));
      await Future<void>.delayed(Duration.zero);
      final seekToNextBefore = fakePlayer.seekToNextCalls;
      final stopBefore = fakePlayer.stopCalls;

      fakePlayer.emitError('HTTP 404', index: 0);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(fakePlayer.seekToNextCalls, seekToNextBefore);
      expect(fakePlayer.stopCalls, stopBefore);
      expect(queueCtrl.currentItem?.id, 'good2');
      expect(playbackService.errorTextKey.value, isNull);
      expect(playbackService.isBuffering.value, isFalse);
      expect(playbackService.isPlaying.value, isTrue);
    });

    test('two bad tracks in a row then good skips both and plays good', () async {
      final items = [
        _shabad('good0'),
        _shabad('bad1'),
        _shabad('bad2'),
        _shabad('good3'),
      ];
      await startQueue(items, items[0]);
      fakePlayer.failTrackIds.addAll(['bad1', 'bad2']);
      fakePlayer.emitPosition(const Duration(minutes: 2));
      await Future<void>.delayed(Duration.zero);

      fakePlayer.emitError('HTTP 404', index: 0);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(queueCtrl.currentItem?.id, 'good3');
      expect(playbackService.errorTextKey.value, isNull);
      expect(playbackService.isBuffering.value, isFalse);
      expect(playbackService.isPlaying.value, isTrue);
    });

    test('three bad tracks in a row shows error, keeps Next enabled, and Retry & Next work while idle', () async {
      final items = [
        _shabad('good0'),
        _shabad('bad1'),
        _shabad('bad2'),
        _shabad('bad3'),
        _shabad('good4'),
      ];
      await startQueue(items, items[0]);
      fakePlayer.failTrackIds.addAll(['bad1', 'bad2', 'bad3']);
      fakePlayer.emitPosition(const Duration(minutes: 2));
      await Future<void>.delayed(Duration.zero);

      fakePlayer.emitError('HTTP 404', index: 0);
      await Future<void>.delayed(const Duration(milliseconds: 10));

      // Stopped on bad3 with error shown, not buffering, and Next STILL enabled!
      expect(queueCtrl.currentItem?.id, 'bad3');
      expect(playbackService.errorTextKey.value, 'player.error_load');
      expect(playbackService.isBuffering.value, isFalse);
      expect(queueCtrl.hasNext.value, isTrue);
      expect(playbackService.hasNext.value, isTrue);

      // Next works even though the native player is idle.
      await queueCtrl.next();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(queueCtrl.currentItem?.id, 'good4');
      expect(playbackService.errorTextKey.value, isNull);
      expect(playbackService.isPlaying.value, isTrue);

      // Trigger error again on bad3, fix it, and verify Retry reloads inside queue.
      fakePlayer.failTrackIds.remove('bad3');
      await startQueue(items, items[3]);
      expect(queueCtrl.currentItem?.id, 'bad3');
      expect(playbackService.errorTextKey.value, isNull);
      expect(playbackService.isPlaying.value, isTrue);

      // Direct Retry call when bad3 failed -> recovers once URL works.
      fakePlayer.failTrackIds.add('bad3');
      await queueCtrl.reloadCurrentTrack(
        fallbackItem: items[3],
        fallbackUrl: items[3].resolvedAudioUrl,
        fallbackTitle: items[3].titles.en,
        fallbackArtist: items[3].artist ?? '',
        autoPlay: true,
      );
      expect(queueCtrl.currentItem?.id, 'good4');
      expect(playbackService.errorTextKey.value, isNull);
    });

    test('newer load during idle recovery wins', () async {
      final items = [_shabad('good0'), _shabad('bad1'), _shabad('good2'), _shabad('target3')];
      await startQueue(items, items[0]);
      fakePlayer.failTrackIds.add('bad1');
      fakePlayer.emitPosition(const Duration(minutes: 1));
      fakePlayer.artificialLoadDelay = const Duration(milliseconds: 30);
      await Future<void>.delayed(Duration.zero);

      // Start error recovery in the background.
      fakePlayer.emitError('HTTP 404', index: 0);
      await Future<void>.delayed(const Duration(milliseconds: 5));

      // User taps a different shabad while recovery is still loading.
      final newLoad = playbackService.loadQueue(
        items
            .map((e) => QueueTrack(
                  key: e.id,
                  url: e.resolvedAudioUrl,
                  title: e.titles.en,
                  artist: e.artist ?? '',
                ))
            .toList(),
        startIndex: 3,
      );
      final ok = await newLoad;
      await Future<void>.delayed(const Duration(milliseconds: 40));

      expect(ok, isTrue);
      expect(queueCtrl.currentItem?.id, 'target3');
      expect(playbackService.currentContentKey, 'target3');
      expect(playbackService.errorTextKey.value, isNull);
    });
  });

  group('R1 and R2 review fixes', () {
    test('play() during loadQueue finishes cleanly and next()/previous() still update current shabad', () async {
      final items = [_shabad('a'), _shabad('b'), _shabad('c')];
      queueCtrl.prepareQueue(items, currentItem: items[0]);
      fakePlayer.artificialLoadDelay = const Duration(milliseconds: 30);

      final loadFuture = queueCtrl.loadCurrentQueue(
        fallbackItem: items[0],
        fallbackUrl: items[0].resolvedAudioUrl,
        fallbackTitle: items[0].titles.en,
        fallbackArtist: items[0].artist ?? '',
        autoPlay: false,
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await playbackService.play();

      final loaded = await loadFuture;
      expect(loaded, isTrue);
      expect(playbackService.isBuffering.value, isFalse);
      expect(queueCtrl.currentItem?.id, 'a');

      await queueCtrl.next();
      await Future<void>.delayed(Duration.zero);
      expect(queueCtrl.currentItem?.id, 'b');

      await queueCtrl.previous();
      await Future<void>.delayed(Duration.zero);
      expect(queueCtrl.currentItem?.id, 'a');
    });

    test('seek() during loadQueue finishes cleanly and next()/previous() still update current shabad', () async {
      final items = [_shabad('a'), _shabad('b'), _shabad('c')];
      queueCtrl.prepareQueue(items, currentItem: items[0]);
      fakePlayer.artificialLoadDelay = const Duration(milliseconds: 30);

      final loadFuture = queueCtrl.loadCurrentQueue(
        fallbackItem: items[0],
        fallbackUrl: items[0].resolvedAudioUrl,
        fallbackTitle: items[0].titles.en,
        fallbackArtist: items[0].artist ?? '',
        autoPlay: true,
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      playbackService.seek(const Duration(seconds: 20));

      final loaded = await loadFuture;
      expect(loaded, isTrue);
      expect(playbackService.isBuffering.value, isFalse);
      expect(queueCtrl.currentItem?.id, 'a');

      await queueCtrl.next();
      await Future<void>.delayed(Duration.zero);
      expect(queueCtrl.currentItem?.id, 'b');

      fakePlayer.emitPosition(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      await queueCtrl.previous();
      await Future<void>.delayed(Duration.zero);
      expect(queueCtrl.currentItem?.id, 'a');
    });

    test('play() during idle recovery finishes cleanly, plays, and next()/previous() work', () async {
      final items = [_shabad('a'), _shabad('b'), _shabad('c')];
      await startQueue(items, items[0]);
      fakePlayer.emitPosition(const Duration(seconds: 10));
      fakePlayer.artificialLoadDelay = const Duration(milliseconds: 30);
      await Future<void>.delayed(Duration.zero);

      fakePlayer.emitError('HTTP 404', index: 0);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      // Play during recovery must NOT strand the load.
      await playbackService.play();
      await Future<void>.delayed(const Duration(milliseconds: 45));

      expect(queueCtrl.currentItem?.id, 'b');
      expect(playbackService.isBuffering.value, isFalse);
      expect(playbackService.isPlaying.value, isTrue);

      await queueCtrl.next();
      await Future<void>.delayed(const Duration(milliseconds: 45));
      expect(queueCtrl.currentItem?.id, 'c');

      fakePlayer.emitPosition(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      await queueCtrl.previous();
      await Future<void>.delayed(const Duration(milliseconds: 45));
      expect(queueCtrl.currentItem?.id, 'b');
    });

    test('two quick next() taps while idle advance two tracks and previous() still works', () async {
      final items = [_shabad('a'), _shabad('b'), _shabad('c'), _shabad('d')];
      await startQueue(items, items[0]);
      fakePlayer.failTrackIds.addAll(['a', 'b', 'c']);
      fakePlayer.emitPosition(const Duration(seconds: 5));
      await Future<void>.delayed(Duration.zero);

      // Leave player in idle error state on 'c' with 'd' following.
      fakePlayer.failTrackIds.clear();
      // Start at 'a' and trigger idle directly (error with no reload via errorTextKey).
      fakePlayer.emitProcessingState(ProcessingState.idle);
      fakePlayer.artificialLoadDelay = const Duration(milliseconds: 20);
      await Future<void>.delayed(Duration.zero);

      final n1 = queueCtrl.next();
      final n2 = queueCtrl.next();
      await Future.wait([n1, n2]);

      expect(queueCtrl.currentItem?.id, 'c');
      expect(playbackService.isBuffering.value, isFalse);
      expect(playbackService.isPlaying.value, isTrue);

      fakePlayer.emitPosition(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      await queueCtrl.previous();
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(queueCtrl.currentItem?.id, 'b');
    });

    test('pause during recovery (in-app and notification) stays paused and next()/previous() work', () async {
      final items = [_shabad('a'), _shabad('b'), _shabad('c')];
      await startQueue(items, items[0]);
      fakePlayer.emitPosition(const Duration(seconds: 10));
      fakePlayer.artificialLoadDelay = const Duration(milliseconds: 30);
      await Future<void>.delayed(Duration.zero);

      // In-app pause during recovery.
      fakePlayer.emitError('HTTP 404', index: 0);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      // Simulate player entering loading before pause so pause() clears intent.
      fakePlayer.emitProcessingState(ProcessingState.loading);
      await playbackService.pause();
      await Future<void>.delayed(const Duration(milliseconds: 45));

      expect(queueCtrl.currentItem?.id, 'b');
      expect(playbackService.isBuffering.value, isFalse);
      expect(playbackService.isPlaying.value, isFalse);

      // Notification pause during recovery.
      fakePlayer.emitPosition(const Duration(seconds: 10));
      await playbackService.play();
      await Future<void>.delayed(Duration.zero);
      fakePlayer.emitError('HTTP 404', index: 1);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      fakePlayer.emitProcessingState(ProcessingState.loading);
      fakePlayer.emitNotificationPause();
      await Future<void>.delayed(const Duration(milliseconds: 45));

      expect(queueCtrl.currentItem?.id, 'c');
      expect(playbackService.isBuffering.value, isFalse);
      expect(playbackService.isPlaying.value, isFalse);

      fakePlayer.emitPosition(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      await queueCtrl.previous();
      await Future<void>.delayed(const Duration(milliseconds: 45));
      expect(queueCtrl.currentItem?.id, 'b');
    });
  });
  group('broken links never leave the player stuck', () {
    final items = [
      _shabad('so'),
      _shabad('aukhi'),
      _shabad('t1'),
      _shabad('t2'),
      _shabad('t3'),
    ];
    const end = Duration(minutes: 4);

    Future<void> settle() =>
        Future<void>.delayed(const Duration(milliseconds: 80));

    QueueTrack track(ContentItem item) => QueueTrack(
          key: item.id,
          url: item.resolvedAudioUrl,
          title: item.titles.en,
          artist: item.artist ?? '',
        );

    void expectPlaying(String id) {
      expect(queueCtrl.currentItem?.id, id);
      expect(miniCtrl.prayerTitle.value, 'Title $id');
      expect(fakePlayer.playlistKeys[fakePlayer.currentIndex!], id);
      expect(playbackService.errorTextKey.value, isNull);
      expect(playbackService.isBuffering.value, isFalse);
      expect(playbackService.isPlaying.value, isTrue);
    }

    // The timer test needs its listeners inside the fake-time zone.
    testWidgets('F1: buffering at the end with no error skips the broken next',
        (tester) async {
      await setUpApp();
      await startQueue(items, items[1]);
      fakePlayer.failTrackIds.add('t1');

      // A slow network mid-track, or a pause at the end, must not skip.
      fakePlayer.emitPosition(const Duration(minutes: 2));
      fakePlayer.emitProcessingState(ProcessingState.buffering);
      for (var i = 0; i < 90; i++) {
        fakePlayer.buffered = Duration(seconds: 120 + i);
        await tester.pump(const Duration(seconds: 1));
      }
      expect(queueCtrl.currentItem?.id, 'aukhi');
      await playbackService.pause();
      fakePlayer.emitPosition(end);
      await tester.pump(const Duration(seconds: 30));
      expect(queueCtrl.currentItem?.id, 'aukhi');

      await fakePlayer.play();
      fakePlayer.emitProcessingState(ProcessingState.buffering);
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expectPlaying('t2');
    });

    test('F2: a Next onto a broken item never blocks later Next and Previous',
        () async {
      await startQueue(items, items[1]);
      fakePlayer.failTrackIds.add('t1');

      unawaited(queueCtrl.next());
      await settle();
      expectPlaying('t2');

      unawaited(queueCtrl.next());
      await settle();
      expectPlaying('t3');

      unawaited(queueCtrl.previous());
      await settle();
      expectPlaying('t2');
    });

    test('F3: a second load during recovery does not break it', () async {
      await startQueue(items, items[1]);
      fakePlayer.failTrackIds.addAll(['t1', 't2']);
      fakePlayer.emitPosition(end);
      await Future<void>.delayed(Duration.zero);
      fakePlayer.artificialLoadDelay = const Duration(milliseconds: 10);

      fakePlayer.emitError('Source error', index: 1);
      await Future<void>.delayed(const Duration(milliseconds: 2));
      expect(playbackService.isHandling(playbackService.currentContentKey!),
          isTrue);
      // What the player page used to do while the recovery was loading.
      await playbackService.loadQueue(items.map(track).toList(), startIndex: 2);
      await playbackService.play();
      await settle();

      expectPlaying('t3');
    });

    test('F4: after the error, Next, Previous and Retry all work', () async {
      await startQueue(items, items[0]);
      fakePlayer.failTrackIds.addAll(['aukhi', 't1', 't2']);
      fakePlayer.emitPosition(end);
      await Future<void>.delayed(Duration.zero);
      fakePlayer.artificialLoadDelay = const Duration(milliseconds: 5);

      fakePlayer.emitError('Source error', index: 1);
      await settle();
      expect(queueCtrl.currentItem?.id, 't2');
      expect(playbackService.errorTextKey.value, 'player.error_load');

      unawaited(queueCtrl.next());
      await settle();
      expectPlaying('t3');

      // Back into three broken items: the error again, without turning round.
      fakePlayer.emitPosition(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      unawaited(queueCtrl.previous());
      await settle();
      expect(queueCtrl.currentItem?.id, 'aukhi');
      expect(playbackService.errorTextKey.value, 'player.error_load');

      fakePlayer.failTrackIds.clear();
      final current = queueCtrl.currentItem!;
      await queueCtrl.reloadCurrentTrack(
        fallbackItem: current,
        fallbackUrl: current.resolvedAudioUrl,
        fallbackTitle: current.titles.en,
        fallbackArtist: current.artist ?? '',
        autoPlay: true,
      );
      await settle();
      expectPlaying(current.id);
    });

    Future<void> startOn(int index, List<String> broken) async {
      await startQueue(items, items[0]);
      unawaited(playbackService.loadQueue(items.map(track).toList(),
          startIndex: index));
      await playbackService.play();
      await settle();
      fakePlayer.failTrackIds.addAll(broken);
    }

    Future<void> previous({required bool notification}) async {
      unawaited(notification
          ? fakePlayer.simulateNotificationPrevious()
          : queueCtrl.previous());
      await settle();
    }

    test('Previous gets back past a broken item; Next then goes forward',
        () async {
      await startOn(3, ['t1']);

      await previous(notification: false);
      expectPlaying('aukhi');

      unawaited(queueCtrl.next());
      await settle();
      expectPlaying('t2');
    });

    test('notification Previous gets back past a broken item', () async {
      await startOn(3, ['t1']);

      await previous(notification: true);

      expectPlaying('aukhi');
    });

    test('Previous gets back past two broken items', () async {
      await startOn(4, ['t1', 't2']);

      await previous(notification: false);

      expectPlaying('aukhi');
    });

    for (final notification in [false, true]) {
      final who = notification ? 'notification' : 'in-app';
      test('$who Previous onto a broken first item shows the error', () async {
        await startOn(1, ['so']);

        await previous(notification: notification);

        expect(queueCtrl.currentItem?.id, 'so');
        expect(playbackService.errorTextKey.value, 'player.error_load');
      });
    }
  });

  group('quick taps count once each while the player takes its time', () {
    final items = [for (var i = 0; i < 9; i++) _shabad('s$i')];

    Future<void> wait([int ms = 1500]) =>
        Future<void>.delayed(Duration(milliseconds: ms));

    Future<void> start(int at, {bool auto = false, bool shuffled = false}) async {
      await setUpApp();
      await queueCtrl.setAutoPlay(auto);
      if (shuffled) await queueCtrl.setShuffle(true);
      await startQueue(items, items[at]);
      await wait(50);
      fakePlayer.nativeDelay = const Duration(milliseconds: 120);
      fakePlayer.indexLag = const Duration(milliseconds: 40);
    }

    /// 'n' and 'p' are taps 70 ms apart; [during] runs before the given tap.
    Future<void> tapsOf(String taps,
        {Map<int, Future<void> Function()> during = const {}}) async {
      for (var i = 0; i < taps.length; i++) {
        unawaited(during[i]?.call());
        unawaited(taps[i] == 'n' ? queueCtrl.next() : queueCtrl.previous());
        await wait(70);
      }
      await wait();
    }

    void expectAt(int index, {bool auto = false}) {
      final id = queueCtrl.playOrder[index].id;
      expect(playbackService.currentContentKey, id);
      expect(fakePlayer.playlistKeys[fakePlayer.currentIndex!], id);
      expect(queueCtrl.currentIndex.value, index);
      // With auto-play off nothing follows, so it stops at the end.
      expect(fakePlayer.playlist.length,
          auto ? queueCtrl.playOrder.length : index + 1);
      expect(fakePlayer.playlistKeys,
          queueCtrl.playOrder.take(fakePlayer.playlist.length)
              .map((e) => e.id)
              .toList());
    }

    test('four Next with auto-play off', () async {
      await start(0);
      await tapsOf('nnnn');
      expectAt(4);
    });

    test('Next and Previous mixed', () async {
      await start(2);
      await tapsOf('nnpnnpn');
      expectAt(5);
    });

    test('at the end of the list', () async {
      await start(6);
      await tapsOf('nnnn');
      expectAt(8);
      await tapsOf('pp');
      expectAt(6);
    });

    test('with shuffle', () async {
      await start(0, shuffled: true);
      await tapsOf('nnnn');
      expectAt(4);
    });

    test('while the upcoming list is being changed', () async {
      await start(0, auto: true);
      unawaited(queueCtrl.setAutoPlay(false));
      await wait(30);
      await tapsOf('nnnn');
      expectAt(4);
    });

    test('auto-play switched off during the taps', () async {
      await start(0, auto: true);
      await tapsOf('nnnn', during: {2: () => queueCtrl.setAutoPlay(false)});
      expectAt(4);
    });

    test('auto-play switched on during the taps', () async {
      await start(0);
      await tapsOf('nnnn', during: {2: () => queueCtrl.setAutoPlay(true)});
      expectAt(4, auto: true);
    });

    test('four Previous with auto-play on', () async {
      await start(6, auto: true);
      await tapsOf('pppp');
      expectAt(2, auto: true);
    });
  });

  group('review bug regressions', () {
    test('1. outside pause while waiting for network clears isWaitingToResume',
        () async {
      playbackService.keepsWaiting = true;
      final items = [_shabad('s0'), _shabad('s1')];
      await startQueue(items, items[0]);
      fakePlayer.emitPosition(const Duration(seconds: 45));
      await Future<void>.delayed(Duration.zero);

      net.set(false);
      fakePlayer.emitProcessingState(ProcessingState.buffering);
      await Future<void>.delayed(const Duration(milliseconds: 1100));
      expect(playbackService.isWaitingForNetwork, isTrue);
      expect(playbackService.isWaitingToResume.value, isTrue);
      expect(miniCtrl.showsPause, isTrue);

      fakePlayer.emitNotificationPause();
      await Future<void>.delayed(Duration.zero);
      expect(playbackService.isWaitingToResume.value, isFalse);
      expect(playbackService.isResumePending, isFalse);
      expect(miniCtrl.showsPause, isFalse);
    });

    test('2. opening same shabad from filtered list after notification stop syncs queue, starts playing, keeps position, and Next works',
        () async {
      Get.put<AnalyticsService>(_FakeAnalyticsService());
      final homeCtrl = Get.put(
        HomeController(
          firebaseContentService: _FakeFirebaseContentService(),
          firebaseCategoryService: _FakeFirebaseCategoryService(),
          localContentService: LocalContentService(SharedPrefsService.instance),
          syncService: _FakeTranscriptSyncService(),
          appInfoController: _FakeAppInfoController(),
        ),
      );

      final s0 = _shabad('s0');
      final s1 = _shabad('s1');
      final s2 = _shabad('s2');
      final s9 = _shabad('s9');

      await startQueue([s0, s1, s2], s1);
      fakePlayer.emitPosition(const Duration(seconds: 45));
      await Future<void>.delayed(Duration.zero);

      await fakePlayer.simulateNotificationStop();
      await Future<void>.delayed(Duration.zero);
      expect(fakePlayer.processingState, ProcessingState.idle);
      expect(playbackService.isPlaying.value, isFalse);
      expect(playbackService.currentPosition.value, const Duration(seconds: 45));

      homeCtrl.onContentTap(s1, queue: [s1, s9]);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(queueCtrl.playOrder.map((e) => e.id).toList(), ['s1', 's9']);
      expect(playbackService.queueTracks.map((t) => t.key).toList(), ['s1', 's9']);
      expect(playbackService.isPlaying.value, isTrue);
      expect(playbackService.currentPosition.value, const Duration(seconds: 45));

      await queueCtrl.next();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(queueCtrl.currentItem?.id, 's9');
      expect(playbackService.currentContentKey, 's9');
    });

    for (final auto in [false, true]) {
      test('4. Next after notification Stop plays (autoPlay=$auto)', () async {
        await queueCtrl.setAutoPlay(auto);
        final items = [_shabad('s0'), _shabad('s1'), _shabad('s2')];
        await startQueue(items, items[0]);
        fakePlayer.emitPosition(const Duration(seconds: 10));
        await Future<void>.delayed(Duration.zero);

        await fakePlayer.simulateNotificationStop();
        await Future<void>.delayed(Duration.zero);
        expect(fakePlayer.processingState, ProcessingState.idle);
        expect(playbackService.isPlaying.value, isFalse);

        await queueCtrl.next();
        await Future<void>.delayed(const Duration(milliseconds: 20));

        expect(queueCtrl.currentItem?.id, 's1');
        expect(playbackService.currentContentKey, 's1');
        expect(playbackService.isPlaying.value, isTrue);
        expect(fakePlayer.playing, isTrue);
        if (auto) {
          expect(fakePlayer.playlistKeys, ['s0', 's1', 's2']);
        }
      });
    }

    test('5a. locking phone with background play off while loadCurrentQueue is loading stays paused',
        () async {
      final items = [_shabad('s0'), _shabad('s1')];
      queueCtrl.prepareQueue(items, currentItem: items[0]);
      fakePlayer.artificialLoadDelay = const Duration(milliseconds: 40);
      miniCtrl.allowBackgroundPlay.value = false;

      final loadFuture = queueCtrl.loadCurrentQueue(
        fallbackItem: items[0],
        fallbackUrl: items[0].resolvedAudioUrl,
        fallbackTitle: items[0].titles.en,
        fallbackArtist: items[0].artist ?? '',
        autoPlay: true,
      );
      await Future<void>.delayed(const Duration(milliseconds: 5));
      miniCtrl.didChangeAppLifecycleState(AppLifecycleState.paused);

      await loadFuture;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(fakePlayer.playing, isFalse);
      expect(playbackService.isPlaying.value, isFalse);
    });

    test('5b. locking phone with background play off while Next after Stop is loading stays paused',
        () async {
      await queueCtrl.setAutoPlay(false);
      final items = [_shabad('s0'), _shabad('s1'), _shabad('s2')];
      await startQueue(items, items[0]);
      await fakePlayer.simulateNotificationStop();
      await Future<void>.delayed(Duration.zero);

      fakePlayer.artificialLoadDelay = const Duration(milliseconds: 40);
      miniCtrl.allowBackgroundPlay.value = false;

      final nextFuture = queueCtrl.next();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      miniCtrl.didChangeAppLifecycleState(AppLifecycleState.paused);

      await nextFuture;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(fakePlayer.playing, isFalse);
      expect(playbackService.isPlaying.value, isFalse);
    });

    test('5c. locking phone with background play off while play() after Stop is loading stays paused',
        () async {
      final items = [_shabad('s0'), _shabad('s1')];
      await startQueue(items, items[0]);
      await fakePlayer.simulateNotificationStop();
      await Future<void>.delayed(Duration.zero);

      fakePlayer.artificialLoadDelay = const Duration(milliseconds: 40);
      miniCtrl.allowBackgroundPlay.value = false;

      final playFuture = playbackService.play();
      await Future<void>.delayed(const Duration(milliseconds: 5));
      miniCtrl.didChangeAppLifecycleState(AppLifecycleState.paused);

      await playFuture;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(fakePlayer.playing, isFalse);
      expect(playbackService.isPlaying.value, isFalse);
    });

    test('6a. invalid URL in another queued shabad does not break opening a valid shabad',
        () async {
      final good0 = _shabad('good0');
      final bad1 = _shabad('bad1', audioUrl: 'https://[bad]');
      final good2 = _shabad('good2');
      await startQueue([good0, bad1, good2], good0);

      expect(queueCtrl.currentItem?.id, 'good0');
      expect(playbackService.isLoadingQueue, isFalse);
      expect(playbackService.errorTextKey.value, isNull);
      expect(playbackService.isPlaying.value, isTrue);
    });

    test('6b. opening a shabad with an invalid URL skips it and plays the next valid shabad',
        () async {
      final good0 = _shabad('good0');
      final bad1 = _shabad('bad1', audioUrl: 'https://[bad]');
      final good2 = _shabad('good2');
      await startQueue([good0, bad1, good2], bad1);

      expect(queueCtrl.currentItem?.id, 'good2');
      expect(playbackService.isLoadingQueue, isFalse);
      expect(playbackService.errorTextKey.value, isNull);
      expect(playbackService.isPlaying.value, isTrue);
    });

    test('6c. opening a shabad with an invalid URL and auto-play off shows load error',
        () async {
      await queueCtrl.setAutoPlay(false);
      final bad1 = _shabad('bad1', audioUrl: 'https://[bad]');
      final good2 = _shabad('good2');
      await startQueue([bad1, good2], bad1);

      expect(playbackService.isLoadingQueue, isFalse);
      expect(playbackService.errorTextKey.value, 'player.error_load');
      expect(playbackService.isBuffering.value, isFalse);
      expect(playbackService.isPlaying.value, isFalse);
    });
  });
}

class _FakeConnectivityService extends GetxService implements ConnectivityService {
  @override
  bool get isConnected => true;

  @override
  Stream<bool> get changes => const Stream.empty();

  @override
  void showOfflineSnackbar({String? message}) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAnalyticsService extends GetxService implements AnalyticsService {
  @override
  Future<void> logStreamOpened({
    required String contentId,
    required String title,
    required String contentType,
  }) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeFirebaseContentService extends Fake implements FirebaseContentService {
  @override
  Future<List<ContentItem>> fetchContentCatalog() async => const [];
}

class _FakeFirebaseCategoryService extends Fake implements FirebaseCategoryService {
  @override
  Future<List<ContentCategory>> fetchCategories() async => const [];
}

class _FakeTranscriptSyncService extends Fake implements TranscriptSyncService {
  @override
  Future<void> runGarbageCollection() async {}
}

class _FakeAppInfoController extends Fake implements AppInfoController {}

class _SwitchableConnectivity extends _FakeConnectivityService {
  final _changes = StreamController<bool>.broadcast();
  bool online = true;
  bool throws = false;

  void set(bool value) {
    online = value;
    _changes.add(value);
  }

  @override
  bool get isConnected => online;

  @override
  Stream<bool> get changes => _changes.stream;

  @override
  Future<bool> isOfflineNow() async {
    if (throws) throw StateError('check failed');
    return !online;
  }

}
