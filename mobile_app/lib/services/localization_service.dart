import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:nitnem/controllers/language_controller.dart';
import 'package:nitnem/models/app_config_model.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:path_provider/path_provider.dart';

/// Text for [key] in the app language. Call it while building (not from
/// `initState`, `const` or a static), so it follows a language change.
String tr(String key, [Map<String, Object> args = const {}]) =>
    LocalizationService.translate(key, args);

/// Plural text. Uses `key.one` when [count] is 1, otherwise `key.other`, and
/// fills in `{count}`.
String trCount(String key, int count, [Map<String, Object> args = const {}]) =>
    tr('$key.${count == 1 ? 'one' : 'other'}', {'count': count, ...args});

/// For example "25 December 2026".
String trDate(DateTime date) =>
    '${date.day} ${tr('date.month.${date.month}')} ${date.year}';

/// [trDate] for dates stored like "2026-12-25". Other text is returned as is.
String trIsoDate(String isoDate) {
  final date = DateTime.tryParse(isoDate);
  return date == null ? isoDate : trDate(date);
}

/// The app's own text. A copy ships with the app; a newer one published from
/// the admin panel is downloaded in the background and used from the next
/// launch, so words never change while someone is reading.
class LocalizationService {
  LocalizationService._();

  static const String assetPath = 'assets/translations/app_strings.json';
  static const int supportedSchema = 1;
  static const int _maxDownloadBytes = 2 * 1024 * 1024;

  static TranslationFile _bundled = TranslationFile.empty;
  static TranslationFile _published = TranslationFile.empty;
  static bool _isRefreshing = false;

  /// Pins the language in tests, whatever the saved setting is.
  @visibleForTesting
  static String? debugLanguage;

  static String get languageCode {
    if (debugLanguage != null) return debugLanguage!;
    if (Get.isRegistered<LanguageController>()) {
      return Get.find<LanguageController>().currentLang.value;
    }
    return SharedPrefsService.getLanguage();
  }

  /// Loads the text into memory. Call before the first screen is shown.
  static Future<void> init() async {
    try {
      _bundled = TranslationFile.parse(await rootBundle.loadString(assetPath));
    } catch (e) {
      debugPrint('Could not load the bundled app text: $e');
    }
    _published = TranslationFile.empty;
    try {
      final file = await _publishedFile();
      if (!await file.exists()) return;
      final saved = TranslationFile.parse(await file.readAsString());
      // An app update can ship newer text than the last download.
      if (saved.version > _bundled.version) _published = saved;
    } catch (e) {
      debugPrint('Could not load the published app text: $e');
    }
  }

  /// Downloads the published text if it is newer than what this phone has.
  static Future<void> refresh(
    TranslationsConfig? config, {
    http.Client? client,
  }) async {
    if (config == null || _isRefreshing) return;
    final uri = Uri.tryParse(config.url);
    if (uri == null || uri.scheme != 'https') return;
    if (config.version <= _bundled.version) return;

    _isRefreshing = true;
    final httpClient = client ?? http.Client();
    try {
      final file = await _publishedFile();
      if (config.version <= await _savedVersion(file)) return;

      final response =
          await httpClient.get(uri).timeout(const Duration(seconds: 20));
      if (response.statusCode != 200 ||
          response.bodyBytes.length > _maxDownloadBytes) {
        throw HttpException('Unexpected response ${response.statusCode}');
      }
      final text = utf8.decode(response.bodyBytes);
      final downloaded = TranslationFile.parse(text);
      if (downloaded.version != config.version) {
        throw FormatException(
          'Expected version ${config.version}, got ${downloaded.version}',
        );
      }

      // Write to one side first, so a crash cannot leave half a file.
      await file.parent.create(recursive: true);
      final temp = File('${file.path}.tmp');
      await temp.writeAsString(text, flush: true);
      await temp.rename(file.path);
    } catch (e) {
      debugPrint('Could not update the app text: $e');
    } finally {
      _isRefreshing = false;
      if (client == null) httpClient.close();
    }
  }

  static Future<int> _savedVersion(File file) async {
    try {
      if (!await file.exists()) return 0;
      return TranslationFile.parse(await file.readAsString()).version;
    } catch (_) {
      return 0; // Unreadable, so download it again.
    }
  }

  /// Outside the prayer downloads folder, so "Clear Cache" keeps it.
  static Future<File> _publishedFile() async {
    final directory = await getApplicationSupportDirectory();
    return File('${directory.path}/translations/app_strings.json');
  }

  static bool has(String key) => _bundled.text(key, 'en') != null;

  static String translate(String key, [Map<String, Object> args = const {}]) {
    final language = languageCode;
    final english = _bundled.text(key, 'en');
    var text = _bundled.text(key, language) ?? english;

    final published = _published.text(key, language);
    // Skip published text that would show a raw or missing placeholder.
    if (published != null &&
        (english == null ||
            setEquals(_placeholders(published), _placeholders(english)))) {
      text = published;
    }
    if (text == null) {
      debugPrint('Missing app text: $key');
      return '';
    }
    if (args.isEmpty) return text;
    return text.replaceAllMapped(
      _placeholder,
      (match) => '${args[match.group(1)] ?? match.group(0)}',
    );
  }

  static final RegExp _placeholder = RegExp(r'\{(\w+)\}');

  static Set<String> _placeholders(String text) =>
      _placeholder.allMatches(text).map((m) => m.group(1)!).toSet();

  @visibleForTesting
  static void loadForTest(String bundled, {String? published}) {
    _bundled = TranslationFile.parse(bundled);
    _published = published == null
        ? TranslationFile.empty
        : TranslationFile.parse(published);
  }
}

class TranslationFile {
  const TranslationFile(this.version, this._strings);

  static const TranslationFile empty = TranslationFile(0, {});

  final int version;
  final Map<String, Map<String, String>> _strings;

  Iterable<String> get keys => _strings.keys;

  /// Null when missing or blank, so the caller can fall back.
  String? text(String key, String language) {
    final value = _strings[key]?[language];
    return value == null || value.trim().isEmpty ? null : value;
  }

  factory TranslationFile.parse(String source) {
    final data = json.decode(source);
    if (data is! Map ||
        data['schema'] != LocalizationService.supportedSchema ||
        data['version'] is! int ||
        data['strings'] is! Map) {
      throw const FormatException('Not a supported app text file');
    }
    final strings = <String, Map<String, String>>{};
    (data['strings'] as Map).forEach((key, value) {
      if (value is! Map) return;
      strings['$key'] = {
        for (final entry in value.entries)
          if (entry.value is String) '${entry.key}': entry.value as String,
      };
    });
    if (strings.isEmpty) throw const FormatException('No app text in file');
    return TranslationFile(data['version'] as int, strings);
  }
}
