import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:nitnem/services/cache_service.dart';
import 'package:nitnem/services/localization_service.dart';
import 'package:nitnem/controllers/mini_player_controller.dart';
import 'package:nitnem/core/design_system/widgets/sacred_snack_bar.dart';

class SettingsController extends GetxController with WidgetsBindingObserver {
  static const String _kShowHukamnamaOnHome = 'show_hukamnama_on_home';

  /// The user's preference. The screen is only held awake while a prayer page
  /// is also open; see [setPrayerPageOpen].
  final RxBool isKeepAwakeEnabled = true.obs;
  bool _isPrayerPageOpen = false;
  final RxBool showHukamnamaOnHome = false.obs;
  final RxBool isClearingCache = false.obs;

  /// Empty until it has been worked out.
  final RxString storageUsage = ''.obs;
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

  /// Deletes downloaded prayer audio and transcripts. Streaks, preferences and
  /// the prayer list are kept; prayers download again when next needed.
  Future<void> clearPrayerCache() async {
    if (isClearingCache.value) return;
    isClearingCache.value = true;
    try {
      _closeOpenPrayer();
      await _cacheService.clearPrayerPlaybackCache();
      await refreshStorageUsage();
      _showMessage(
        tr('settings.cache.cleared'),
        Icons.check_circle_outline_rounded,
      );
    } catch (_) {
      _showMessage(
        tr('settings.cache.clear_failed'),
        Icons.error_outline_rounded,
      );
    } finally {
      isClearingCache.value = false;
    }
  }

  /// The loaded prayer plays from a file about to be deleted. Online streams
  /// don't use the cache, so they keep playing.
  void _closeOpenPrayer() {
    if (!Get.isRegistered<MiniPlayerController>()) return;
    final miniPlayer = Get.find<MiniPlayerController>();
    final args = miniPlayer.navArgs;
    if (args != null && !args.isOnlineAudio) miniPlayer.dismiss();
  }

  void _showMessage(String message, IconData icon) {
    final context = Get.context;
    if (context == null) return;
    showSacredSnackBar(
      context,
      message,
      icon: icon,
      duration: const Duration(seconds: 3),
    );
  }
}
