import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:just_audio/just_audio.dart' show ProcessingState;

import '../models/content_item.dart';
import '../services/audio_playback_service.dart';
import '../services/localization_service.dart';
import '../services/shared_prefs_service.dart';
import 'home_controller.dart';
import 'language_controller.dart';
import 'mini_player_controller.dart';

/// Owns the logical shabad queue order, shuffle, and auto-play settings,
/// keeping the native [just_audio] playlist inside [AudioPlaybackService] in sync.
class KirtanQueueController extends GetxController {
  static const String kAutoPlayKey = 'kirtan_autoplay';
  static const String kShuffleKey = 'kirtan_shuffle';
  static const int _maxReconcileAttempts = 5;

  final Random _random;
  StreamSubscription<String?>? _queueKeySub;
  Worker? _languageWorker;
  Uri? _lastFallbackArtUri;
  int _settingsGeneration = 0;
  bool _reconciling = false;
  Future<void>? _reconcileFuture;
  bool _needsReconcile = false;
  bool _pendingShuffleRecompute = false;

  KirtanQueueController({Random? random}) : _random = random ?? Random();

  final RxBool autoPlay = true.obs;
  final RxBool shuffle = false.obs;
  final RxList<ContentItem> listOrder = <ContentItem>[].obs;
  final RxList<ContentItem> playOrder = <ContentItem>[].obs;
  final RxInt currentIndex = (-1).obs;
  final RxBool hasNext = false.obs;
  final RxBool hasPrevious = false.obs;

  AudioPlaybackService? get _playbackService =>
      Get.isRegistered<AudioPlaybackService>()
          ? Get.find<AudioPlaybackService>()
          : null;

  ContentItem? get currentItem {
    final idx = currentIndex.value;
    if (idx < 0 || idx >= playOrder.length) return null;
    return playOrder[idx];
  }

  @override
  void onInit() {
    super.onInit();
    autoPlay.value = SharedPrefsService.getBool(kAutoPlayKey, defaultValue: true);
    shuffle.value = SharedPrefsService.getBool(kShuffleKey, defaultValue: false);

    final service = _playbackService;
    if (service != null) {
      _queueKeySub = service.currentQueueKey.listen(_onCurrentQueueKeyChanged);
    }
    if (Get.isRegistered<LanguageController>()) {
      _languageWorker = ever<String>(
        Get.find<LanguageController>().currentLang,
        (_) => _onLanguageChanged(),
      );
    }
  }

  @override
  void onClose() {
    _queueKeySub?.cancel();
    _languageWorker?.dispose();
    super.onClose();
  }

  String _currentLang() => Get.isRegistered<LanguageController>()
      ? Get.find<LanguageController>().currentLang.value
      : LocalizationService.languageCode;

  Uri? _artUriForItem(ContentItem item, {Uri? fallbackArtUri}) {
    final thumb = item.thumbnail;
    if (thumb != null &&
        thumb.startsWith('https://') &&
        !thumb.toLowerCase().endsWith('.svg')) {
      return Uri.tryParse(thumb);
    }
    return fallbackArtUri;
  }

  QueueTrack _toQueueTrack(ContentItem item, {Uri? fallbackArtUri}) {
    final lang = _currentLang();
    final title = item.titles.getForLanguage(lang);
    final artist = (item.artist != null && item.artist!.trim().isNotEmpty)
        ? item.artist!.trim()
        : (item.sourceName ?? tr('stream.gurbani_shabad'));
    return QueueTrack(
      key: item.id,
      url: item.resolvedAudioUrl,
      title: title.isNotEmpty ? title : item.titles.en,
      artist: artist,
      artUri: _artUriForItem(item, fallbackArtUri: fallbackArtUri),
    );
  }

  void _updateNavFlags() {
    final idx = currentIndex.value;
    hasPrevious.value = idx > 0 && playOrder.isNotEmpty;
    hasNext.value = idx >= 0 && idx + 1 < playOrder.length;
  }

  void _onCurrentQueueKeyChanged(String? key) {
    if (key == null || key.isEmpty) return;
    final idx = playOrder.indexWhere((item) => item.id == key);
    if (idx == -1) return;

    final previousIdx = currentIndex.value;
    currentIndex.value = idx;
    _updateNavFlags();

    if (idx != previousIdx) {
      _syncMiniPlayerForItem(playOrder[idx]);
    }

    // Enforce the native upcoming invariant whenever the index changes for any
    // reason (including notification/headset Next or Previous).
    unawaited(_reconcileUpcoming());
  }

  void _onLanguageChanged() {
    final item = currentItem;
    if (item != null) {
      _syncMiniPlayerForItem(item);
    }
    // Refresh upcoming native MediaItem titles without interrupting current playback.
    unawaited(_reconcileUpcoming());
  }

  void _syncMiniPlayerForItem(ContentItem item) {
    if (!Get.isRegistered<MiniPlayerController>()) return;
    final navArgs = HomeController.buildOnlineAudioNavArgs(
      item: item,
      lang: _currentLang(),
      autoPlay: true,
    );
    Get.find<MiniPlayerController>().updateQueueTrack(
      title: navArgs.title,
      subtitle: navArgs.artist ?? navArgs.sourceName ?? '',
      thumbnailUrl: item.thumbnail ?? item.iconUrl ?? '',
      navArgs: navArgs,
    );
  }

  /// Stores the logical queue for the tapped shabad without starting audio,
  /// so the player honours [PrayerNavArgs.autoPlay] on first load.
  void prepareQueue(
    List<ContentItem> items, {
    required ContentItem currentItem,
  }) {
    _settingsGeneration++;
    listOrder.assignAll(items);
    final startListIdx = items.indexWhere((i) => i.id == currentItem.id);
    if (startListIdx == -1) {
      playOrder.assignAll([currentItem]);
      currentIndex.value = 0;
    } else if (shuffle.value && startListIdx + 1 < items.length) {
      final preceding = items.sublist(0, startListIdx);
      final current = items[startListIdx];
      final upcoming = List<ContentItem>.from(items.sublist(startListIdx + 1))
        ..shuffle(_random);
      playOrder.assignAll([...preceding, current, ...upcoming]);
      currentIndex.value = preceding.length;
    } else {
      playOrder.assignAll(items);
      currentIndex.value = startListIdx;
    }
    _updateNavFlags();
  }

  /// Replaces the logical list and upcoming tracks for the already-loaded
  /// shabad without interrupting playback.
  Future<void> updateQueueForCurrentItem(
    List<ContentItem> newItems, {
    required ContentItem currentItem,
  }) async {
    listOrder.assignAll(newItems);
    final service = _playbackService;
    final activeKey = service?.currentContentKey ?? currentItem.id;
    final existingIdx = playOrder.indexWhere((i) => i.id == activeKey);
    final preceding = existingIdx > 0
        ? List<ContentItem>.from(playOrder.sublist(0, existingIdx))
        : const <ContentItem>[];

    final newIdx = newItems.indexWhere((i) => i.id == currentItem.id);
    final List<ContentItem> nextUpcoming;
    if (newIdx == -1) {
      nextUpcoming = const <ContentItem>[];
    } else {
      nextUpcoming = List<ContentItem>.from(newItems.sublist(newIdx + 1));
      if (shuffle.value && nextUpcoming.length > 1) {
        nextUpcoming.shuffle(_random);
      }
    }

    final currentUpcomingIds = existingIdx >= 0
        ? playOrder.sublist(existingIdx + 1).map((i) => i.id).toList()
        : const <String>[];
    final nextUpcomingIds = nextUpcoming.map((i) => i.id).toList();
    if (existingIdx >= 0 && listEquals(currentUpcomingIds, nextUpcomingIds)) {
      return;
    }

    playOrder.assignAll([...preceding, currentItem, ...nextUpcoming]);
    currentIndex.value = preceding.length;
    _updateNavFlags();
    _settingsGeneration++;

    await _reconcileUpcoming();
  }

  /// Loads the prepared queue (or a single-track fallback queue when opened
  /// directly) into the native [just_audio] playlist.
  Future<bool> loadCurrentQueue({
    ContentItem? fallbackItem,
    required String fallbackUrl,
    required String fallbackTitle,
    required String fallbackArtist,
    Uri? artUri,
    required bool autoPlay,
    bool forceReload = false,
    Duration initialPosition = Duration.zero,
  }) async {
    final service = _playbackService;
    if (service == null) return false;
    if (artUri != null) {
      _lastFallbackArtUri = artUri;
    }

    final fallbackKey = fallbackItem?.id ?? fallbackUrl;
    if (!forceReload && service.isLoadedFor(fallbackKey)) {
      return true;
    }

    List<QueueTrack> tracks;
    int startIdx;
    final resolvedArtUri = artUri ?? _lastFallbackArtUri;
    if (playOrder.isNotEmpty &&
        currentIndex.value >= 0 &&
        currentIndex.value < playOrder.length &&
        (fallbackItem == null || playOrder[currentIndex.value].id == fallbackKey)) {
      startIdx = currentIndex.value;
      final effectiveEnd =
          this.autoPlay.value ? playOrder.length : startIdx + 1;
      tracks = playOrder
          .sublist(0, effectiveEnd)
          .map((item) => _toQueueTrack(item, fallbackArtUri: resolvedArtUri))
          .toList();
    } else if (fallbackItem != null) {
      prepareQueue([fallbackItem], currentItem: fallbackItem);
      startIdx = 0;
      tracks = [_toQueueTrack(fallbackItem, fallbackArtUri: resolvedArtUri)];
    } else {
      listOrder.clear();
      playOrder.clear();
      currentIndex.value = -1;
      _updateNavFlags();
      startIdx = 0;
      tracks = [
        QueueTrack(
          key: fallbackKey,
          url: fallbackUrl,
          title: fallbackTitle,
          artist: fallbackArtist,
          artUri: artUri,
        ),
      ];
    }

    final loaded = await service.loadQueue(
      tracks,
      startIndex: startIdx,
      initialPosition: initialPosition,
      autoPlay: autoPlay,
    );
    // Match the previous loadQueue + play() microtask timing so listeners
    // observe isPlaying once loadCurrentQueue completes.
    if (loaded && autoPlay) await Future<void>.value();
    return loaded;
  }

  /// Reloads the current track inside the queue (used by Retry).
  Future<bool> reloadCurrentTrack({
    ContentItem? fallbackItem,
    required String fallbackUrl,
    required String fallbackTitle,
    required String fallbackArtist,
    Uri? artUri,
    required bool autoPlay,
  }) {
    return loadCurrentQueue(
      fallbackItem: fallbackItem,
      fallbackUrl: fallbackUrl,
      fallbackTitle: fallbackTitle,
      fallbackArtist: fallbackArtist,
      artUri: artUri,
      autoPlay: autoPlay,
      forceReload: true,
    );
  }

  Future<void> toggleShuffle() => setShuffle(!shuffle.value);

  Future<void> setShuffle(bool enabled) async {
    final gen = ++_settingsGeneration;
    shuffle.value = enabled;
    await SharedPrefsService.setBool(kShuffleKey, enabled);
    if (gen != _settingsGeneration) {
      _pendingShuffleRecompute = true;
      return;
    }
    await _reconcileUpcoming(shuffleChanged: true);
  }

  Future<void> toggleAutoPlay() => setAutoPlay(!autoPlay.value);

  Future<void> setAutoPlay(bool enabled) async {
    final gen = ++_settingsGeneration;
    autoPlay.value = enabled;
    await SharedPrefsService.setBool(kAutoPlayKey, enabled);
    if (gen != _settingsGeneration) return;
    await _reconcileUpcoming();
  }

  Future<void> _reconcileUpcoming({bool shuffleChanged = false}) async {
    if (_reconciling) {
      _needsReconcile = true;
      _pendingShuffleRecompute |= shuffleChanged;
      await _reconcileFuture;
      return;
    }

    _reconciling = true;
    final completer = Completer<void>();
    _reconcileFuture = completer.future;
    var recomputeShuffle = shuffleChanged;
    try {
      for (var attempt = 0; attempt < _maxReconcileAttempts; attempt++) {
        _needsReconcile = false;
        recomputeShuffle |= _pendingShuffleRecompute;
        _pendingShuffleRecompute = false;

        final service = _playbackService;
        await service?.navigationSettled();
        if (playOrder.isEmpty) break;

        final targetGen = _settingsGeneration;
        final targetAutoPlay = autoPlay.value;
        final targetShuffle = shuffle.value;
        final activeKey = service != null && service.isQueueActive
            ? service.currentContentKey
            : null;
        final idx = activeKey != null
            ? playOrder.indexWhere((item) => item.id == activeKey)
            : currentIndex.value;
        if (idx < 0 || idx >= playOrder.length) break;
        currentIndex.value = idx;

        final current = playOrder[idx];
        if (recomputeShuffle) {
          recomputeShuffle = false;
          final preceding = playOrder.sublist(0, idx);
          final oldUpcoming = playOrder.sublist(idx + 1);
          final List<ContentItem> newUpcoming;
          if (targetShuffle) {
            newUpcoming = List<ContentItem>.from(oldUpcoming)..shuffle(_random);
          } else {
            final orderIndex = <String, int>{
              for (var i = 0; i < listOrder.length; i++) listOrder[i].id: i,
            };
            newUpcoming = List<ContentItem>.from(oldUpcoming)
              ..sort(
                (a, b) => (orderIndex[a.id] ?? 0).compareTo(orderIndex[b.id] ?? 0),
              );
          }
          playOrder.assignAll([...preceding, current, ...newUpcoming]);
        }
        _updateNavFlags();

        if (service == null || !service.isQueueActive) {
          if (targetGen == _settingsGeneration) break;
          continue;
        }

        final desiredUpcoming = targetAutoPlay
            ? playOrder
                .sublist(idx + 1)
                .map((item) =>
                    _toQueueTrack(item, fallbackArtUri: _lastFallbackArtUri))
                .toList()
            : const <QueueTrack>[];

        final ok = await service.replaceUpcoming(
          desiredUpcoming,
          expectedKey: current.id,
        );
        if (ok) {
          if (!_needsReconcile &&
              targetGen == _settingsGeneration &&
              service.currentContentKey == current.id) {
            break;
          }
        }
      }
    } finally {
      _reconciling = false;
      _needsReconcile = false;
      _reconcileFuture = null;
      completer.complete();
    }
  }

  Future<void> next() async {
    final service = _playbackService;
    if (service == null || playOrder.isEmpty) return;

    // Counted from where the last tap is going, not from what is heard yet.
    final activeKey = service.currentContentKey;
    final idx = service.isQueueActive
        ? service.targetIndex
        : activeKey != null
            ? playOrder.indexWhere((item) => item.id == activeKey)
            : currentIndex.value;
    if (idx < 0 || idx + 1 >= playOrder.length) return;

    final wasCompleted = service.isCompleted.value;
    final wasIdle = service.player.processingState == ProcessingState.idle;
    final through = playOrder
        .sublist(0, idx + 2)
        .map((item) => _toQueueTrack(item, fallbackArtUri: _lastFallbackArtUri))
        .toList();

    if (service.isQueueActive &&
        wasIdle &&
        !(autoPlay.value && service.hasNext.value)) {
      await service.loadQueue(through, startIndex: idx + 1, autoPlay: true);
      return;
    } else if (service.isQueueActive) {
      await service.skipTo(
        through,
        autoPlay: wasCompleted || (wasIdle && !service.isWaitingForNetwork),
      );
    }

    if (wasCompleted && !wasIdle) {
      await service.play();
    }
  }

  Future<void> previous() async {
    if (playOrder.isEmpty) return;
    await _playbackService?.previous();
  }

  void clear() {
    _settingsGeneration++;
    listOrder.clear();
    playOrder.clear();
    currentIndex.value = -1;
    hasNext.value = false;
    hasPrevious.value = false;
  }
}
