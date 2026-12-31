import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:just_audio/just_audio.dart';

import '../models/content_item.dart';
import '../services/audio_playback_service.dart';
import '../services/localization_service.dart';
import '../services/shared_prefs_service.dart';
import 'kirtan_queue_controller.dart';
import 'settings_controller.dart';

class PrayerNavArgs {
  final String title;
  final String? gurmukhiTitle;
  final String audioPath;
  final String transcriptPath;
  final bool audioIsLocalFile;
  final bool transcriptIsLocalFile;
  final ContentItem? contentItem;
  final String? currentLang;
  final bool isOnlineAudio;
  final bool isLiveStream;
  final String? artist;
  final String? sourceName;
  final bool autoPlay;

  const PrayerNavArgs({
    required this.title,
    this.gurmukhiTitle,
    required this.audioPath,
    required this.transcriptPath,
    this.audioIsLocalFile = false,
    this.transcriptIsLocalFile = false,
    this.contentItem,
    this.currentLang,
    this.isOnlineAudio = false,
    this.isLiveStream = false,
    this.artist,
    this.sourceName,
    this.autoPlay = false,
  });

  /// The title in the current app language. [title] is only what it was when
  /// the player was opened.
  String get displayTitle {
    final localized =
        contentItem?.titles.getForLanguage(LocalizationService.languageCode);
    return localized == null || localized.isEmpty ? title : localized;
  }
}

class MiniPlayerController extends GetxController with WidgetsBindingObserver {
  static const _kBgPlay = 'mini_player_bg_play';

  final RxBool isActive = false.obs;
  final RxString prayerTitle = ''.obs;
  final RxString subtitle = ''.obs;
  final RxString thumbnailUrl = ''.obs;
  final RxBool isPlaying = false.obs;
  final RxBool isBuffering = false.obs;
  final RxBool isLive = false.obs;
  final RxBool isOnlineAudio = false.obs;
  final Rx<Duration> position = Duration.zero.obs;
  final Rx<Duration> totalDuration = Duration.zero.obs;
  final RxBool allowBackgroundPlay = true.obs;
  final RxBool isExpanded = false.obs;
  final RxDouble expandProgress = 0.0.obs;
  final RxBool hasPlayedEnough = false.obs;

  AnimationController? animationController;

  final Rxn<PrayerNavArgs> _navArgs = Rxn<PrayerNavArgs>();
  PrayerNavArgs? get navArgs => _navArgs.value;

  String get displayTitle => navArgs?.displayTitle ?? prayerTitle.value;

  /// Whether a prayer's reading page fills the screen. False when it is
  /// collapsed to the mini player, and for the online stream player.
  bool get isPrayerPageOpen {
    final args = _navArgs.value;
    return isExpanded.value && args != null && !args.isOnlineAudio;
  }

  late final AudioPlayer _player;
  final List<StreamSubscription<dynamic>> _subs = [];

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    _player = Get.find<AudioPlayer>();
    everAll([isExpanded, _navArgs], (_) => _notifyPrayerPageOpen());

    _subs.add(_player.playingStream.listen((v) => isPlaying.value = v));
    _subs.add(_player.positionStream.listen((v) {
      // Stopped from the notification, the player can report an old position.
      if (!_player.playing &&
          _player.processingState == ProcessingState.idle &&
          _navArgs.value != null) {
        return;
      }
      position.value = v;
      if (_navArgs.value != null &&
          _player.playing &&
          v.inMilliseconds >= 1000 &&
          !hasPlayedEnough.value) {
        markPlayedMoreThan1Sec();
      }
    }));
    _subs.add(_player.durationStream.listen((v) {
      if (v != null && !isLive.value) totalDuration.value = v;
    }));
    if (Get.isRegistered<AudioPlaybackService>()) {
      final playbackService = Get.find<AudioPlaybackService>();
      isBuffering.value = playbackService.isBuffering.value;
      _subs.add(playbackService.isBuffering.listen((v) => isBuffering.value = v));
      // The place kept by the service while the player is stopped.
      _subs.add(playbackService.currentPosition.listen((v) {
        if (_player.processingState == ProcessingState.idle &&
            _navArgs.value != null) {
          position.value = v;
        }
      }));
    }

    allowBackgroundPlay.value =
        SharedPrefsService.instance.getBool(_kBgPlay) ?? true;
  }

  void _notifyPrayerPageOpen() {
    if (Get.isRegistered<SettingsController>()) {
      Get.find<SettingsController>().setPrayerPageOpen(isPrayerPageOpen);
    }
  }

  bool _isSamePrayer(PrayerNavArgs a, PrayerNavArgs b) {
    final aId = a.contentItem?.id;
    final bId = b.contentItem?.id;
    if (aId != null && bId != null) {
      return aId == bId && a.currentLang == b.currentLang;
    }
    return a.title == b.title &&
        a.audioPath == b.audioPath &&
        a.currentLang == b.currentLang;
  }

  void setCurrentPrayer({
    required String title,
    required bool hasAudio,
    required PrayerNavArgs navArgs,
    String? thumbnailUrl,
  }) {
    final existing = _navArgs.value;
    if (existing != null && _isSamePrayer(existing, navArgs)) {
      prayerTitle.value = title;
      this.thumbnailUrl.value = thumbnailUrl ?? '';
      _navArgs.value = navArgs;
      return;
    }

    // Switching to a different prayer: stop any previous playback first.
    if (existing != null) {
      if (Get.isRegistered<AudioPlaybackService>()) {
        Get.find<AudioPlaybackService>().stopAndClear();
      } else {
        _player.stop();
      }
      position.value = Duration.zero;
      totalDuration.value = Duration.zero;
    }

    prayerTitle.value = title;
    subtitle.value = navArgs.isLiveStream
        ? (navArgs.artist ?? navArgs.sourceName ?? '')
        : (navArgs.artist ?? '');
    isLive.value = navArgs.isLiveStream;
    isOnlineAudio.value = navArgs.isOnlineAudio;
    this.thumbnailUrl.value = thumbnailUrl ?? '';
    _navArgs.value = navArgs;
    hasPlayedEnough.value = false;
    // Don't show mini-player bar until audio playback reaches > 1 sec
    isActive.value = false;
  }

  void updateLoadedNavArgs(PrayerNavArgs navArgs) {
    _navArgs.value = navArgs;
  }

  /// Updates mini-player metadata when the kirtan queue advances to another
  /// track without stopping audio or resetting visibility/expansion flags.
  void updateQueueTrack({
    required String title,
    required String subtitle,
    required String thumbnailUrl,
    required PrayerNavArgs navArgs,
  }) {
    prayerTitle.value = title;
    this.subtitle.value = subtitle;
    this.thumbnailUrl.value = thumbnailUrl;
    isLive.value = navArgs.isLiveStream;
    isOnlineAudio.value = navArgs.isOnlineAudio;
    _navArgs.value = navArgs;
  }

  void markPlayedMoreThan1Sec() {
    hasPlayedEnough.value = true;
    isActive.value = true;
  }

  void expand() {
    isExpanded.value = true;
    if (animationController != null) {
      animationController!.animateTo(
        1.0,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    } else {
      expandProgress.value = 1.0;
    }
  }

  void collapse() {
    isExpanded.value = false;
    if (!hasPlayedEnough.value) {
      isActive.value = false;
    }
    if (animationController != null) {
      animationController!.animateTo(
        0.0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    } else {
      expandProgress.value = 0.0;
    }
  }

  void toggleExpand() {
    if (isExpanded.value) {
      collapse();
    } else {
      expand();
    }
  }

  void dismiss() {
    if (Get.isRegistered<KirtanQueueController>()) {
      Get.find<KirtanQueueController>().clear();
    }
    if (Get.isRegistered<AudioPlaybackService>()) {
      Get.find<AudioPlaybackService>().stopAndClear();
    } else {
      _player.stop();
    }
    hasPlayedEnough.value = false;
    isActive.value = false;
    isBuffering.value = false;
    isLive.value = false;
    isOnlineAudio.value = false;
    position.value = Duration.zero;
    totalDuration.value = Duration.zero;
    prayerTitle.value = '';
    subtitle.value = '';
    thumbnailUrl.value = '';
    _navArgs.value = null;
    collapse();
  }

  void toggleBackgroundPlay() {
    allowBackgroundPlay.value = !allowBackgroundPlay.value;
    SharedPrefsService.instance.setBool(_kBgPlay, allowBackgroundPlay.value);
  }

  /// Whether the Play button offers Pause: playing, or about to by itself.
  bool get showsPause =>
      isPlaying.value ||
      (Get.isRegistered<AudioPlaybackService>() &&
          Get.find<AudioPlaybackService>().isWaitingToResume.value);

  void togglePlayback() {
    if (Get.isRegistered<AudioPlaybackService>()) {
      Get.find<AudioPlaybackService>().togglePlayback();
    } else if (_player.playing) {
      _player.pause();
    } else {
      _player.play();
    }
  }

  String formatDuration(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      if (!allowBackgroundPlay.value) {
        final service = Get.isRegistered<AudioPlaybackService>()
            ? Get.find<AudioPlaybackService>()
            : null;
        if (service != null &&
            (service.isWaitingForNetwork ||
                service.isResumePending ||
                service.isLoading)) {
          // So that audio does not start by itself on a locked phone.
          service.pause();
        } else if (_player.playing) {
          _player.pause();
        }
      }
    }
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final sub in _subs) {
      sub.cancel();
    }
    animationController = null;
    super.onClose();
  }
}

