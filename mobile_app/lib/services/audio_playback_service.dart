import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart' show MediaItem;

import 'localization_service.dart';

class AudioPlaybackService extends GetxService {
  late final AudioPlayer _player;
  final List<StreamSubscription<dynamic>> _subs = [];
  Timer? _seekDebounce;

  final RxBool isPlaying = false.obs;
  final RxBool isCompleted = false.obs;
  final RxBool isBuffering = false.obs;
  final RxBool isLive = false.obs;
  final RxString currentArtist = ''.obs;

  /// App text key of the current error. Translate it where it is shown.
  final RxnString errorTextKey = RxnString();
  final Rx<Duration> currentPosition = Duration.zero.obs;
  final Rx<Duration> totalDuration = Duration.zero.obs;
  final RxDouble playbackSpeed = 1.0.obs;

  String? _currentContentKey;
  int _loadGeneration = 0;

  AudioPlayer get player => _player;
  String? get currentContentKey => _currentContentKey;

  bool isLoadedFor(String key) =>
      _currentContentKey != null &&
      _currentContentKey == key &&
      _player.processingState != ProcessingState.idle;

  @override
  void onInit() {
    super.onInit();
    _player = Get.find<AudioPlayer>();

    _subs.add(_player.positionStream.listen((position) {
      currentPosition.value = position;
    }));
    _subs.add(_player.durationStream.listen((duration) {
      // Live streams have no length, even if the player reports one.
      if (duration != null && !isLive.value) {
        totalDuration.value = duration;
      }
    }));
    _subs.add(_player.playingStream.listen((playing) {
      isPlaying.value = playing;
      if (_player.processingState == ProcessingState.completed) {
        isCompleted.value = true;
      }
    }));
    _subs.add(_player.processingStateStream.listen(
      (state) {
        isBuffering.value = state == ProcessingState.loading ||
            state == ProcessingState.buffering;
        if (state == ProcessingState.completed) {
          isCompleted.value = true;
        }
      },
      onError: (Object error) {
        debugPrint('Audio stream processing error: $error');
        isBuffering.value = false;
        errorTextKey.value = 'player.error_interrupted';
      },
    ));
    _subs.add(_player.speedStream.listen((speed) {
      playbackSpeed.value = speed;
    }));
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
    final contentKey = contentId ?? audioPath;

    try {
      if (audioPath.contains('mock.local')) {
        debugPrint('[AudioPlaybackService] Using sample audio for mock URL: $audioPath');
        audioPath = 'https://www.soundhelix.com/examples/mp3/SoundHelix-Song-1.mp3';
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

  Future<void> togglePlayback() async {
    if (_player.playing) {
      await _player.pause();
    } else {
      await play();
    }
  }

  Future<void> play() async {
    if (!isLive.value && _player.processingState == ProcessingState.completed) {
      await _player.seek(Duration.zero);
    }
    errorTextKey.value = null;
    isCompleted.value = false;
    unawaited(
      _player.play().catchError((Object e) {
        debugPrint('Error playing audio stream: $e');
        isBuffering.value = false;
        errorTextKey.value = 'player.error_play';
      }),
    );
  }

  Future<void> pause() => _player.pause();

  Future<void> stopAndClear() async {
    _loadGeneration++;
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
    isCompleted.value = false;
    _player.seek(position);
  }

  void seekToWithDebounce(Duration position) {
    if (isLive.value) return;
    isCompleted.value = false;
    _player.seek(position);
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
    for (final sub in _subs) {
      sub.cancel();
    }
    super.onClose();
  }
}
