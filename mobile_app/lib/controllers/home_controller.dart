import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/app_info_controller.dart';
import 'package:nitnem/controllers/language_controller.dart';
import 'package:url_launcher/url_launcher.dart';
import '../controllers/mini_player_controller.dart';
import '../models/content_category.dart';
import '../models/content_item.dart';
import '../services/connectivity_service.dart';
import '../services/firebase_category_service.dart';
import '../services/firebase_content_service.dart';
import '../services/local_content_service.dart';
import '../services/transcript_sync_service.dart';
import '../services/analytics_service.dart';

enum HomeSection { banis, shabads }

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
  final Rx<HomeSection> selectedSection = HomeSection.banis.obs;

  void setSection(HomeSection section) {
    selectedSection.value = section;
  }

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

  void onContentTap(ContentItem item) async {
    if (item.type == ContentType.prayer) {
      _openPrayer(item);
    } else if (item.type == ContentType.youtube_live) {
      _openYoutube(item);
    } else if (item.type == ContentType.shabad ||
        item.type == ContentType.audio_stream) {
      _openOnlineAudio(item);
    }
  }

  void _openPrayer(ContentItem item) async {
    final lang = Get.find<LanguageController>().currentLang.value;
    final localMetadata = _localContentService.getSyncMetadata(item.id);
    final audioPath = localMetadata?.audioLocalPath;

    // If audio is not downloaded locally, require an internet connection.
    if (audioPath == null) {
      final connectivity = Get.find<ConnectivityService>();
      if (!connectivity.isConnected) {
        connectivity.showOfflineSnackbar(
          message:
              'Connect to the internet to play "${item.titles.getForLanguage('en')}".',
        );
        return;
      }
    }

    Get.find<AnalyticsService>().logPrayerOpened(
      prayerId: item.id,
      prayerName: item.titles.getForLanguage('en'),
    );

    final title = item.titles.getForLanguage(lang);
    final transcriptPath = localMetadata?.transcriptLocalPaths[lang];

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
        currentLang: lang,
      ),
    );
    miniCtrl.expand();
  }

  void _openOnlineAudio(ContentItem item) async {
    final audioUrl = item.resolvedAudioUrl;
    if (audioUrl.isEmpty) {
      Get.snackbar('Unavailable', 'Audio stream URL is not configured yet.');
      return;
    }

    if (!kDebugMode && !audioUrl.startsWith('https://')) {
      Get.snackbar('Unavailable', 'Stream requires a secure HTTPS audio URL.');
      return;
    }

    final connectivity = Get.find<ConnectivityService>();
    if (!connectivity.isConnected) {
      connectivity.showOfflineSnackbar(
        message:
            'Connect to the internet to stream "${item.titles.getForLanguage('en')}".',
      );
      return;
    }

    Get.find<AnalyticsService>().logStreamOpened(
      contentId: item.id,
      title: item.titles.getForLanguage('en'),
      contentType: contentTypeToString(item.type),
    );

    final lang = Get.find<LanguageController>().currentLang.value;
    final title = item.titles.getForLanguage(lang);

    final miniCtrl = Get.find<MiniPlayerController>();
    miniCtrl.setCurrentPrayer(
      title: title,
      hasAudio: true,
      thumbnailUrl: item.thumbnail ?? item.iconUrl,
      navArgs: PrayerNavArgs(
        title: title,
        gurmukhiTitle: item.titles.pa,
        audioPath: audioUrl,
        transcriptPath: '',
        audioIsLocalFile: false,
        transcriptIsLocalFile: false,
        contentItem: item,
        currentLang: lang,
        isOnlineAudio: true,
        isLiveStream: item.isLiveAudio,
        artist: item.artist,
        sourceName: item.sourceName,
        autoPlay: true,
      ),
    );
    miniCtrl.expand();
  }

  void _openYoutube(ContentItem item) async {
    if (item.youtubeUrl == null) return;

    final connectivity = Get.find<ConnectivityService>();
    if (!connectivity.isConnected) {
      connectivity.showOfflineSnackbar(
        message: 'Connect to the internet to open this video.',
      );
      return;
    }

    final url = Uri.parse(item.youtubeUrl!);
    if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
      await launchUrl(url, mode: LaunchMode.externalNonBrowserApplication);
    }
  }
}
