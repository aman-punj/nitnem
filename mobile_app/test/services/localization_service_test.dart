import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nitnem/controllers/language_controller.dart';
import 'package:nitnem/models/app_config_model.dart';
import 'package:nitnem/models/local_sync_metadata.dart';
import 'package:nitnem/services/localization_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

String file(int version, Map<String, Map<String, String>> strings) =>
    json.encode({'schema': 1, 'version': version, 'strings': strings});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final shipped = File(LocalizationService.assetPath).readAsStringSync();
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');
  late Directory directory;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('app_text_test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProvider, (_) async => directory.path);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProvider, null);
    directory.deleteSync(recursive: true);
    LocalizationService.loadForTest(shipped);
    LocalizationService.debugLanguage = 'en';
  });

  group('lookup', () {
    test('falls back to English and never shows a raw key', () {
      LocalizationService.debugLanguage = 'pa';
      LocalizationService.loadForTest(file(1, {
        'a': {'en': 'Settings', 'pa': 'ਸੈਟਿੰਗਾਂ'},
        'b': {'en': 'Only English', 'pa': ' '},
      }));
      expect(tr('a'), 'ਸੈਟਿੰਗਾਂ');
      expect(tr('b'), 'Only English');
      expect(tr('missing'), '');
    });

    test('fills in values and picks the plural', () {
      LocalizationService.loadForTest(file(1, {
        'days.one': {'en': '{count} day'},
        'days.other': {'en': '{count} days'},
      }));
      expect(trCount('days', 1), '1 day');
      expect(trCount('days', 7), '7 days');
    });

    test('published text wins unless its placeholders are wrong', () {
      LocalizationService.loadForTest(
        file(1, {
          'a': {'en': 'Old'},
          'b': {'en': 'Hi {name}'},
          'c': {'en': 'Kept'},
        }),
        published: file(2, {
          'a': {'en': 'New'},
          'b': {'en': 'Hi {nmae}'},
        }),
      );
      expect(tr('a'), 'New');
      expect(tr('b', {'name': 'Asha'}), 'Hi Asha');
      expect(tr('c'), 'Kept');
    });
  });

  group('download', () {
    const config = TranslationsConfig(
      url: 'https://res.cloudinary.com/x/strings.json',
      version: 5,
    );
    File saved() => File('${directory.path}/translations/app_strings.json');

    setUp(() => LocalizationService.loadForTest(file(1, {
          'a': {'en': 'Old'},
        })));

    test('saves a newer file once and leaves the open app unchanged', () async {
      var requests = 0;
      final client = MockClient((_) async {
        requests++;
        return http.Response.bytes(
          utf8.encode(file(5, {
            'a': {'en': 'New', 'pa': 'ਨਵਾਂ'},
          })),
          200,
        );
      });
      await LocalizationService.refresh(config, client: client);
      await LocalizationService.refresh(config, client: client);

      expect(requests, 1);
      expect(TranslationFile.parse(saved().readAsStringSync()).version, 5);
      expect(tr('a'), 'Old');
    });

    test('ignores files that are broken, mismatched or missing', () async {
      final bad = <http.Response>[
        http.Response('<html>', 200),
        http.Response(file(4, {'a': {'en': 'Wrong version'}}), 200),
        http.Response('{"schema":9,"version":5,"strings":{}}', 200),
        http.Response('Not found', 404),
      ];
      for (final response in bad) {
        await LocalizationService.refresh(
          config,
          client: MockClient((_) async => response),
        );
        expect(saved().existsSync(), isFalse);
      }
    });

    test('does nothing when the version is not newer or the link is unsafe',
        () async {
      final client = MockClient((_) async => fail('should not download'));
      await LocalizationService.refresh(null, client: client);
      await LocalizationService.refresh(
        const TranslationsConfig(url: 'https://x/a.json', version: 1),
        client: client,
      );
      await LocalizationService.refresh(
        const TranslationsConfig(url: 'http://x/a.json', version: 9),
        client: client,
      );
    });

    test('a saved file is used on the next launch, only if newer', () async {
      final bundled = TranslationFile.parse(shipped);
      Future<void> launchWith(int version) async {
        saved().parent.createSync(recursive: true);
        saved().writeAsStringSync(file(version, {
          'common.cancel': {'en': 'Published'},
        }));
        await LocalizationService.init();
      }

      await launchWith(bundled.version + 1);
      expect(tr('common.cancel'), 'Published');
      await launchWith(bundled.version);
      expect(tr('common.cancel'), 'Cancel');
      saved().writeAsStringSync('half a fi');
      await LocalizationService.init();
      expect(tr('common.cancel'), 'Cancel');
    });
  });

  group('language settings', () {
    Future<LanguageController> start(Map<String, Object> saved) async {
      Get.testMode = true;
      Get.reset();
      SharedPreferences.setMockInitialValues(saved);
      await SharedPrefsService.resetForTest();
      return Get.put(LanguageController());
    }

    test('the old single setting is carried over to the prayer script',
        () async {
      final hindi = await start({'language': 'hi'});
      expect(hindi.prayerScript.value, 'hi');
      expect(hindi.currentLang.value, 'pa');
      expect(hindi.hasChosenLanguage, isFalse);

      final english = await start({'language': 'en'});
      expect(english.prayerScript.value, 'en');
      expect(english.currentLang.value, 'en');
    });

    test('a prayer without the chosen script uses Gurmukhi', () {
      final metadata = LocalSyncMetadata(
        contentId: 'rehras',
        activeTrackId: 't',
        transcriptLocalPaths: const {'pa': 'pa.json', 'hi': ''},
      );
      expect(metadata.transcriptPathFor('en'), 'pa.json');
      expect(metadata.transcriptPathFor('hi'), 'pa.json');
      expect(metadata.transcriptPathFor(null), 'pa.json');
    });
  });

  group('shipped text', () {
    final strings = (json.decode(shipped)['strings'] as Map)
        .cast<String, dynamic>();
    final placeholder = RegExp(r'\{\w+\}');
    Set<String?> placeholders(Object? text) =>
        placeholder.allMatches('$text').map((m) => m.group(0)).toSet();

    test('every string has both languages and matching placeholders', () {
      strings.forEach((key, value) {
        expect((value['en'] as String? ?? '').trim(), isNotEmpty, reason: key);
        expect((value['pa'] as String? ?? '').trim(), isNotEmpty, reason: key);
        expect(placeholders(value['pa']), placeholders(value['en']),
            reason: key);
      });
    });

    test('every key used in the code exists', () {
      final call = RegExp(r"\btr(Count)?\(\s*'([^'$]+)'");
      final missing = <String>{};
      for (final entity in Directory('lib').listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        if (entity.path.endsWith('localization_service.dart')) continue;
        for (final match in call.allMatches(entity.readAsStringSync())) {
          final key = match.group(2)!;
          final needed =
              match.group(1) == null ? [key] : ['$key.one', '$key.other'];
          missing.addAll(needed.where((k) => !strings.containsKey(k)));
        }
      }
      expect(missing, isEmpty);
    });
  });
}
