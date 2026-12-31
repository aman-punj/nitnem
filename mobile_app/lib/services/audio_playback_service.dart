import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart' show MediaItem;

import 'connectivity_service.dart';
import 'localization_service.dart';

/// Immutable description of a single track inside a native kirtan playlist.
@immutable
class QueueTrack {
  final String key;
  final String url;
  final String title;
  final String artist;
  final Uri? artUri;

  const QueueTrack({
    required this.key,
    required this.url,
    required this.title,
    required this.artist,
    this.artUri,
  });

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is QueueTrack &&
          other.key == key &&
          other.url == url &&
          other.title == title &&
          other.artist == artist &&
          other.artUri == artUri;

  @override
  int get hashCode => Object.hash(key, url, title, artist, artUri);
}

class AudioPlaybackService extends GetxService {
  static const int maxConsecutiveErrors = 2;
  static const Duration previousRestartThreshold = Duration(seconds: 3);

  /// Upper bound for a native playlist load before the item counts as failed.
  static const Duration loadTimeout = Duration(seconds: 30);

  /// Upper bound for every other native call. Some never complete (a seek onto
  /// a broken item, for one), so nothing may wait on them without a limit.
  static const Duration nativeTimeout = Duration(seconds: 5);

  /// A track stuck buffering at its own end this long means the next one is bad.
  static const int stallSeconds = 5;

  /// Buffering this long with nothing arriving means the load has failed.
  static const int hangSeconds = 30;

  /// Longer drops do not continue by themselves: the phone may by then be in a
  /// pocket or a meeting.
  static const Duration autoResumeWindow = Duration(minutes: 2);

  /// The wall clock, which keeps counting while the phone sleeps.
  DateTime Function() now = DateTime.now;

  /// The network type is reported before it can carry traffic, so wait a
  /// moment before continuing by itself.
  Duration reconnectDelay = const Duration(seconds: 2);

  /// Between attempts to continue while the connection is there.
  Duration retryDelay = const Duration(seconds: 3);

  /// Android keeps the player buffering through a drop (patched just_audio),
  /// so the notification stays. Elsewhere the queue is stopped and reloaded.
  bool keepsWaiting =
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  late final AudioPlayer _player;
  final List<StreamSubscription<dynamic>> _subs = [];
  Timer? _seekDebounce;

  final RxBool isPlaying = false.obs;

  /// UI "just ended" flag, kept separate from native [ProcessingState.completed]
  /// so resting the native player at 0:00 (ready + paused) still lets the UI
  /// know the track completed, while any native play, index change, or position
  /// move clears it even when triggered from the notification.
  final RxBool isCompleted = false.obs;
  final RxBool isBuffering = false.obs;
  final RxBool isLive = false.obs;
  final RxString currentArtist = ''.obs;

  /// App text key of the current error. Translate it where it is shown.
  final RxnString errorTextKey = RxnString();
  final Rx<Duration> currentPosition = Duration.zero.obs;
  final Rx<Duration> totalDuration = Duration.zero.obs;
  final RxDouble playbackSpeed = 1.0.obs;

  /// Reactive queue state for the currently active native playlist.
  final RxnString currentQueueKey = RxnString();
  final RxBool hasNext = false.obs;
  final RxBool hasPrevious = false.obs;

  String? _currentContentKey;
  int _loadGeneration = 0;
  int _userActionGeneration = 0;
  int _mutationGeneration = 0;
  bool _isQueueActive = false;
  bool _isLoadingQueue = false;
  bool _wantsPlay = false;
  List<QueueTrack> _queueTracks = const [];
  int _failures = 0;
  bool _currentPlayed = false;
  bool _goingBack = false;
  int _stops = 0;
  int? _navTarget;
  DateTime? _navAt;
  Future<void>? _pendingLoad;
  Completer<void>? _opening;
  Timer? _stallTimer;
  (int, Duration, Duration)? _stallProgress;
  int _stallTicks = 0;
  Future<void> _queueOpTail = Future<void>.value();
  Future<void> _restFuture = Future<void>.value();

  /// Playlist edits under way, and the last one a skip is waiting for.
  int _editing = 0;
  Future<void>? _adding;

  /// True while the queue is stopped on an item that needs the internet.
  bool _awaitingNetwork = false;
  bool _checkingNetwork = false;
  Timer? _resumeTimer;

  /// True while the player is kept buffering until the internet is back.
  bool _waiting = false;

  /// When the current drop first held the queue. Kept across failed resumes,
  /// until audio really plays again.
  DateTime? _heldSince;

  /// True while waiting for the internet and due to continue by itself, so
  /// the Play button offers Pause.
  final RxBool isWaitingToResume = false.obs;

  /// The last place heard, and when playing last ended. Stopping from the
  /// notification reports an old position just before the player goes idle.
  (String, Duration)? _heard;
  DateTime? _stoppedPlayingAt;

  /// Where a run of skips started, to go back to if the internet was the cause.
  (int, Duration)? _skipOrigin;

  AudioPlayer get player => _player;
  String? get currentContentKey => _currentContentKey;
  bool get isQueueActive => _isQueueActive;
  bool get isLoadingQueue => _isLoadingQueue;
  bool get isLoading =>
      _isLoadingQueue || _player.processingState == ProcessingState.loading;
  bool get isWaitingForNetwork => _awaitingNetwork || _waiting;

  /// Within the time in which a drop is still being recovered from.
  bool get _inDrop =>
      _heldSince != null && now().difference(_heldSince!) <= autoResumeWindow;

  /// Playback is wanted and will continue by itself, held or mid-attempt.
  bool get isResumePending => _wantsPlay && _inDrop;

  /// The item a Next or Previous is still on its way to. Forgotten if the
  /// player never gets there.
  int? get _pendingTarget =>
      _navTarget != null && now().difference(_navAt!) < nativeTimeout
          ? _navTarget
          : null;

  /// Where a Next or Previous still on its way is going, else the current item.
  int get targetIndex => _pendingTarget ?? _currentQueueIndex();

  /// Waits for a Next or Previous to arrive, so that an edit of the playlist
  /// cannot take away the item it is going to.
  Future<void> navigationSettled() async {
    for (var i = 0; i < 100; i++) {
      if (!_isQueueActive || _pendingTarget == null) return;
      // Usually there within moments; a slow load takes longer.
      await Future<void>.delayed(Duration(milliseconds: i < 10 ? 1 : 50));
    }
  }

  List<QueueTrack> get queueTracks => List.unmodifiable(_queueTracks);

  /// True while [key] is loaded, loading or showing its error, so a screen
  /// that rebuilds does not start a second load for it.
  bool isHandling(String key) =>
      isLoadedFor(key) || (_isQueueActive && _currentContentKey == key);

  bool isLoadedFor(String key) =>
      _currentContentKey != null &&
      _currentContentKey == key &&
      _player.processingState != ProcessingState.idle;

  @override
  void onInit() {
    super.onInit();
    _player = Get.find<AudioPlayer>();

    _subs.add(_player.positionStream.listen((position) {
      // An idle player keeps the position to continue from.
      if (_awaitingNetwork ||
          (_currentContentKey != null &&
              _player.processingState == ProcessingState.idle)) {
        return;
      }
      currentPosition.value = position;
      final key = _currentContentKey;
      if (key != null &&
          _player.playing &&
          _player.processingState == ProcessingState.ready) {
        _heard = (key, position);
      }
      if (position > Duration.zero &&
          _player.processingState != ProcessingState.completed) {
        isCompleted.value = false;
      }
      // Only audio that really plays ends a run of failures.
      if (_isQueueActive &&
          !_isLoadingQueue &&
          _player.playing &&
          _player.processingState == ProcessingState.ready &&
          _player.duration != null &&
          position > const Duration(seconds: 1)) {
        _currentPlayed = true;
        _failures = 0;
        _skipOrigin = null;
        _heldSince = null;
      }
    }));
    _subs.add(_player.durationStream.listen((duration) {
      // Live streams have no length, even if the player reports one.
      if (duration != null && !isLive.value) {
        totalDuration.value = duration;
      }
    }));
    _subs.add(_player.playingStream.listen((playing) {
      if (!playing && isPlaying.value) _stoppedPlayingAt = now();
      isPlaying.value = playing;
      if (playing) {
        _wantsPlay = true;
      } else if (_stops == 0 &&
          _player.processingState != ProcessingState.idle) {
        _wantsPlay = false;
        _cancelResume();
      }
      if (playing && _player.processingState != ProcessingState.completed) {
        isCompleted.value = false;
      } else if (_player.processingState == ProcessingState.completed) {
        isCompleted.value = true;
      }
    }));
    _subs.add(_player.processingStateStream.listen(
      (state) {
        isBuffering.value = state == ProcessingState.loading ||
            state == ProcessingState.buffering;
        _watchForStall(isBuffering.value);
        if (state == ProcessingState.idle) _handleOutsideStop();
        if (state == ProcessingState.ready ||
            state == ProcessingState.completed) {
          _endWait();
        } else if (_waiting) {
          isBuffering.value = false;
        }
        if (state == ProcessingState.completed) {
          isCompleted.value = true;
          if (_isQueueActive && !_isLoadingQueue) {
            _scheduleRestAtTrackStart();
          }
        }
      },
      onError: (Object error) {
        debugPrint('Audio stream processing error: $error');
        // Queue errors are handled once, by _handlePlayerError or _openAt.
        if (_isQueueActive) return;
        isBuffering.value = false;
        errorTextKey.value = 'player.error_interrupted';
      },
    ));
    _subs.add(_player.speedStream.listen((speed) {
      playbackSpeed.value = speed;
    }));
    _subs.add(_player.currentIndexStream.listen(_handleIndexChanged));
    _subs.add(_player.errorStream.listen(_handlePlayerError));
    if (Get.isRegistered<ConnectivityService>()) {
      _subs.add(Get.find<ConnectivityService>()
          .changes
          .listen(_handleConnectionChanged));
    }
  }

  int _currentQueueIndex() {
    // After a failed setAudioSources / sendError, processingState is idle and
    // _player.currentIndex may still hold the stale pre-error index; trust
    // _currentContentKey first while idle.
    if (!_awaitingNetwork &&
        !_isLoadingQueue &&
        _player.processingState != ProcessingState.idle) {
      final pIdx = _player.currentIndex;
      if (pIdx != null && pIdx >= 0 && pIdx < _queueTracks.length) {
        return pIdx;
      }
    }
    if (_currentContentKey != null) {
      return _queueTracks.indexWhere((t) => t.key == _currentContentKey);
    }
    return -1;
  }

  /// When a queue track finishes with nothing upcoming in the native playlist,
  /// pause and seek back to 0:00 on the same index so the native player rests
  /// as `ready + paused`.
  void _scheduleRestAtTrackStart() {
    final idx = _currentQueueIndex();
    final hasUpcomingInNative = idx >= 0 && idx + 1 < _queueTracks.length;
    if (idx < 0 || hasUpcomingInNative) return;

    final loadGen = _loadGeneration;
    final actionGen = _userActionGeneration;

    Future<void> runRest() async {
      await Future<void>.delayed(Duration.zero);
      if (loadGen != _loadGeneration ||
          actionGen != _userActionGeneration ||
          !_isQueueActive ||
          _isLoadingQueue ||
          _player.processingState != ProcessingState.completed) {
        return;
      }

      try {
        await _player.pause().timeout(nativeTimeout);
        if (loadGen != _loadGeneration ||
            actionGen != _userActionGeneration ||
            !_isQueueActive ||
            _isLoadingQueue ||
            _player.playing ||
            (_player.currentIndex ?? idx) != idx) {
          return;
        }
        await _player.seek(Duration.zero, index: idx).timeout(nativeTimeout);
      } catch (e) {
        debugPrint('Failed to rest completed queue track: $e');
      }
    }

    _restFuture = runRest();
  }

  void _handleIndexChanged(int? index) {
    // Ignore stale index events (or index 0 before initialIndex) emitted while
    // setAudioSources is still loading.
    if (!_isQueueActive || _isLoadingQueue || _awaitingNetwork) return;
    if (index == null || index < 0 || index >= _queueTracks.length) return;

    if (index == _navTarget) _navTarget = null;
    final track = _queueTracks[index];
    final nextAvailable = index + 1 < _queueTracks.length;
    final prevAvailable = index > 0;

    if (track.key == _currentContentKey) {
      hasNext.value = nextAvailable;
      hasPrevious.value = prevAvailable;
      return;
    }

    // Only Previous (ours or the notification's) moves the index backwards.
    _goingBack =
        index < _queueTracks.indexWhere((t) => t.key == _currentContentKey);

    // Update _currentContentKey FIRST so isLoadedFor(newKey) is already true
    // before any listener or UI rebuild fires.
    _currentContentKey = track.key;
    _currentPlayed = false;
    _seekDebounce?.cancel();
    currentPosition.value = Duration.zero;
    totalDuration.value = _player.duration ?? Duration.zero;
    currentArtist.value = track.artist;
    isCompleted.value = false;
    errorTextKey.value = _waiting ? 'offline.turn_on_internet' : null;
    hasNext.value = nextAvailable;
    hasPrevious.value = prevAvailable;
    currentQueueKey.value = track.key;
  }

  /// A real playback error leaves the native player idle, where seek() does
  /// nothing, so the only way on is a fresh load at another index.
  Future<void> _handlePlayerError(PlayerException error) async {
    if (!_isQueueActive ||
        _isLoadingQueue ||
        _checkingNetwork ||
        (errorTextKey.value != null && !_waiting)) {
      return;
    }
    if (_player.processingState != ProcessingState.idle) return;
    debugPrint('Queue audio error (index=${error.index}): ${error.message}');

    final gen = _loadGeneration;
    _checkingNetwork = true;
    final offline = await _isOffline();
    _checkingNetwork = false;
    if (gen != _loadGeneration ||
        !_isQueueActive ||
        (errorTextKey.value != null && !_waiting)) {
      return;
    }

    final idx = _currentQueueIndex();
    if (idx < 0) return;
    if (_isDrop(offline)) {
      // A Next or Previous still on its way holds on the item it asked for.
      final target = _pendingTarget;
      _holdForNetwork(
          target != null ? (target, Duration.zero) : _holdPoint(idx));
      return;
    }
    // Connection errors never get here while waiting, so this one is real.
    if (_waiting) {
      _endWait();
      _heldSince = null;
    }
    // A track that never played is itself the broken one. Otherwise the error
    // came from the item after it, which the next load will find out.
    if (!_currentPlayed) _failures++;
    // Keep skipping the way the user was going.
    final backward = _goingBack && !_currentPlayed;
    final target = backward ? idx - 1 : idx + 1;
    if (target < 0 ||
        target >= _queueTracks.length ||
        _failures > maxConsecutiveErrors) {
      _showLoadError();
      return;
    }
    _skipOrigin ??= _holdPoint(idx);
    unawaited(_openAt(target, backward: backward));
  }

  /// A check that fails does not count as offline.
  Future<bool> _isOffline() async {
    if (!Get.isRegistered<ConnectivityService>()) return false;
    try {
      return await Get.find<ConnectivityService>().isOfflineNow();
    } catch (_) {
      return false;
    }
  }

  /// While recovering from a drop, a failure is the network settling, not a
  /// broken link. A player that keeps waiting retries those itself.
  bool _isDrop(bool offline) => offline || (!keepsWaiting && _inDrop);

  /// Leaves the player buffering, which keeps the service and notification.
  void _startWaiting() {
    _waiting = true;
    _heldSince ??= now();
    isBuffering.value = false;
    errorTextKey.value = 'offline.turn_on_internet';
    _syncWaiting();
  }

  void _endWait() {
    if (!_waiting) return;
    _waiting = false;
    errorTextKey.value = null;
    isWaitingToResume.value = false;
    // Playing clears this once audio moves; paused, it is over now.
    if (!_player.playing) _heldSince = null;
  }

  /// Nothing played in time: release the player and keep the position.
  void _giveUp() {
    final idx = _currentQueueIndex();
    if (idx < 0) return;
    _wantsPlay = false;
    _holdForNetwork((idx, currentPosition.value));
  }

  /// The item that needs the network: the current one where it is, or the next
  /// one if the current one has played to its end.
  (int, Duration) _holdPoint(int idx) {
    final length = totalDuration.value;
    final position = currentPosition.value;
    final ended = idx + 1 < _queueTracks.length &&
        length > Duration.zero &&
        position >= length - const Duration(seconds: 1);
    return ended ? (idx + 1, Duration.zero) : (idx, position);
  }

  /// No internet is not a broken link: stay on the item, without counting a
  /// failure, until Retry, Play or the connection coming back.
  void _holdForNetwork((int, Duration) at) {
    final (index, position) = at;
    final track = _queueTracks[index];
    _awaitingNetwork = true;
    _waiting = false;
    _heldSince ??= now();
    _skipOrigin = null;
    _navTarget = null;
    _watchForStall(false);
    // stop(), not pause(): it leaves the player idle and keeps _wantsPlay.
    unawaited(_stopPlayer());
    _finishOpening();

    if (track.key != _currentContentKey) totalDuration.value = Duration.zero;
    _currentContentKey = track.key;
    _currentPlayed = false;
    currentArtist.value =
        track.artist.isNotEmpty ? track.artist : tr('common.nitnem');
    currentPosition.value = position;
    isBuffering.value = false;
    isCompleted.value = false;
    errorTextKey.value = 'offline.turn_on_internet';
    hasNext.value = index + 1 < _queueTracks.length;
    hasPrevious.value = index > 0;
    currentQueueKey.value = track.key;
    _syncWaiting();
    _scheduleResume(retryDelay);
  }

  /// Stop in the notification leaves the player idle without going through
  /// this service: nothing is waiting or due to start any more.
  void _handleOutsideStop() {
    if (_stops > 0 ||
        _isLoadingQueue ||
        _awaitingNetwork ||
        _currentContentKey == null ||
        _player.processingState != ProcessingState.idle ||
        // A real error also ends idle, and is handled on its own.
        _player.playbackEvent.errorCode != null) {
      return;
    }
    _wantsPlay = false;
    _heldSince = null;
    _navTarget = null;
    _seekDebounce?.cancel();
    _cancelResume();
    // Stopped while playing: go back to the place last heard.
    final heard = _heard;
    final stoppedAt = _stoppedPlayingAt;
    if (heard != null &&
        heard.$1 == _currentContentKey &&
        stoppedAt != null &&
        now().difference(stoppedAt) < const Duration(seconds: 1)) {
      currentPosition.value = heard.$2;
    }
    if (_waiting) {
      _waiting = false;
      errorTextKey.value = null;
    }
  }

  void _syncWaiting() {
    isWaitingToResume.value = isWaitingForNetwork && isResumePending;
  }

  void _cancelResume() {
    _resumeTimer?.cancel();
    isWaitingToResume.value = false;
  }

  /// A timer, so it also runs with the screen locked.
  void _scheduleResume(Duration delay) {
    _resumeTimer?.cancel();
    if (!_awaitingNetwork || !_wantsPlay) return;
    _resumeTimer = Timer(delay, _tryResume);
  }

  Future<void> _tryResume() async {
    if (!_awaitingNetwork || !_wantsPlay) return;
    // Time is up. The player was let go when the queue was held.
    if (!_inDrop) {
      _wantsPlay = false;
      _syncWaiting();
      return;
    }
    final gen = _loadGeneration;
    final offline = await _isOffline();
    if (gen != _loadGeneration || !_awaitingNetwork || !_wantsPlay) return;
    if (offline) {
      _scheduleResume(retryDelay);
    } else {
      await play();
    }
  }

  void _handleConnectionChanged(bool online) {
    if (!online) {
      // Lost just after a skip began: go back to where the skipping started.
      final origin = _skipOrigin;
      if (!keepsWaiting &&
          _isQueueActive &&
          _isLoadingQueue &&
          origin != null) {
        _loadGeneration++;
        _holdForNetwork(origin);
      }
      return;
    }
    _scheduleResume(reconnectDelay);
  }

  /// For a load that was meant to play but found no internet.
  void playWhenBackOnline() {
    if (!_awaitingNetwork) return;
    _wantsPlay = true;
    _syncWaiting();
    _scheduleResume(retryDelay);
  }

  void _showLoadError() {
    _finishOpening();
    isBuffering.value = false;
    errorTextKey.value = 'player.error_load';
    _wantsPlay = false;
    if (_player.playing || _player.processingState != ProcessingState.idle) {
      unawaited(_player
          .pause()
          .timeout(nativeTimeout)
          .catchError((Object _) {}));
    }
  }

  void _finishOpening() {
    _isLoadingQueue = false;
    _opening?.complete();
    _opening = null;
  }

  /// The player can sit buffering for good without ever reporting that a load
  /// failed. A timer, so it also runs with the screen locked.
  void _watchForStall(bool waiting) {
    if (!waiting || !_isQueueActive) {
      _stallTimer?.cancel();
      _stallTimer = null;
      _stallTicks = 0;
      return;
    }
    _stallTimer ??= Timer.periodic(
        const Duration(seconds: 1), (_) => unawaited(_checkStall()));
  }

  Future<void> _checkStall() async {
    if (_waiting) {
      if (!_inDrop) _giveUp();
      return;
    }
    if (_isLoadingQueue || _awaitingNetwork || errorTextKey.value != null) {
      _stallTicks = 0;
      return;
    }
    if (keepsWaiting) {
      final gen = _loadGeneration;
      final timer = _stallTimer;
      final offline = await _isOffline();
      if (gen != _loadGeneration ||
          timer != _stallTimer ||
          _waiting ||
          errorTextKey.value != null) {
        return;
      }
      if (offline) {
        await _waitHere();
        return;
      }
    }
    final target = _pendingTarget;
    final idx = target ?? _currentQueueIndex();
    if (idx < 0) {
      _stallTicks = 0;
      return;
    }
    // Anything still arriving means slow, not stuck.
    final progress = (idx, currentPosition.value, _player.bufferedPosition);
    if (progress != _stallProgress) {
      _stallProgress = progress;
      _stallTicks = 0;
      return;
    }
    _stallTicks++;
    // Stuck at its own end, it is the next one that does not load.
    final duration = _player.duration;
    final atEnd = target == null &&
        _player.playing &&
        idx + 1 < _queueTracks.length &&
        duration != null &&
        duration > Duration.zero &&
        currentPosition.value >= duration - const Duration(seconds: 1);
    if (atEnd && _stallTicks >= stallSeconds) {
      _watchForStall(false);
      await _skipStalled(idx);
    } else if (_stallTicks >= hangSeconds) {
      _watchForStall(false);
      await _failStuck(idx, asked: target != null);
    }
  }

  /// Offline and out of audio: wait on this item, or on the next one if this
  /// one has played to its end.
  Future<void> _waitHere() async {
    final idx = _currentQueueIndex();
    if (idx < 0) return;
    final next = _pendingTarget == null ? _holdPoint(idx).$1 : idx;
    _startWaiting();
    if (next != idx) {
      _navTarget = next;
      _navAt = now();
      await _seekNative(Duration.zero, index: next);
    }
  }

  /// A load that never answered counts as failed, by the same rules as an
  /// error. [asked] when Next or Previous was still on its way to [idx].
  Future<void> _failStuck(int idx, {required bool asked}) async {
    final gen = _loadGeneration;
    final offline = await _isOffline();
    if (gen != _loadGeneration || !_isQueueActive) return;
    if (_isDrop(offline)) {
      _holdForNetwork(asked ? (idx, Duration.zero) : _holdPoint(idx));
      return;
    }
    final played = !asked && _currentPlayed;
    if (!played) _failures++;
    final backward = _goingBack && !played;
    final target = backward ? idx - 1 : idx + 1;
    if (target < 0 ||
        target >= _queueTracks.length ||
        _failures > maxConsecutiveErrors) {
      _showLoadError();
      return;
    }
    _skipOrigin ??= asked ? (idx, Duration.zero) : _holdPoint(idx);
    await _openAt(target, backward: backward);
  }

  Future<void> _skipStalled(int idx) async {
    final gen = _loadGeneration;
    final offline = await _isOffline();
    if (gen != _loadGeneration || !_isQueueActive) return;
    if (_isDrop(offline)) {
      _holdForNetwork((idx + 1, Duration.zero));
      return;
    }
    _skipOrigin ??= (idx + 1, Duration.zero);
    await _openAt(idx + 1);
  }

  void _clearQueueState() {
    _isQueueActive = false;
    _finishOpening();
    _wantsPlay = false;
    _queueTracks = const [];
    _failures = 0;
    _skipOrigin = null;
    _awaitingNetwork = false;
    _waiting = false;
    _heldSince = null;
    _cancelResume();
    _navTarget = null;
    _watchForStall(false);
    _mutationGeneration++;
    hasNext.value = false;
    hasPrevious.value = false;
    currentQueueKey.value = null;
  }

  void _syncHasNextPrevious() {
    if (!_isQueueActive || _queueTracks.isEmpty) {
      hasNext.value = false;
      hasPrevious.value = false;
      return;
    }
    final idx = _currentQueueIndex();
    if (idx < 0 || idx >= _queueTracks.length) {
      hasNext.value = false;
      hasPrevious.value = false;
      return;
    }
    hasNext.value = idx + 1 < _queueTracks.length;
    hasPrevious.value = idx > 0;
  }

  String _resolveMockUrl(String audioPath) {
    if (audioPath.contains('mock.local')) {
      debugPrint('[AudioPlaybackService] Using sample audio for mock URL: $audioPath');
      return 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3';
    }
    return audioPath;
  }

  AudioSource _buildQueueAudioSource(QueueTrack track) {
    final resolvedUrl = _resolveMockUrl(track.url);
    final artist = track.artist.isNotEmpty ? track.artist : tr('common.nitnem');
    final tag = MediaItem(
      id: 'shabad_${track.key}',
      title: track.title,
      artist: artist,
      artUri: track.artUri,
    );
    if (resolvedUrl.startsWith('http://') || resolvedUrl.startsWith('https://')) {
      final uri = Uri.tryParse(resolvedUrl);
      if (uri == null || uri.host.isEmpty) {
        return AudioSource.uri(Uri(scheme: 'invalid'), tag: tag);
      }
      if (uri.path.endsWith('.m3u8') || uri.path.endsWith('.mpd')) {
        return AudioSource.uri(uri, tag: tag);
      }
      return ProgressiveAudioSource(uri, tag: tag, retryOnNetworkError: true);
    }
    if (resolvedUrl.startsWith('/')) {
      return AudioSource.file(resolvedUrl, tag: tag);
    }
    final uri = Uri.tryParse(resolvedUrl);
    if (uri == null) {
      return AudioSource.uri(Uri(scheme: 'invalid'), tag: tag);
    }
    return AudioSource.uri(uri, tag: tag);
  }

  Future<bool> loadAudio({
    required String audioPath,
    required bool isLocalFile,
    required String title,
    required Uri? artworkUri,
    String? contentId,
    String? artist,
    bool isLive = false,
  }) async {
    final gen = ++_loadGeneration;
    _userActionGeneration++;
    _clearQueueState();
    _heard = null;
    final contentKey = contentId ?? audioPath;

    try {
      if (audioPath.contains('mock.local')) {
        audioPath = _resolveMockUrl(audioPath);
        isLocalFile = false;
      }

      if (audioPath.isEmpty) {
        return false;
      }

      // Stop any previous audio before loading the new source so it never auto-plays.
      errorTextKey.value = null;
      isCompleted.value = false;
      this.isLive.value = isLive;
      currentArtist.value = artist != null && artist.isNotEmpty
          ? artist
          : tr('common.nitnem');
      isBuffering.value = true;
      await _player.stop();
      await _settlePendingLoad();
      if (gen != _loadGeneration) return false;
      currentPosition.value = Duration.zero;
      totalDuration.value = Duration.zero;

      if (isLive && playbackSpeed.value != 1.0) {
        playbackSpeed.value = 1.0;
        try {
          await _player.setSpeed(1.0);
        } catch (_) {
          // Ignore on players/fakes that don't support setSpeed while idle.
        }
      }

      final tag = MediaItem(
        id: 'prayer_$contentKey',
        title: title,
        artist: currentArtist.value,
        artUri: artworkUri,
      );

      final AudioSource audioSource;
      if (audioPath.startsWith('http://') || audioPath.startsWith('https://')) {
        audioSource = AudioSource.uri(Uri.parse(audioPath), tag: tag);
      } else if (isLocalFile || audioPath.startsWith('/') || File(audioPath).existsSync()) {
        audioSource = AudioSource.file(audioPath, tag: tag);
      } else if (audioPath.startsWith('asset://')) {
        final cleanPath = audioPath.replaceFirst('asset:///', '').replaceFirst('asset://', '');
        audioSource = AudioSource.asset(cleanPath, tag: tag);
      } else if (audioPath.startsWith('assets/')) {
        audioSource = AudioSource.asset(audioPath, tag: tag);
      } else {
        audioSource = AudioSource.asset('assets/$audioPath', tag: tag);
      }

      final duration = await _player.setAudioSource(audioSource);
      if (gen != _loadGeneration) return false;

      _currentContentKey = contentKey;
      isBuffering.value = false;
      if (!isLive) {
        if (duration != null) {
          totalDuration.value = duration;
        } else if (_player.duration != null) {
          totalDuration.value = _player.duration!;
        }
      }
      return true;
    } catch (e) {
      debugPrint('Error loading audio in service ($audioPath): $e');
      if (gen == _loadGeneration) {
        _currentContentKey = null;
        isBuffering.value = false;
        errorTextKey.value = 'player.error_load';
      }
      return false;
    }
  }

  /// Loads a native [just_audio] playlist without calling [AudioPlayer.stop]
  /// so background/lock-screen playback transitions seamlessly.
  Future<bool> loadQueue(
    List<QueueTrack> tracks, {
    required int startIndex,
    Duration initialPosition = Duration.zero,
    bool autoPlay = false,
  }) {
    if (tracks.isEmpty) return Future<bool>.value(false);
    final index = startIndex.clamp(0, tracks.length - 1);
    // Reloading the item that was waiting for the internet continues it.
    if (isWaitingForNetwork &&
        initialPosition == Duration.zero &&
        tracks[index].key == _currentContentKey) {
      initialPosition = currentPosition.value;
    } else {
      _heldSince = null;
    }
    _userActionGeneration++;
    _failures = 0;
    _skipOrigin = null;
    _wantsPlay = autoPlay;
    _isQueueActive = true;
    _queueTracks = List<QueueTrack>.from(tracks);
    return _openAt(
      index,
      initialPosition: initialPosition,
    );
  }

  Future<void> _stopPlayer() async {
    _stops++;
    try {
      await _player.stop().timeout(nativeTimeout);
    } catch (e) {
      debugPrint('Failed to stop audio: $e');
    } finally {
      _stops--;
    }
  }

  /// Two native loads must never overlap: just_audio then fails the newer one,
  /// and every one after it, with "Loading interrupted". Stopping the older
  /// load ends it at once.
  Future<void> _settlePendingLoad() async {
    final pending = _pendingLoad;
    if (pending == null) return;
    await _stopPlayer();
    await pending.timeout(nativeTimeout, onTimeout: () {});
    if (identical(pending, _pendingLoad)) _pendingLoad = null;
  }

  /// The one way to open a queue item: a fresh native load at [startIndex].
  /// Used for taps, errors, stalls and, when the player cannot seek, for Next,
  /// Previous and Retry. The newest call wins; older ones return silently.
  /// Broken items are skipped forwards, or backwards when [backward].
  Future<bool> _openAt(
    int startIndex, {
    Duration initialPosition = Duration.zero,
    bool backward = false,
  }) async {
    final gen = ++_loadGeneration;
    _mutationGeneration++;
    _heard = null;
    _isLoadingQueue = true;
    _awaitingNetwork = false;
    _waiting = false;
    _cancelResume();
    _opening ??= Completer<void>();
    _navTarget = null;
    _watchForStall(false);
    final tracks = _queueTracks;
    final sources = tracks.map(_buildQueueAudioSource).toList();
    final savedSpeed = playbackSpeed.value;
    var index = startIndex;
    var retried = false;

    // Title, artist and Next/Previous follow the item being opened, so the app
    // always names the same shabad as the notification.
    void show() {
      final track = tracks[index];
      errorTextKey.value = null;
      isCompleted.value = false;
      isLive.value = false;
      isBuffering.value = true;
      _currentPlayed = false;
      _goingBack = backward;
      if (track.key != _currentContentKey) {
        totalDuration.value = Duration.zero;
        _seekDebounce?.cancel();
      }
      _currentContentKey = track.key;
      currentArtist.value =
          track.artist.isNotEmpty ? track.artist : tr('common.nitnem');
      currentPosition.value =
          index == startIndex ? initialPosition : Duration.zero;
      hasNext.value = index + 1 < tracks.length;
      hasPrevious.value = index > 0;
      currentQueueKey.value = track.key;
    }

    show();
    while (true) {
      await _settlePendingLoad();
      if (gen != _loadGeneration) return false;
      show();

      try {
        final source = sources[index];
        if (source is UriAudioSource && source.uri.scheme == 'invalid') {
          throw FormatException('Invalid audio URL', tracks[index].url);
        }
        final load = _player.setAudioSources(
          sources,
          initialIndex: index,
          initialPosition:
              index == startIndex ? initialPosition : Duration.zero,
        );
        late final Future<void> pending;
        void done() {
          if (identical(pending, _pendingLoad)) _pendingLoad = null;
        }

        pending = load.then<void>((_) => done(), onError: (Object _) => done());
        _pendingLoad = pending;
        final duration = await load.timeout(loadTimeout);
        if (gen != _loadGeneration) return false;

        _finishOpening();
        _skipOrigin = null;
        isBuffering.value = false;
        final length = duration ?? _player.duration;
        if (length != null) totalDuration.value = length;
        if (savedSpeed != 1.0) {
          playbackSpeed.value = savedSpeed;
          unawaited(_player.setSpeed(savedSpeed).catchError((Object _) {}));
        }
        // Read the intent now, so a Pause during the load keeps it paused.
        if (_wantsPlay) _startPlaying();
        // Still buffering: no new state event will restart the watch.
        _watchForStall(_player.processingState == ProcessingState.buffering);
        return true;
      } catch (e) {
        debugPrint('Error loading queue track (${tracks[index].key}): $e');
        if (gen != _loadGeneration) return false;
        // Something else cut this load off. Reset and try the same item once.
        if (e is PlayerInterruptedException && !retried) {
          retried = true;
          await _stopPlayer();
          continue;
        }
        final position =
            index == startIndex ? initialPosition : Duration.zero;
        final offline = e is FormatException ? false : await _isOffline();
        if (gen != _loadGeneration) return false;
        if (_isDrop(offline)) {
          _holdForNetwork(_skipOrigin ?? (index, position));
          return false;
        }
        final target = backward ? index - 1 : index + 1;
        if (++_failures <= maxConsecutiveErrors &&
            target >= 0 &&
            target < tracks.length) {
          _skipOrigin ??= (index, position);
          index = target;
          retried = false;
          continue;
        }
        _showLoadError();
        return false;
      }
    }
  }

  /// Replaces only the upcoming items after the currently playing index inside
  /// the native playlist without interrupting playback.
  Future<bool> replaceUpcoming(
    List<QueueTrack> upcoming, {
    String? expectedKey,
  }) {
    final loadGen = _loadGeneration;
    final mutGen = ++_mutationGeneration;
    final completer = Future<bool>.sync(() async {
      await _queueOpTail;
      await _restFuture;
      await _opening?.future.timeout(loadTimeout, onTimeout: () {});
      if (loadGen != _loadGeneration || mutGen != _mutationGeneration) {
        return false;
      }
      if (!_isQueueActive || _isLoadingQueue || _queueTracks.isEmpty) {
        return false;
      }
      if (_player.processingState == ProcessingState.idle) {
        return false;
      }
      final startIndex = _currentQueueIndex();
      if (startIndex < 0 || startIndex >= _queueTracks.length) {
        return false;
      }
      final activeKey = _queueTracks[startIndex].key;
      if (expectedKey != null && activeKey != expectedKey) {
        return false;
      }

      if (_pendingTarget != null) return false;

      final removeStart = startIndex + 1;
      final removeEnd = _queueTracks.length;
      final currentUpcoming = _queueTracks.sublist(removeStart);
      if (listEquals(currentUpcoming, upcoming)) {
        _syncHasNextPrevious();
        return true;
      }

      final newSources = upcoming.map(_buildQueueAudioSource).toList();
      _editing++;
      try {
        if (removeStart < removeEnd) {
          await _player
              .removeAudioSourceRange(removeStart, removeEnd)
              .timeout(nativeTimeout);
          if (loadGen != _loadGeneration) return false;
          _queueTracks = _queueTracks.sublist(0, removeStart);
        }

        if (newSources.isNotEmpty) {
          if (loadGen != _loadGeneration ||
              mutGen != _mutationGeneration ||
              !_isQueueActive ||
              (_player.currentIndex ?? startIndex) != startIndex) {
            _syncHasNextPrevious();
            return false;
          }
          await _player.addAudioSources(newSources).timeout(nativeTimeout);
          if (loadGen != _loadGeneration) return false;
          _queueTracks = [..._queueTracks, ...upcoming];
        }

        _syncHasNextPrevious();
        return true;
      } finally {
        _editing--;
      }
    });

    final result = completer.catchError((Object e) {
      debugPrint('Failed to update the upcoming queue: $e');
      return false;
    });
    _queueOpTail = result.then<void>((_) {});
    return result;
  }

  /// Goes to the last of [through], the queue from its first item to the one
  /// wanted, adding what the native playlist does not hold. The target counts
  /// from this call on, so quick taps each move one further.
  Future<void> skipTo(List<QueueTrack> through, {bool autoPlay = false}) {
    if (!_isQueueActive || through.isEmpty) return Future<void>.value();
    if (_editing > 0 || _missingFrom(through) < through.length) {
      final state = _player.processingState;
      if (_isLoadingQueue ||
          state == ProcessingState.idle ||
          state == ProcessingState.loading ||
          (errorTextKey.value != null && !_waiting)) {
        // Opened afresh below, from this list.
        if (_missingFrom(through) < through.length) {
          _queueTracks = List<QueueTrack>.from(through);
        }
      } else {
        _addThrough(through);
      }
    }
    return _goTo(through.length - 1, autoPlay: autoPlay);
  }

  /// The first place where the native playlist differs from [through].
  int _missingFrom(List<QueueTrack> through) {
    var i = 0;
    while (i < through.length &&
        i < _queueTracks.length &&
        _queueTracks[i].key == through[i].key) {
      i++;
    }
    return i;
  }

  void _addThrough(List<QueueTrack> through) {
    final loadGen = _loadGeneration;
    // Stops an older edit from trimming the list again.
    _mutationGeneration++;
    late final Future<void> edit;
    edit = _queueOpTail.then((_) async {
      if (loadGen != _loadGeneration) return;
      final from = _missingFrom(through);
      if (from >= through.length || from <= _currentQueueIndex()) return;
      if (from < _queueTracks.length) {
        await _player
            .removeAudioSourceRange(from, _queueTracks.length)
            .timeout(nativeTimeout);
        if (loadGen != _loadGeneration) return;
        _queueTracks = _queueTracks.sublist(0, from);
      }
      final added = through.sublist(from);
      await _player
          .addAudioSources(added.map(_buildQueueAudioSource).toList())
          .timeout(nativeTimeout);
      if (loadGen != _loadGeneration) return;
      _queueTracks = [..._queueTracks, ...added];
    }).catchError((Object e) {
      debugPrint('Failed to extend the queue: $e');
    }).whenComplete(() {
      if (identical(_adding, edit)) _adding = null;
    });
    _adding = edit;
    _queueOpTail = edit;
  }

  /// Moves to the next track in the active native playlist.
  Future<void> next() {
    if (!_isQueueActive) return Future<void>.value();
    final idx = _pendingTarget ?? _currentQueueIndex();
    if (idx < 0 || idx + 1 >= _queueTracks.length) return Future<void>.value();
    return _goTo(idx + 1);
  }

  /// Restarts the current track if past 3s or on the first track; otherwise
  /// moves to the previous track in the native playlist.
  Future<void> previous() {
    if (!_isQueueActive) return Future<void>.value();
    final idx = _pendingTarget ?? _currentQueueIndex();
    if (idx < 0) return Future<void>.value();
    final restart = idx == 0 ||
        (_pendingTarget == null &&
            currentPosition.value >= previousRestartThreshold);
    return _goTo(restart ? idx : idx - 1);
  }

  /// Seeks when the native player can; otherwise loads afresh. Never queued
  /// behind an earlier tap, so a seek that never completes blocks nothing.
  Future<void> _goTo(int target, {bool autoPlay = false}) async {
    _userActionGeneration++;
    _failures = 0;
    _skipOrigin = null;
    // The user has moved on; the next item gets the normal rules, or a new
    // wait window.
    _heldSince = _waiting ? now() : null;
    final state = _player.processingState;
    final failed = errorTextKey.value != null && !_waiting;
    if (_isLoadingQueue ||
        failed ||
        state == ProcessingState.idle ||
        state == ProcessingState.loading) {
      if (autoPlay || _isLoadingQueue || failed) _wantsPlay = true;
      await _openAt(target, backward: target < _currentQueueIndex());
      return;
    }
    isCompleted.value = false;
    final restart = target == _currentQueueIndex() && _pendingTarget == null;
    if (restart) {
      _goingBack = false;
    } else {
      _goingBack = target < (_pendingTarget ?? _currentQueueIndex());
      _navTarget = target;
      _navAt = now();
    }
    final adding = _adding;
    if (!restart && adding != null) {
      final gen = _loadGeneration;
      await adding;
      // A later tap goes there itself.
      if (gen != _loadGeneration || _navTarget != target) return;
      _navAt = now();
    }
    await _seekNative(Duration.zero, index: restart ? null : target);
    // The seek can return before the player reports the new item. Until it
    // does, the next tap counts from this target.
    if (_navTarget == target && _player.currentIndex == target) {
      _navTarget = null;
    }
  }

  Future<void> _seekNative(Duration position, {int? index}) async {
    try {
      await _player.seek(position, index: index).timeout(nativeTimeout);
    } catch (e) {
      debugPrint('Seek did not finish: $e');
    }
  }

  Future<void> togglePlayback() async {
    if (_player.playing || isResumePending) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> play() async {
    _userActionGeneration++;
    _wantsPlay = true;
    if (_waiting) {
      _heldSince = now();
      _startPlaying();
      _syncWaiting();
      return;
    }
    final idx = _isQueueActive ? _currentQueueIndex() : -1;
    final idle = _player.processingState == ProcessingState.idle;
    if (idx >= 0 &&
        (_awaitingNetwork ||
            (idle && !_isLoadingQueue) ||
            (errorTextKey.value != null &&
                _player.processingState == ProcessingState.buffering))) {
      // A Play after the wait window starts a new one.
      if (!_inDrop) _heldSince = null;
      _failures = 0;
      _skipOrigin = null;
      // After an error it starts over; otherwise from the place shown.
      final keep = _awaitingNetwork || errorTextKey.value == null;
      await _openAt(idx,
          initialPosition: keep ? currentPosition.value : Duration.zero);
      return;
    }
    // A stopped prayer reloads at the player's own position, which can be old.
    if (idle &&
        !_isQueueActive &&
        !isLive.value &&
        _currentContentKey != null &&
        errorTextKey.value == null) {
      await _seekNative(
          isCompleted.value ? Duration.zero : currentPosition.value);
    }
    if (!isLive.value && _player.processingState == ProcessingState.completed) {
      await _seekNative(Duration.zero);
    }
    errorTextKey.value = null;
    isCompleted.value = false;
    _startPlaying();
  }

  void _startPlaying() {
    unawaited(
      _player.play().catchError((Object e) {
        debugPrint('Error playing audio stream: $e');
        isBuffering.value = false;
        errorTextKey.value = 'player.error_play';
      }),
    );
  }

  Future<void> pause() {
    _wantsPlay = false;
    _cancelResume();
    return _player.pause();
  }

  Future<void> stopAndClear() async {
    _loadGeneration++;
    _userActionGeneration++;
    _clearQueueState();
    _currentContentKey = null;
    isCompleted.value = false;
    isBuffering.value = false;
    isLive.value = false;
    errorTextKey.value = null;
    currentArtist.value = '';
    await _player.stop();
    currentPosition.value = Duration.zero;
    totalDuration.value = Duration.zero;
  }

  void seek(Duration position) {
    if (isLive.value) return;
    _userActionGeneration++;
    isCompleted.value = false;
    _noteSeek(position);
    if (_keepsPosition) currentPosition.value = position;
    _player.seek(position);
  }

  void _noteSeek(Duration position) {
    final key = _currentContentKey;
    if (key != null) _heard = (key, position);
  }

  /// Whether the player cannot report a seek, so it is noted here.
  bool get _keepsPosition =>
      _awaitingNetwork || _player.processingState == ProcessingState.idle;

  void seekToWithDebounce(Duration position) {
    if (isLive.value) return;
    _userActionGeneration++;
    isCompleted.value = false;
    _noteSeek(position);
    _player.seek(position);
    if (_keepsPosition) currentPosition.value = position;
    _seekDebounce?.cancel();
    _seekDebounce = Timer(const Duration(milliseconds: 250), () {
      currentPosition.value = position;
    });
  }

  void skipForward() {
    if (isLive.value) return;
    seekToWithDebounce(currentPosition.value + const Duration(seconds: 10));
  }

  void skipBackward() {
    if (isLive.value) return;
    final candidate = currentPosition.value - const Duration(seconds: 10);
    seekToWithDebounce(candidate.isNegative ? Duration.zero : candidate);
  }

  void changePlaybackSpeed(double speed) {
    if (isLive.value) return;
    playbackSpeed.value = speed;
    _player.setSpeed(speed);
  }

  @override
  void onClose() {
    _seekDebounce?.cancel();
    _stallTimer?.cancel();
    _resumeTimer?.cancel();
    for (final sub in _subs) {
      sub.cancel();
    }
    super.onClose();
  }
}
