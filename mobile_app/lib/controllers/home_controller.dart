import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/app_info_controller.dart';
import 'package:nitnem/controllers/language_controller.dart';
import 'package:url_launcher/url_launcher.dart';
import '../controllers/kirtan_queue_controller.dart';
import '../controllers/mini_player_controller.dart';
import '../models/content_category.dart';
import '../models/content_item.dart';
import '../services/audio_playback_service.dart';
import '../services/connectivity_service.dart';
import '../services/firebase_category_service.dart';
import '../services/firebase_content_service.dart';
import '../services/local_content_service.dart';
import '../services/localization_service.dart';
import '../services/transcript_sync_service.dart';
import '../services/analytics_service.dart';

class HomeController extends GetxController {
  final FirebaseContentService _firebaseContentService;
  final FirebaseCategoryService _firebaseCategoryService;
  final LocalContentService _localContentService;
  final TranscriptSyncService _syncService;

  HomeController({
    required FirebaseContentService firebaseContentService,
    required FirebaseCategoryService firebaseCategoryService,
    required LocalContentService localContentService,
    required TranscriptSyncService syncService,
    required AppInfoController appInfoController,
  })  : _firebaseContentService = firebaseContentService,
        _firebaseCategoryService = firebaseCategoryService,
        _localContentService = localContentService,
        _syncService = syncService;

  final RxList<ContentItem> contentItems = <ContentItem>[].obs;
  final RxList<ContentCategory> categories = <ContentCategory>[].obs;
  final RxBool isLoading = false.obs;
  final RxString searchQuery = ''.obs;
  StreamSubscription<bool>? _connectionSub;

  List<ContentItem> get shabadItems {
    final items = contentItems
        .where((item) => item.enabled && item.type == ContentType.shabad)
        .toList();
    items.sort((a, b) => a.displayOrder.compareTo(b.displayOrder));
    return items;
  }

  List<ContentItem> get liveAudioItems {
    final items = contentItems
        .where((item) => item.enabled && item.type == ContentType.audio_stream)
        .toList();
    items.sort((a, b) => a.displayOrder.compareTo(b.displayOrder));
    return items;
  }

  @override
  void onInit() {
    super.onInit();
    _loadInitialContent();
    // Picks up whatever could not load or download while offline.
    if (Get.isRegistered<ConnectivityService>()) {
      _connectionSub = Get.find<ConnectivityService>().changes.listen((online) {
        if (online) refreshContent();
      });
    }
  }

  @override
  void onClose() {
    _connectionSub?.cancel();
    super.onClose();
  }

  Future<void> _loadInitialContent() async {
    // 1. Load from cache first
    contentItems.value = _localContentService.getCachedContentCatalog();
    _syncService.runGarbageCollection();

    // 2. Fetch from Firebase
    await refreshContent();
  }

  Future<void> refreshContent() async {
    isLoading.value = true;
    try {
      categories.value = await _firebaseCategoryService.fetchCategories();
      final remoteItems = await _firebaseContentService.fetchContentCatalog();
      if (remoteItems.isNotEmpty) {
        contentItems.value = remoteItems;
        await _localContentService.cacheContentCatalog(remoteItems);

        // Background sync for all items
        _syncAllContent(remoteItems);
      }
    } finally {
      isLoading.value = false;
    }
  }

  Map<String, List<ContentItem>> get groupedContent {
    final grouped = <String, List<ContentItem>>{};
    for (final item in contentItems) {
      grouped.putIfAbsent(item.categoryId, () => <ContentItem>[]).add(item);
    }
    return grouped;
  }

  void _syncAllContent(List<ContentItem> items) async {
    for (var item in items) {
      if (item.type == ContentType.prayer) {
        await _syncService.syncContent(item);
      }
    }
    await _syncService.runGarbageCollection();
  }

  /// Builds consistent [PrayerNavArgs] for both tapping an online audio item
  /// and auto-advancing to it inside the kirtan queue.
  static PrayerNavArgs buildOnlineAudioNavArgs({
    required ContentItem item,
    required String lang,
    bool autoPlay = true,
  }) {
    final title = item.titles.getForLanguage(lang);
    return PrayerNavArgs(
      title: title,
      gurmukhiTitle: item.titles.pa,
      audioPath: item.resolvedAudioUrl,
      transcriptPath: '',
      audioIsLocalFile: false,
      transcriptIsLocalFile: false,
      contentItem: item,
      currentLang: lang,
      isOnlineAudio: true,
      isLiveStream: item.isLiveAudio,
      artist: item.artist,
      sourceName: item.sourceName,
      autoPlay: autoPlay,
    );
  }

  /// Keeps only enabled, non-live shabads with a non-empty audio URL (and
  /// HTTPS outside debug mode). The tapped item is always included.
  static List<ContentItem> filterPlayableShabadQueue(
    ContentItem tappedItem,
    List<ContentItem>? candidates, {
    bool requireHttps = !kDebugMode,
  }) {
    bool isEligible(ContentItem item) {
      if (!item.enabled) return false;
      if (item.type != ContentType.shabad) return false;
      final url = item.resolvedAudioUrl;
      if (url.isEmpty) return false;
      if (requireHttps && !url.startsWith('https://')) return false;
      return true;
    }

    final source = candidates ?? const <ContentItem>[];
    final seen = <String>{};
    final result = <ContentItem>[];
    for (final item in source) {
      if (seen.contains(item.id)) continue;
      if (item.id == tappedItem.id || isEligible(item)) {
        seen.add(item.id);
        result.add(item);
      }
    }
    if (!seen.contains(tappedItem.id)) {
      result.add(tappedItem);
    }
    return result;
  }

  void onContentTap(ContentItem item, {List<ContentItem>? queue}) async {
    if (item.type == ContentType.prayer) {
      _openPrayer(item);
    } else if (item.type == ContentType.youtube_live) {
      _openYoutube(item);
    } else if (item.type == ContentType.shabad ||
        item.type == ContentType.audio_stream) {
      _openOnlineAudio(item, queue: queue);
    }
  }

  void _openPrayer(ContentItem item) async {
    final languages = Get.find<LanguageController>();
    final lang = languages.currentLang.value;
    final script = languages.prayerScript.value;
    final localMetadata = _localContentService.getSyncMetadata(item.id);
    final audioPath = localMetadata?.audioLocalPath;

    // Downloaded text can be read offline, even without the audio.
    if (audioPath == null && localMetadata?.transcriptPathFor(script) == null) {
      final connectivity = Get.find<ConnectivityService>();
      if (!connectivity.isConnected) {
        connectivity.showOfflineSnackbar(
          message: tr(
            'offline.play_prayer',
            {'title': item.titles.getForLanguage(lang)},
          ),
        );
        return;
      }
    }

    Get.find<AnalyticsService>().logPrayerOpened(
      prayerId: item.id,
      prayerName: item.titles.getForLanguage('en'),
    );

    final title = item.titles.getForLanguage(lang);
    final transcriptPath = localMetadata?.transcriptPathFor(script);

    if (Get.isRegistered<KirtanQueueController>()) {
      Get.find<KirtanQueueController>().clear();
    }

    final miniCtrl = Get.find<MiniPlayerController>();
    miniCtrl.setCurrentPrayer(
      title: title,
      hasAudio: true,
      thumbnailUrl: item.iconUrl ?? item.thumbnail,
      navArgs: PrayerNavArgs(
        title: title,
        audioPath: audioPath ?? '',
        transcriptPath: transcriptPath ?? '',
        audioIsLocalFile: audioPath != null,
        transcriptIsLocalFile: transcriptPath != null,
        contentItem: item,
        currentLang: script,
      ),
    );
    miniCtrl.expand();
  }

  void _openOnlineAudio(ContentItem item, {List<ContentItem>? queue}) async {
    final audioUrl = item.resolvedAudioUrl;
    if (audioUrl.isEmpty) {
      Get.snackbar(tr('common.unavailable'), tr('stream.url_missing'));
      return;
    }

    if (!kDebugMode && !audioUrl.startsWith('https://')) {
      Get.snackbar(tr('common.unavailable'), tr('stream.https_required'));
      return;
    }

    final lang = Get.find<LanguageController>().currentLang.value;
    final navArgs = buildOnlineAudioNavArgs(item: item, lang: lang, autoPlay: true);
    final title = navArgs.title;

    final connectivity = Get.find<ConnectivityService>();
    if (!connectivity.isConnected) {
      connectivity.showOfflineSnackbar(
        message: tr('offline.play_stream', {'title': title}),
      );
      return;
    }

    Get.find<AnalyticsService>().logStreamOpened(
      contentId: item.id,
      title: item.titles.getForLanguage('en'),
      contentType: contentTypeToString(item.type),
    );

    final miniCtrl = Get.find<MiniPlayerController>();
    final playbackService = Get.isRegistered<AudioPlaybackService>()
        ? Get.find<AudioPlaybackService>()
        : null;
    final queueCtrl = Get.isRegistered<KirtanQueueController>()
        ? Get.find<KirtanQueueController>()
        : null;

    if (item.isLiveAudio) {
      queueCtrl?.clear();
    } else {
      final filteredQueue = filterPlayableShabadQueue(item, queue);
      if (playbackService != null && playbackService.isLoadedFor(item.id)) {
        if (queueCtrl != null) {
          await queueCtrl.updateQueueForCurrentItem(
            filteredQueue,
            currentItem: item,
          );
        }
        miniCtrl.updateQueueTrack(
          title: navArgs.title,
          subtitle: navArgs.artist ?? navArgs.sourceName ?? '',
          thumbnailUrl: item.thumbnail ?? item.iconUrl ?? '',
          navArgs: navArgs,
        );
        miniCtrl.expand();
        if (playbackService.isCompleted.value ||
            !playbackService.isPlaying.value) {
          await playbackService.play();
        }
        return;
      }
      if (playbackService != null &&
          queueCtrl != null &&
          playbackService.isHandling(item.id)) {
        final keep = !playbackService.isCompleted.value &&
            (playbackService.isWaitingForNetwork ||
                playbackService.errorTextKey.value == null);
        final resumeAt =
            keep ? playbackService.currentPosition.value : Duration.zero;
        queueCtrl.prepareQueue(filteredQueue, currentItem: item);
        miniCtrl.updateQueueTrack(
          title: navArgs.title,
          subtitle: navArgs.artist ?? navArgs.sourceName ?? '',
          thumbnailUrl: item.thumbnail ?? item.iconUrl ?? '',
          navArgs: navArgs,
        );
        miniCtrl.expand();
        await queueCtrl.loadCurrentQueue(
          fallbackItem: item,
          fallbackUrl: audioUrl,
          fallbackTitle: title,
          fallbackArtist: navArgs.artist ??
              navArgs.sourceName ??
              tr('stream.gurbani_shabad'),
          autoPlay: true,
          forceReload: true,
          initialPosition: resumeAt,
        );
        return;
      }
      queueCtrl?.prepareQueue(filteredQueue, currentItem: item);
    }

    miniCtrl.setCurrentPrayer(
      title: title,
      hasAudio: true,
      thumbnailUrl: item.thumbnail ?? item.iconUrl,
      navArgs: navArgs,
    );
    miniCtrl.expand();
  }

  void _openYoutube(ContentItem item) async {
    if (item.youtubeUrl == null) return;

    final connectivity = Get.find<ConnectivityService>();
    if (!connectivity.isConnected) {
      connectivity.showOfflineSnackbar(
        message: tr('offline.open_video'),
      );
      return;
    }

    final url = Uri.parse(item.youtubeUrl!);
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      await launchUrl(url, mode: LaunchMode.externalNonBrowserApplication);
    }
  }
}
