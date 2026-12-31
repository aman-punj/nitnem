import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:nitnem/models/content_item.dart';
import 'package:nitnem/models/local_sync_metadata.dart';
import 'package:nitnem/services/local_content_service.dart';
import 'package:nitnem/services/prayer_asset_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:nitnem/services/transcript_sync_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TempPrayerAssetService extends PrayerAssetService {
  final Directory _root;

  _TempPrayerAssetService(this._root);

  @override
  Future<Directory> root() async => _root;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late HttpServer server;
  late Directory tempDir;
  late _TempPrayerAssetService assetService;
  late LocalContentService localContent;
  late TranscriptSyncService syncService;
  late HttpOverrides? previousHttpOverrides;

  setUp(() async {
    Get.testMode = true;
    previousHttpOverrides = HttpOverrides.current;
    HttpOverrides.global = null;

    SharedPreferences.setMockInitialValues({});
    await SharedPrefsService.resetForTest();

    tempDir = Directory.systemTemp.createTempSync('track_change_transcripts_');
    assetService = _TempPrayerAssetService(tempDir);
    localContent = LocalContentService(SharedPrefsService.instance);
    syncService = TranscriptSyncService(localContent, assetService);

    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) {
      request.response
        ..statusCode = HttpStatus.ok
        ..headers.set(HttpHeaders.contentTypeHeader, 'application/json')
        ..write('[{"id":1,"start":0,"end":1,"pa":"test"}]');
      request.response.close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
    HttpOverrides.global = previousHttpOverrides;
    await SharedPrefsService.resetForTest();
    Get.reset();
  });

  ContentItem remoteJapjiTrack2() {
    final paUrl = 'http://127.0.0.1:${server.port}/pa.json';
    return ContentItem(
      id: 'japji',
      type: ContentType.prayer,
      titles: const LocalizedTitles(en: 'Japji', pa: 'ਜਪੁਜੀ', hi: 'जपुजी'),
      enabled: true,
      activeTrackId: 't2',
      tracks: {
        't2': PrayerTrack(
          id: 't2',
          title: 'Track 2',
          transcripts: {
            'pa': VersionedFile(url: paUrl, version: 1),
          },
        ),
      },
    );
  }

  test('track change drops transcripts missing from the new track', () async {
    final oldPa = File('${tempDir.path}/japji/t1/transcript_pa.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('[]');
    final oldHi = File('${tempDir.path}/japji/t1/transcript_hi.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('[]');

    await localContent.saveSyncMetadata(
      LocalSyncMetadata(
        contentId: 'japji',
        activeTrackId: 't1',
        transcriptVersions: const {'pa': 1, 'hi': 1},
        transcriptLocalPaths: {'pa': oldPa.path, 'hi': oldHi.path},
      ),
    );

    await syncService.syncContent(remoteJapjiTrack2());

    final saved = localContent.getSyncMetadata('japji')!;
    expect(saved.activeTrackId, 't2');
    expect(saved.transcriptLocalPaths.keys, {'pa'});
    expect(saved.transcriptLocalPaths['pa'], contains('/japji/t2/'));
    expect(saved.transcriptVersions.keys, {'pa'});
  });

  test('recovery removes stale transcript keys when track is already current',
      () async {
    final staleHi = File('${tempDir.path}/japji/t1/transcript_hi.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('[]');
    final currentPa = File('${tempDir.path}/japji/t2/transcript_pa.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('[]');

    await localContent.saveSyncMetadata(
      LocalSyncMetadata(
        contentId: 'japji',
        activeTrackId: 't2',
        transcriptVersions: const {'pa': 1, 'hi': 1},
        transcriptLocalPaths: {'pa': currentPa.path, 'hi': staleHi.path},
      ),
    );

    await syncService.syncContent(remoteJapjiTrack2());

    final saved = localContent.getSyncMetadata('japji')!;
    expect(saved.activeTrackId, 't2');
    expect(saved.transcriptLocalPaths.containsKey('hi'), isFalse);
    expect(saved.transcriptVersions.containsKey('hi'), isFalse);
    expect(saved.transcriptLocalPaths['pa'], currentPa.path);
  });
}
