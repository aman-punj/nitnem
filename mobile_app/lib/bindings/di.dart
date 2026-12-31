import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:nitnem/controllers/app_info_controller.dart';
import 'package:nitnem/controllers/font_size_controller.dart';
import 'package:nitnem/controllers/preference_controller.dart';
import 'package:nitnem/controllers/language_controller.dart';
import 'package:nitnem/controllers/theme_controller.dart';
import 'package:nitnem/controllers/settings_controller.dart';
import 'package:nitnem/controllers/streak_controller.dart';
import 'package:nitnem/services/audio_playback_service.dart';
import 'package:nitnem/services/cache_service.dart';
import 'package:nitnem/services/firebase_content_service.dart';
import 'package:nitnem/services/firebase_category_service.dart';
import 'package:nitnem/services/local_content_service.dart';
import 'package:nitnem/services/localization_service.dart';
import 'package:nitnem/services/prayer_asset_service.dart';
import 'package:nitnem/services/prayer_storage_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:nitnem/services/preference_service.dart';
import 'package:nitnem/services/transcript_sync_service.dart';
import 'package:nitnem/services/share_service.dart';
import 'package:nitnem/controllers/hukamnama_controller.dart';
import 'package:nitnem/controllers/notification_settings_controller.dart';
import 'package:nitnem/services/hukamnama_service.dart';
import 'package:nitnem/services/notification_service.dart';
import 'package:nitnem/services/analytics_service.dart';
import 'package:nitnem/services/support_service.dart';

import '../controllers/calendar_controller.dart';
import '../controllers/home_controller.dart';
import '../controllers/kirtan_queue_controller.dart';
import '../controllers/mini_player_controller.dart';
import '../controllers/quote_controller.dart';
import '../core/utils/mock_config.dart';
import '../services/calendar_service.dart';
import '../services/connectivity_service.dart';
import '../services/firebase_service.dart';
import '../services/mock/mock_app_info_service.dart';
import '../services/mock/mock_calendar_service.dart';
import '../services/mock/mock_category_service.dart';
import '../services/mock/mock_content_service.dart';
import '../services/mock/mock_hukamnama_service.dart';
import '../services/mock/mock_quote_service.dart';
import '../services/mock/mock_support_service.dart';
import '../services/quote_service.dart';
import '../services/transcript_path_service.dart';

class DependencyInjection {
  static final Completer<void> _audioBackgroundReady = Completer<void>();
  static Future<void> get audioBackgroundReady => _audioBackgroundReady.future;

  /// Widget tests run without [init], so nothing else would complete it.
  @visibleForTesting
  static void markAudioBackgroundReady() {
    if (!_audioBackgroundReady.isCompleted) _audioBackgroundReady.complete();
  }

  static final Completer<void> _notifSettingsReady = Completer<void>();
  static Future<void> get notifSettingsReady => _notifSettingsReady.future;

  static Future<void> init() async {
    // Network
    Get.put(ConnectivityService());

    // Data layer
    Get.put(PreferenceService());
    Get.put(FontSizeController());
    Get.put(PreferenceController());
    Get.put(LanguageController());
    Get.put(ThemeController());
    Get.put(StreakController());
    Get.put(CacheService());
    Get.put(SettingsController());
    final notificationService = NotificationService();
    Get.put(notificationService);
    try {
      await notificationService.init().timeout(const Duration(seconds: 8));
    } catch (e) {
      debugPrint('NotificationService init failed: $e');
    }

    Get.put(PrayerStorageService());
    Get.put(PrayerAssetService());

    // Data services — swap Firebase for mock when developing locally
    if (useMockData) {
      debugPrint('[DI] 🧪 Using MOCK data services (local JSON fixtures)');
      Get.put<FirebaseContentService>(MockContentService());
      Get.put<FirebaseCategoryService>(MockCategoryService());
      Get.put<SupportService>(MockSupportService());
    } else {
      Get.put(FirebaseContentService());
      Get.put(FirebaseCategoryService());
      Get.put(SupportService());
    }

    Get.put(LocalContentService(SharedPrefsService.instance));
    Get.put(ShareService());
    Get.put(AnalyticsService());

    // Domain layer
    Get.put(TranscriptPathService(storageService: Get.find()));
    Get.put(TranscriptSyncService(Get.find(), Get.find()));

    // Controllers
    Get.put(AppInfoController(
      service: useMockData
          ? MockAppInfoService()
          : FirebaseAppInfoService(firestoreInstance: FirebaseFirestore.instance),
    ));
    Get.put(HukamnamaController(
      service: useMockData ? MockHukamnamaService() : HukamnamaService(),
    ));
    Get.put(QuoteController(
      service: useMockData ? MockQuoteService() : QuoteService(),
    ));
    Get.put(CalendarController(
      service: useMockData ? MockCalendarService() : CalendarService(),
    ));
    Get.put(HomeController(
      firebaseContentService: Get.find(),
      firebaseCategoryService: Get.find(),
      localContentService: Get.find(),
      syncService: Get.find(),
      appInfoController: Get.find(),
    ));
  }

  /// Called after runApp() so AudioService.init() runs with a live Flutter
  /// engine (avoids the native-splash hang some Android devices exhibit).
  /// On failure the original just_audio platform is restored so plain audio
  /// still works. Either way a singleton AudioPlayer is registered.
  static Future<void> initAudioBackground() async {
    final originalPlatform = JustAudioPlatform.instance;
    try {
      await JustAudioBackground.init(
        androidNotificationChannelId: 'com.banisagar.nitnem.channel.audio',
        androidNotificationChannelName: tr('reminders.channel_audio'),
        androidNotificationIcon: 'drawable/ic_notification',
        androidStopForegroundOnPause: true,
      ).timeout(const Duration(seconds: 8));
      debugPrint('Background audio ready');
    } catch (e) {
      debugPrint('Background audio unavailable ($e) - reverting to local playback');
      // Restore the original platform so AudioPlayer works without background.
      JustAudioPlatform.instance = originalPlatform;
    } finally {
      // Create player only after background initialization attempt.
      if (!Get.isRegistered<AudioPlayer>()) {
        Get.put(AudioPlayer(), permanent: true);
      }
      if (!Get.isRegistered<AudioPlaybackService>()) {
        Get.put(AudioPlaybackService(), permanent: true);
      }
      if (!Get.isRegistered<MiniPlayerController>()) {
        Get.put(MiniPlayerController(), permanent: true);
      }
      if (!Get.isRegistered<KirtanQueueController>()) {
        Get.put(KirtanQueueController(), permanent: true);
      }
      if (!_audioBackgroundReady.isCompleted) {
        _audioBackgroundReady.complete();
      }
    }
  }

  /// Initializes notification scheduling after runApp() so it doesn't block
  /// Flutter's first frame. Firestore sync inside can take up to 5 s.
  static Future<void> initNotificationSettings() async {
    final controller = NotificationSettingsController();
    Get.put(controller);
    try {
      await controller.init().timeout(const Duration(seconds: 8));
    } catch (e) {
      debugPrint('NotificationSettingsController init failed: $e');
    } finally {
      if (!_notifSettingsReady.isCompleted) {
        _notifSettingsReady.complete();
      }
    }
  }
}
