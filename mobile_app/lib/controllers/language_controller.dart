import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:nitnem/services/shared_prefs_service.dart';

/// Holds two separate choices: the language of the app itself, and the script
/// prayers are shown in.
class LanguageController extends GetxController {
  static const Map<String, String> appLanguages = {
    'pa': 'ਪੰਜਾਬੀ',
    'en': 'English',
  };

  /// `en` prayer files hold the prayer in Roman letters, not a translation.
  static const Map<String, String> prayerScripts = {
    'pa': 'ਗੁਰਮੁਖੀ',
    'en': 'English',
    'hi': 'देवनागरी',
  };

  static const _keyPrayerScript = 'prayer_script';
  static const _keyLanguageChosen = 'app_language_chosen';

  /// Rebuilds every open screen in the new language. Widget tests replace it,
  /// since their clock cannot run a full redraw.
  @visibleForTesting
  static Future<void> Function(Locale) applyLocale = Get.updateLocale;

  final RxString currentLang = 'pa'.obs;
  final RxString prayerScript = 'pa'.obs;

  /// Whether the user has picked an app language, here or in Settings.
  bool get hasChosenLanguage =>
      SharedPrefsService.getBool(_keyLanguageChosen, defaultValue: false);

  @override
  void onInit() {
    super.onInit();
    final saved = SharedPrefsService.getLanguage();
    final prefs = SharedPrefsService.instance;

    // One setting used to control both, so carry it over to the script.
    var script = prefs.getString(_keyPrayerScript);
    if (script == null) {
      script = saved;
      prefs.setString(_keyPrayerScript, saved);
    }
    prayerScript.value = prayerScripts.containsKey(script) ? script : 'pa';
    currentLang.value = appLanguages.containsKey(saved) ? saved : 'pa';
  }

  void setLanguage(String langCode) {
    if (!appLanguages.containsKey(langCode)) return;
    currentLang.value = langCode;
    SharedPrefsService.setLanguage(langCode);
    SharedPrefsService.setBool(_keyLanguageChosen, true);
    applyLocale(Locale(langCode));
  }

  void setPrayerScript(String script) {
    if (!prayerScripts.containsKey(script)) return;
    prayerScript.value = script;
    SharedPrefsService.instance.setString(_keyPrayerScript, script);
  }
}
