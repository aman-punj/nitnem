import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:get/get.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../controllers/mini_player_controller.dart';
import '../controllers/streak_controller.dart';
import '../models/content_item.dart';
import '../bindings/di.dart';
import '../models/transcript_segment.dart';
import '../services/local_content_service.dart';
import '../services/localization_service.dart';
import '../services/prayer_completion_tracker.dart';
import '../services/transcript_parser.dart';
import '../services/transcript_sync_engine.dart';
import '../services/transcript_sync_service.dart';
import '../services/audio_playback_service.dart';
import '../services/cache_service.dart';
import '../services/connectivity_service.dart';
import '../core/design_system/widgets/sacred_snack_bar.dart';

enum PrimaryMode { audio, focus }

enum SyncReturnDirection { up, down }

class PrayerController extends GetxController with WidgetsBindingObserver {
  PrayerController({
    required this.transcriptSyncEngine,
    TranscriptSyncService? syncService,
    LocalContentService? localContentService,
    Future<void>? audioReady,
    StreakController? streakController,
    DateTime Function()? nowProvider,
  })  : _syncService = syncService,
        _localContentService = localContentService,
        _audioReady = audioReady,
        _streakController = streakController,
        _nowProvider = nowProvider ?? DateTime.now;

  final TranscriptSyncEngine transcriptSyncEngine;
  final TranscriptSyncService? _syncService;
  final LocalContentService? _localContentService;
  final Future<void>? _audioReady;
  final StreakController? _streakController;
  final DateTime Function() _nowProvider;

  // Shared singleton player from DI — NOT disposed by this controller.
  late final AudioPlaybackService _playbackService;
  final List<StreamSubscription<dynamic>> _subs = [];
  Uri? _artworkFileUri;

  final ItemScrollController itemScrollController = ItemScrollController();
  final ItemPositionsListener itemPositionsListener = ItemPositionsListener.create();

  final RxString prayerTitle = ''.obs;
  final RxList<TranscriptSegment> segments = <TranscriptSegment>[].obs;
  final RxInt currentSegmentIndex = (-1).obs;
  final RxInt centerFocusIndex = (-1).obs;
  final RxInt selectedIndex = (-1).obs;
  final RxBool isPlaying = false.obs;
  final RxBool isLoading = true.obs;

  /// App text key of the loading step, or empty. Translate it where it is shown.
  final RxString loadingTextKey = ''.obs;

  final Rx<PrimaryMode> primaryMode = PrimaryMode.audio.obs;
  final RxBool hasTimings = false.obs;
  final RxBool hasAudio = false.obs;

  final RxBool isUserSeeking = false.obs;
  final RxBool enableHindi = false.obs;
  final RxBool enableEnglish = false.obs;
  final RxString languageCode = 'pn'.obs;
  final Rx<Duration> currentPosition = Duration.zero.obs;
  final Rx<Duration> totalDuration = Duration.zero.obs;
  final RxDouble playbackSpeed = 1.0.obs;

  final RxBool isHeaderVisible = true.obs;
  final RxBool hasShownSyncWarning = false.obs;
  final RxBool isAutoScrollPaused = false.obs;
  final Rx<SyncReturnDirection> syncReturnDirection = SyncReturnDirection.up.obs;
  static const double _audioTargetAlignment = 0.38;
  Timer? _headerHideTimer;
  Timer? _seekDebounce;
  Timer? _focusCompletionTimer;

  PrayerCompletionTracker? _completionTracker;
  bool _pageMounted = false;
  bool _isExpanded = true;
  bool _appInForeground = true;

  @visibleForTesting
  PrayerCompletionTracker? get completionTracker => _completionTracker;

  bool _contentLoaded = false;
  bool _isLoadingContent = false;
  String? _loadedAudioPath;
  String? _loadedContentKey;
  String? _loadedLang;

  /// Repeats the last [loadContent], for Retry and when the internet returns.
  Future<void> Function()? _reload;
  ContentItem? _item;

  /// Whether there is neither text nor audio to show.
  bool get hasNothingToShow => segments.isEmpty && !hasAudio.value;

  bool get isOffline =>
      Get.isRegistered<ConnectivityService>() &&
      !Get.find<ConnectivityService>().isConnected;

  Future<void> retryLoad() async => _reload?.call();

  AudioPlayer get player => _playbackService.player;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);

    _playbackService = Get.find<AudioPlaybackService>();
    currentPosition.value = _playbackService.currentPosition.value;
    totalDuration.value = _playbackService.totalDuration.value;
    isPlaying.value = _playbackService.isPlaying.value;
    playbackSpeed.value = _playbackService.playbackSpeed.value;

    if (Get.isRegistered<MiniPlayerController>()) {
      final miniCtrl = Get.find<MiniPlayerController>();
      _isExpanded = miniCtrl.isExpanded.value;
      _subs.add(miniCtrl.isExpanded.listen((expanded) {
        _isExpanded = expanded;
        _syncCompletionActivity();
      }));
    }

    _subs.add(_playbackService.currentPosition.listen((position) {
      currentPosition.value = position;
      if (!isUserSeeking.value && primaryMode.value == PrimaryMode.audio && hasTimings.value) {
        _updateCurrentSegment(position);
      }
      if (primaryMode.value == PrimaryMode.audio && hasAudio.value) {
        _completionTracker?.recordAudioProgress(
          position: position,
          total: totalDuration.value,
          completed: _playbackService.isCompleted.value,
          currentSegment: hasTimings.value && currentSegmentIndex.value >= 0
              ? currentSegmentIndex.value
              : null,
        );
        _evaluateCompletion();
      }
    }));
    _subs.add(_playbackService.totalDuration.listen((duration) {
      totalDuration.value = duration;
      _completionTracker?.updateAudioDuration(duration);
      _syncCompletionActivity();
    }));
    _subs.add(_playbackService.isPlaying.listen((playing) {
      isPlaying.value = playing;
      if (playing) {
        _startHeaderHideTimer();
      } else {
        showHeader();
      }
      _syncCompletionActivity();
      _evaluateCompletion();
    }));
    _subs.add(_playbackService.isCompleted.listen((completed) {
      if (completed && primaryMode.value == PrimaryMode.audio && hasAudio.value) {
        _completionTracker?.recordAudioProgress(
          position: currentPosition.value,
          total: totalDuration.value,
          completed: true,
          currentSegment: hasTimings.value && currentSegmentIndex.value >= 0
              ? currentSegmentIndex.value
              : null,
        );
        _evaluateCompletion();
      }
    }));
    _subs.add(_playbackService.playbackSpeed.listen((speed) {
      playbackSpeed.value = speed;
    }));

    itemPositionsListener.itemPositions.addListener(_onScroll);

    if (Get.isRegistered<ConnectivityService>()) {
      _subs.add(Get.find<ConnectivityService>().changes.listen((online) {
        if (online && _pageMounted && hasNothingToShow) retryLoad();
      }));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _appInForeground = state == AppLifecycleState.resumed;
    _syncCompletionActivity();
  }

  void setPageMounted(bool mounted) {
    _pageMounted = mounted;
    if (mounted && primaryMode.value == PrimaryMode.focus && segments.isNotEmpty) {
      _completionTracker?.recordVisibleBounds(
        minVisibleSegment: centerFocusIndex.value >= 0 ? centerFocusIndex.value : 0,
        maxVisibleSegment: centerFocusIndex.value >= 0 ? centerFocusIndex.value : 0,
        sawTop: centerFocusIndex.value <= 2,
      );
    }
    _syncCompletionActivity();
  }

  Future<Uri?> _resolveArtworkUri() async {
    if (_artworkFileUri != null) return _artworkFileUri;
    try {
      final bytes = await rootBundle.load('assets/images/bani_sagar_logo_black_bg.png');
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/bani_sagar_logo_notification.png');
      await file.writeAsBytes(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        flush: true,
      );
      _artworkFileUri = Uri.file(file.path);
      return _artworkFileUri;
    } catch (e) {
      debugPrint('Failed to prepare artwork file: $e');
      return null;
    }
  }

  void _onScroll() {
    if (primaryMode.value == PrimaryMode.focus) {
      _updateCenterFocusIndex();
      _recordVisibleSegmentsForCompletion();
    } else if (isAutoScrollPaused.value) {
      _updateSyncReturnDirection();
    }
    showHeader();
  }

  /// Called when the user manually drags/scrolls the transcript list.
  void onUserScrollStart() {
    if (primaryMode.value != PrimaryMode.audio ||
        !hasTimings.value ||
        currentSegmentIndex.value < 0) {
      return;
    }
    if (!isAutoScrollPaused.value) {
      isAutoScrollPaused.value = true;
    }
    _updateSyncReturnDirection();
  }

  /// Re-engages lyric auto-scroll and jumps back to the active line.
  void resumeAutoScroll() {
    isAutoScrollPaused.value = false;
    final targetIndex = currentSegmentIndex.value;
    if (targetIndex >= 0) {
      _scrollToIndex(targetIndex, force: true);
    }
    showHeader();
  }

  void _updateSyncReturnDirection() {
    if (!isAutoScrollPaused.value || currentSegmentIndex.value < 0) return;
    final positions = itemPositionsListener.itemPositions.value;
    if (positions.isEmpty) return;

    final targetListIndex = currentSegmentIndex.value + 1;
    ItemPosition? targetPos;
    var minVisibleIndex = 1 << 30;
    var maxVisibleIndex = -1;

    for (final pos in positions) {
      if (pos.itemTrailingEdge <= 0.0 || pos.itemLeadingEdge >= 1.0) continue;
      if (pos.index < minVisibleIndex) minVisibleIndex = pos.index;
      if (pos.index > maxVisibleIndex) maxVisibleIndex = pos.index;
      if (pos.index == targetListIndex) {
        targetPos = pos;
      }
    }

    if (targetPos != null) {
      syncReturnDirection.value =
          targetPos.itemLeadingEdge < _audioTargetAlignment
              ? SyncReturnDirection.up
              : SyncReturnDirection.down;
    } else if (minVisibleIndex <= maxVisibleIndex) {
      syncReturnDirection.value = targetListIndex < minVisibleIndex
          ? SyncReturnDirection.up
          : SyncReturnDirection.down;
    }
  }

  void _recordVisibleSegmentsForCompletion() {
    final positions = itemPositionsListener.itemPositions.value;
    if (positions.isEmpty || segments.isEmpty) return;

    var sawTop = false;
    var sawBottom = false;
    var minSeg = segments.length;
    var maxSeg = -1;

    for (final pos in positions) {
      if (pos.itemTrailingEdge <= 0.0 || pos.itemLeadingEdge >= 1.0) continue;
      if (pos.index == 0) {
        sawTop = true;
      } else if (pos.index == segments.length + 1) {
        sawBottom = true;
      } else {
        final segIdx = pos.index - 1;
        if (segIdx < minSeg) minSeg = segIdx;
        if (segIdx > maxSeg) maxSeg = segIdx;
      }
    }

    if (sawTop || sawBottom || maxSeg >= 0) {
      _completionTracker?.recordVisibleBounds(
        minVisibleSegment: minSeg < segments.length ? minSeg : -1,
        maxVisibleSegment: maxSeg,
        sawTop: sawTop,
        sawBottom: sawBottom,
      );
      _evaluateCompletion();
    }
  }

  void showHeader() {
    isHeaderVisible.value = true;
    if (isPlaying.value) {
      _startHeaderHideTimer();
    }
  }

  void _startHeaderHideTimer() {
    _headerHideTimer?.cancel();
    _headerHideTimer = Timer(const Duration(seconds: 5), () {
      if (isPlaying.value) {
        isHeaderVisible.value = false;
      }
    });
  }

  void _updateCenterFocusIndex() {
    final positions = itemPositionsListener.itemPositions.value;
    if (positions.isEmpty) return;

    // Target the 0.4 mark (slightly above middle) for the "magnifying glass"
    const double targetAlignment = 0.4;
    double minDistance = 1.0;
    int closestIndex = -1;

    for (final position in positions) {
      // Skip flower icons (index 0 for top, segments.length + 1 for bottom)
      if (position.index == 0 || position.index == segments.length + 1) continue;

      final center = (position.itemLeadingEdge + position.itemTrailingEdge) / 2;
      final distance = (center - targetAlignment).abs();
      if (distance < minDistance) {
        minDistance = distance;
        closestIndex = position.index - 1;
      }
    }

    if (closestIndex != -1 && closestIndex != centerFocusIndex.value) {
      centerFocusIndex.value = closestIndex;
    }
  }

  /// Listening needs the audio, which may not be downloaded.
  Future<void> _fetchMissingAudio() async {
    if (isOffline) {
      Get.find<ConnectivityService>().showOfflineSnackbar(
        message: tr('offline.play_prayer', {'title': prayerTitle.value}),
      );
      return;
    }
    await retryLoad();
    final ctx = Get.context;
    if (!hasAudio.value && ctx != null && ctx.mounted) {
      showSacredSnackBar(
        ctx,
        tr('player.error_load'),
        icon: Icons.music_off_rounded,
        duration: const Duration(seconds: 3),
      );
    }
  }

  void setPrimaryMode(PrimaryMode mode) {
    if (mode == PrimaryMode.audio && !hasAudio.value && _item != null) {
      unawaited(_fetchMissingAudio());
      return;
    }
    final oldMode = primaryMode.value;
    primaryMode.value = mode;
    isAutoScrollPaused.value = false;

    if (mode == PrimaryMode.audio) {
      if (!hasTimings.value && !hasShownSyncWarning.value) {
        hasShownSyncWarning.value = true;
        final ctx = Get.context;
        if (ctx != null) {
          showSacredSnackBar(
            ctx,
            tr('player.sync_unavailable'),
            icon: Icons.music_off_rounded,
            duration: const Duration(seconds: 3),
          );
        }
      }

      // Sync audio to what was centered in Focus mode
      if (oldMode == PrimaryMode.focus && centerFocusIndex.value != -1 && hasAudio.value && hasTimings.value) {
        final segment = segments[centerFocusIndex.value];
        if (segment.start >= 0) {
          seekToWithDebounce(Duration(milliseconds: (segment.start * 1000).round()));
        }
      }
      _updateCurrentSegment(currentPosition.value);
    } else {
      // Pause audio when entering Focus mode
      if (_playbackService.isPlaying.value) {
        _playbackService.pause();
      }
      // Sync focus to what was playing in Audio mode
      if (currentSegmentIndex.value != -1) {
        centerFocusIndex.value = currentSegmentIndex.value;
        _scrollToCenter(currentSegmentIndex.value);
      } else if (segments.isNotEmpty) {
        // If nothing playing, center the first line
        centerFocusIndex.value = 0;
        _scrollToCenter(0);
      }
    }
    showHeader();
    _syncCompletionActivity();
  }

  void _scrollToCenter(int index) {
    if (!itemScrollController.isAttached || segments.isEmpty) return;
    itemScrollController.scrollTo(
      index: index + 1, // Index 0 is the top flower icon in PrayerPage
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeInOutCubic,
      alignment: 0.4, // Slightly above center for better reading position
    );
  }

  int get _cacheGeneration => Get.isRegistered<CacheService>()
      ? Get.find<CacheService>().prayerCacheGeneration
      : 0;
  late int _loadedCacheGeneration = _cacheGeneration;

  /// This controller outlives its page, so after "Clear Cache" it would keep
  /// showing the old transcript instead of the newly downloaded one.
  void _dropContentIfCacheCleared() {
    final generation = _cacheGeneration;
    if (_loadedCacheGeneration == generation) return;
    _loadedCacheGeneration = generation;
    segments.value = []; // The parser returns fixed-length lists.
    currentSegmentIndex.value = -1;
    centerFocusIndex.value = -1;
    _contentLoaded = false;
  }

  Future<void> loadContent({
    required String audioPath,
    required String transcriptPath,
    required bool audioIsLocalFile,
    required bool transcriptIsLocalFile,
    ContentItem? item,
    String? currentLang,
  }) async {
    if (_isLoadingContent) return;
    _item = item;
    _reload = () => loadContent(
          audioPath: audioPath,
          transcriptPath: transcriptPath,
          audioIsLocalFile: audioIsLocalFile,
          transcriptIsLocalFile: transcriptIsLocalFile,
          item: item,
          currentLang: currentLang,
        );
    _dropContentIfCacheCleared();

    final candidateKey = item?.id ??
        (_loadedAudioPath?.isNotEmpty == true ? _loadedAudioPath! : audioPath);

    if (_contentLoaded &&
        segments.isNotEmpty &&
        _loadedLang == currentLang &&
        candidateKey.isNotEmpty &&
        _playbackService.isLoadedFor(_loadedContentKey ?? candidateKey)) {
      isLoading.value = false;
      hasAudio.value = true;
      totalDuration.value = _playbackService.totalDuration.value;
      currentPosition.value = _playbackService.currentPosition.value;
      isPlaying.value = _playbackService.isPlaying.value;
      _syncCompletionActivity();
      return;
    }

    _isLoadingContent = true;
    isLoading.value = true;
    loadingTextKey.value = 'player.loading_prayer';

    try {
      // Ensure JustAudioBackground initialization completed before player setup.
      await (_audioReady ?? DependencyInjection.audioBackgroundReady);

      String finalAudioPath = audioPath;
      String finalTranscriptPath = transcriptPath;
      bool finalAudioIsLocal = audioIsLocalFile;
      bool finalTranscriptIsLocal = transcriptIsLocalFile;

      // Verify file existence
      if (finalAudioIsLocal && !(await File(finalAudioPath).exists())) {
        finalAudioPath = '';
        finalAudioIsLocal = false;
      }
      if (finalTranscriptIsLocal && !(await File(finalTranscriptPath).exists())) {
        finalTranscriptPath = '';
        finalTranscriptIsLocal = false;
      }

      // 1. Check if we need to sync first
      if (item != null && _syncService != null && _localContentService != null) {
        if (!isOffline &&
            (finalAudioPath.isEmpty || finalTranscriptPath.isEmpty)) {
          loadingTextKey.value = 'player.downloading_prayer';
          await _syncService.syncContent(item);

          final localMetadata = _localContentService.getSyncMetadata(item.id);
          if (localMetadata != null) {
            finalAudioPath = localMetadata.audioLocalPath ?? '';
            finalTranscriptPath = localMetadata.transcriptPathFor(currentLang) ?? '';
            finalAudioIsLocal = finalAudioPath.isNotEmpty;
            finalTranscriptIsLocal = finalTranscriptPath.isNotEmpty;
          }
        }
      }

      // Fallback: If local audio path is empty, check remote track audio URL directly
      if (!isOffline &&
          finalAudioPath.isEmpty &&
          item != null &&
          item.tracks.isNotEmpty) {
        final track = item.tracks[item.activeTrackId] ?? item.tracks.values.first;
        final remoteUrl = track.audio?.url;
        if (remoteUrl != null && remoteUrl.isNotEmpty) {
          finalAudioPath = remoteUrl;
          finalAudioIsLocal = false;
        }
      }

      // 2. Load Transcript (only if not already loaded for this language)
      if (segments.isEmpty || _loadedLang != currentLang) {
        loadingTextKey.value = 'player.loading_text';
        if (finalTranscriptPath.isNotEmpty) {
          final transcriptContent = finalTranscriptIsLocal
              ? await File(finalTranscriptPath).readAsString()
              : await rootBundle.loadString(finalTranscriptPath);
          segments.value = TranscriptParser.parseJsonString(transcriptContent);
        }
      }

      // 3. Load Audio into the singleton player unless this prayer is already loaded.
      loadingTextKey.value = 'player.loading_audio';
      final resolvedKey = item?.id ?? finalAudioPath;
      bool audioLoaded = resolvedKey.isNotEmpty && _playbackService.isLoadedFor(resolvedKey);

      if (audioLoaded) {
        totalDuration.value = _playbackService.totalDuration.value;
        currentPosition.value = _playbackService.currentPosition.value;
        isPlaying.value = _playbackService.isPlaying.value;
      } else if (finalAudioPath.isNotEmpty) {
        final artUri = await _resolveArtworkUri();
        audioLoaded = await _playbackService.loadAudio(
          audioPath: finalAudioPath,
          isLocalFile: finalAudioIsLocal,
          title: prayerTitle.value,
          artworkUri: artUri,
          contentId: item?.id,
        );
        if (audioLoaded) {
          // Explicitly ensure player stays PAUSED on initial load (NO auto-play)
          await _playbackService.pause();
          totalDuration.value = _playbackService.totalDuration.value;
          currentPosition.value = _playbackService.currentPosition.value;
        }
      }
      hasAudio.value = audioLoaded;

      // 4. Determine Capabilities
      hasTimings.value = segments.any((s) => s.start > 0 || s.end > 0);

      // 5. Default Mode
      isAutoScrollPaused.value = false;
      if (hasAudio.value) {
        primaryMode.value = PrimaryMode.audio;
      } else {
        primaryMode.value = PrimaryMode.focus;
      }

      _loadedAudioPath = finalAudioPath;
      _loadedContentKey = resolvedKey;
      _loadedLang = currentLang;
      _contentLoaded = true;

      _initCompletionTracker(
        prayerId: item?.id.isNotEmpty == true ? item!.id : resolvedKey,
      );
      _syncCompletionActivity();

      // Keep MiniPlayerController's navArgs up to date with resolved paths
      // without resetting active/playback state.
      if (Get.isRegistered<MiniPlayerController>()) {
        Get.find<MiniPlayerController>().updateLoadedNavArgs(
          PrayerNavArgs(
            title: prayerTitle.value,
            audioPath: finalAudioPath,
            transcriptPath: finalTranscriptPath,
            audioIsLocalFile: finalAudioIsLocal,
            transcriptIsLocalFile: finalTranscriptIsLocal,
            contentItem: item,
            currentLang: currentLang,
          ),
        );
      }

    } catch (e) {
      debugPrint('Error in loadContent: $e');
      Get.snackbar(tr('common.error'), tr('player.load_failed'));
    } finally {
      _isLoadingContent = false;
      isLoading.value = false;
      loadingTextKey.value = '';
    }
  }

  void _updateCurrentSegment(Duration position) {
    if (!hasTimings.value) return;

    final index = transcriptSyncEngine.findSegmentIndexByTime(
      segments,
      position.inMilliseconds / 1000.0,
    );
    if (index != -1 && index != currentSegmentIndex.value) {
      currentSegmentIndex.value = index;
      if (isAutoScrollPaused.value) {
        _updateSyncReturnDirection();
      } else {
        _scrollToIndex(index);
      }
    }
  }

  void _scrollToIndex(int index, {bool force = false}) {
    if (!itemScrollController.isAttached) return;
    if (isAutoScrollPaused.value && !force) return;

    final targetIndex = index + 1; // Index 0 is the top flower icon in PrayerPage

    // Keep each active line gently anchored near the reading focal line
    // instead of waiting for it to reach the bottom edge and lurching.
    final positions = itemPositionsListener.itemPositions.value;
    bool isVisible = false;
    if (positions.isNotEmpty) {
      final targetPos = positions.where((p) => p.index == targetIndex).toList();
      if (targetPos.isNotEmpty) {
        isVisible = true;
        final pos = targetPos.first;
        if (!force &&
            (pos.itemLeadingEdge - _audioTargetAlignment).abs() <= 0.03 &&
            pos.itemTrailingEdge <= 0.78) {
          return;
        }
      }
    }

    itemScrollController.scrollTo(
      index: targetIndex,
      duration: Duration(milliseconds: isVisible ? 550 : 700),
      curve: Curves.easeOutCubic,
      alignment: _audioTargetAlignment,
    );
  }

  void seekToWithDebounce(Duration position) {
    if (primaryMode.value == PrimaryMode.focus && !hasAudio.value) return;
    isUserSeeking.value = true;
    isAutoScrollPaused.value = false;
    _playbackService.seek(position);
    _seekDebounce?.cancel();
    _seekDebounce = Timer(const Duration(milliseconds: 250), () {
      _updateCurrentSegment(position);
      isUserSeeking.value = false;
    });
  }

  void onTapSegment(int index) {
    currentSegmentIndex.value = index;
  }

  void onDoubleTapSegment(TranscriptSegment segment, int index) {
    currentSegmentIndex.value = index;
    isAutoScrollPaused.value = false;
    if (hasAudio.value) {
      seekToWithDebounce(Duration(milliseconds: (segment.start * 1000).round()));
    }
    _scrollToIndex(index, force: true);
  }

  void togglePlayback() {
    if (!hasAudio.value) return;
    _playbackService.togglePlayback();
  }

  void skipForward() {
    if (!hasAudio.value) return;
    _playbackService.skipForward();
  }

  void skipBackward() {
    if (!hasAudio.value) return;
    _playbackService.skipBackward();
  }

  void changePlaybackSpeed(double speed) {
    playbackSpeed.value = speed;
    _playbackService.changePlaybackSpeed(speed);
  }

  String formatDuration(Duration duration) {
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  void _initCompletionTracker({required String prayerId}) {
    if (prayerId.isEmpty) return;

    Duration? inferredDuration;
    if (totalDuration.value > Duration.zero) {
      inferredDuration = totalDuration.value;
    } else if (hasTimings.value && segments.isNotEmpty && segments.last.end > 0) {
      inferredDuration = Duration(milliseconds: (segments.last.end * 1000).round());
    }

    if (_completionTracker != null && _completionTracker!.prayerId == prayerId) {
      _completionTracker!.updateSegmentsCount(segments.length);
      if (inferredDuration != null) {
        _completionTracker!.updateAudioDuration(inferredDuration);
      }
      return;
    }

    _completionTracker = PrayerCompletionTracker(
      prayerId: prayerId,
      totalSegments: segments.length,
      audioDuration: inferredDuration,
      nowProvider: _nowProvider,
    );

    if (primaryMode.value == PrimaryMode.focus && segments.isNotEmpty) {
      _completionTracker!.recordVisibleBounds(
        minVisibleSegment: 0,
        maxVisibleSegment: 0,
        sawTop: true,
      );
    }
  }

  void _syncCompletionActivity() {
    final tracker = _completionTracker;
    if (tracker == null) {
      _focusCompletionTimer?.cancel();
      _focusCompletionTimer = null;
      return;
    }

    final isListening = primaryMode.value == PrimaryMode.audio &&
        hasAudio.value &&
        isPlaying.value;
    final isReading = primaryMode.value == PrimaryMode.focus &&
        _pageMounted &&
        _isExpanded &&
        _appInForeground &&
        segments.isNotEmpty;

    tracker.setActive(isListening || isReading);

    _focusCompletionTimer?.cancel();
    _focusCompletionTimer = null;

    if (isReading && !tracker.isCompleted) {
      final remaining = tracker.remainingRequiredTime;
      final delay = remaining > Duration.zero
          ? remaining + const Duration(milliseconds: 50)
          : const Duration(milliseconds: 50);
      _focusCompletionTimer = Timer(delay, _evaluateCompletion);
    }
  }

  void _evaluateCompletion() {
    final tracker = _completionTracker;
    if (tracker == null || tracker.isCompleted) return;
    if (!tracker.checkAndMarkCompleted()) return;

    _focusCompletionTimer?.cancel();
    _focusCompletionTimer = null;

    final streakCtrl = _streakController ??
        (Get.isRegistered<StreakController>() ? Get.find<StreakController>() : null);
    if (streakCtrl == null) return;

    streakCtrl.recordPrayerCompletion(tracker.prayerId).then((result) {
      if (!result.newlyCompletedPrayerToday) return;
      final ctx = Get.context;
      if (ctx == null) return;
      final title = prayerTitle.value.isNotEmpty
          ? prayerTitle.value
          : tr('player.prayer');
      final msg = result.streakIncremented
          ? trCount(
              'player.completed_with_streak',
              result.newStreak,
              {'title': title},
            )
          : tr('player.completed', {'title': title});
      showSacredSnackBar(
        ctx,
        msg,
        icon: Icons.check_circle_outline_rounded,
        duration: const Duration(seconds: 3),
      );
    });
  }

  @override
  void onClose() {
    // Cancel stream subscriptions from this controller instance.
    // Do NOT dispose _player — it is a permanent singleton shared across pages.
    WidgetsBinding.instance.removeObserver(this);
    _completionTracker?.setActive(false);
    for (final sub in _subs) {
      sub.cancel();
    }
    itemPositionsListener.itemPositions.removeListener(_onScroll);
    _seekDebounce?.cancel();
    _headerHideTimer?.cancel();
    _focusCompletionTimer?.cancel();
    super.onClose();
  }
}
