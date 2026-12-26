import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:nitnem/models/local_sync_metadata.dart';
import 'package:nitnem/services/local_content_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';

class CacheService {
  /// Goes up each time prayer data is cleared, so open prayer controllers know
  /// that what they hold in memory is out of date.
  int prayerCacheGeneration = 0;

  /// The audio that [clearPrayerPlaybackCache] would free.
  Future<String> getStorageUsage() async {
    final prayersDirectory = await _prayersDirectory();
    int totalSize = 0;

    if (!await prayersDirectory.exists()) return '0.0 MB';

    final List<FileSystemEntity> entities =
        await prayersDirectory.list(recursive: true).toList();
    for (final entity in entities) {
      if (entity is File) {
        final path = entity.path;
        if (path.endsWith('.mp3') || path.endsWith('.wav')) {
          totalSize += await entity.length();
        }
      }
    }

    final mb = totalSize / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }

  /// Deletes downloaded audio. The text is small and stays, so every prayer can
  /// still be read offline. It is marked as out of date, so it downloads again
  /// when the phone is online.
  Future<void> clearPrayerPlaybackCache() async {
    prayerCacheGeneration++;
    try {
      final prayersDirectory = await _prayersDirectory();
      if (await prayersDirectory.exists()) {
        final entities = await prayersDirectory.list(recursive: true).toList();
        for (final entity in entities) {
          if (entity is File && !entity.path.endsWith('.json')) {
            await entity.delete();
          }
        }
      }

      final prefs = SharedPrefsService.instance;
      final localContent = LocalContentService(prefs);
      const prefix = LocalContentService.syncMetadataPrefix;
      for (final key in prefs.getKeys().where((k) => k.startsWith(prefix))) {
        final id = key.substring(prefix.length);
        final synced = localContent.getSyncMetadata(id);
        if (synced == null || synced.transcriptLocalPaths.isEmpty) {
          await localContent.removeSyncMetadata(id);
          continue;
        }
        await localContent.saveSyncMetadata(LocalSyncMetadata(
          contentId: id,
          activeTrackId: synced.activeTrackId,
          transcriptLocalPaths: synced.transcriptLocalPaths,
        ));
      }
    } catch (e) {
      throw Exception('Failed to clear cache: $e');
    }
  }

  Future<Directory> _prayersDirectory() async {
    final directory = await getApplicationDocumentsDirectory();
    return Directory('${directory.path}/prayers');
  }
}
