import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:nitnem/services/app_icon_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';

class ThemeController extends GetxController {
  /// Colour themes that are always dark, whatever the phone is set to.
  static const _darkOnlyThemes = ['green', 'purple'];

  /// One of 'auto', 'light', 'dark', 'green' or 'purple'.
  final RxString selectedTheme = 'auto'.obs;

  ThemeMode get themeMode {
    switch (selectedTheme.value) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
      case 'green':
      case 'purple':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  /// Preset used whenever the app is showing a dark theme.
  String get darkThemeId => _darkOnlyThemes.contains(selectedTheme.value)
      ? selectedTheme.value
      : 'sacred_radiance_dark';

  @override
  void onInit() {
    super.onInit();
    selectedTheme.value = _savedTheme();
    unawaited(AppIconService.sync(selectedTheme.value));
  }

  void setTheme(String theme) {
    selectedTheme.value = theme;
    for (final name in _darkOnlyThemes) {
      SharedPrefsService.setBool('theme_is_$name', theme == name);
    }
    SharedPrefsService.setBool('theme_is_dark', theme == 'dark');
    SharedPrefsService.setBool('theme_is_light', theme == 'light');
    Get.changeThemeMode(themeMode);
    unawaited(AppIconService.sync(theme));
  }

  String _savedTheme() {
    for (final name in [..._darkOnlyThemes, 'dark', 'light']) {
      if (SharedPrefsService.getBool('theme_is_$name')) return name;
    }
    return 'auto';
  }
}
