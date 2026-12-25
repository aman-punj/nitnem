import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:just_audio/just_audio.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:nitnem/services/cache_service.dart';

class SettingsController extends GetxController with WidgetsBindingObserver {
  static const String _kShowHukamnamaOnHome = 'show_hukamnama_on_home';

  /// The user's preference. The screen is only held awake while a prayer page
  /// is also open; see [setPrayerPageOpen].
  final RxBool isKeepAwakeEnabled = true.obs;
  bool _isPrayerPageOpen = false;
  final RxBool showHukamnamaOnHome = false.obs;
  final RxBool isClearingCache = false.obs;
  final RxString storageUsage = 'Calculating...'.obs;
  final CacheService _cacheService = Get.find<CacheService>();

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    isKeepAwakeEnabled.value = SharedPrefsService.getBool('keep_awake', defaultValue: true);
    showHukamnamaOnHome.value =
        SharedPrefsService.getBool(_kShowHukamnamaOnHome, defaultValue: false);
    refreshStorageUsage();
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    super.onClose();
  }

  /// On Android the wakelock is a flag on the activity's window. Background
  /// audio keeps the Flutter engine alive after the activity is destroyed, so
  /// a reopened app gets a new window without the flag; set it again.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _shouldKeepAwake) {
      unawaited(_applyKeepAwake());
    }
  }

  Future<void> refreshStorageUsage() async {
    storageUsage.value = await _cacheService.getStorageUsage();
  }

  void toggleKeepAwake(bool enabled) {
    isKeepAwakeEnabled.value = enabled;
    SharedPrefsService.setBool('keep_awake', enabled);
    unawaited(_applyKeepAwake());
  }

  /// Called by the player when a prayer page is expanded or collapsed.
  void setPrayerPageOpen(bool open) {
    if (_isPrayerPageOpen == open) return;
    _isPrayerPageOpen = open;
    unawaited(_applyKeepAwake());
  }

  bool get _shouldKeepAwake => isKeepAwakeEnabled.value && _isPrayerPageOpen;

  void toggleShowHukamnamaOnHome(bool enabled) {
    showHukamnamaOnHome.value = enabled;
    SharedPrefsService.setBool(_kShowHukamnamaOnHome, enabled);
  }

  Future<void> _applyKeepAwake() async {
    final enabled = _shouldKeepAwake;
    try {
      await WakelockPlus.toggle(enable: enabled);
    } catch (e) {
      // Android throws when no activity is attached; resuming retries.
      debugPrint('Could not apply keep awake ($enabled): $e');
    }
  }

  Future<void> clearPrayerCache() async {
    if (isClearingCache.value) return;
    isClearingCache.value = true;
    try {
      if (Get.isRegistered<AudioPlayer>()) {
        final player = Get.find<AudioPlayer>();
        await player.stop();
      }
      await _cacheService.clearPrayerPlaybackCache();
      await refreshStorageUsage();
      Get.snackbar('Cache Cleared', 'Prayer audio and transcript cache cleared successfully.');
    } catch (_) {
      Get.snackbar('Error', 'Could not clear prayer cache. Please try again.');
    } finally {
      isClearingCache.value = false;
    }
  }
}
