import 'dart:io';
import 'package:http/http.dart' as http;
import '../models/content_item.dart';
import '../models/local_sync_metadata.dart';
import 'local_content_service.dart';
import 'prayer_asset_service.dart';

class TranscriptSyncService {
  final LocalContentService _localContentService;
  final PrayerAssetService _assetService;

  TranscriptSyncService(this._localContentService, this._assetService);

  final Map<String, Future<void>> _running = {};

  /// Opening a prayer while it is already downloading waits for that download.
  Future<void> syncContent(ContentItem remote) =>
      _running[remote.id] ??= _sync(remote).whenComplete(() {
        // Not an arrow: returning the removed future would wait on itself.
        _running.remove(remote.id);
      });

  /// Gives up when the server stops answering, so a bad connection cannot leave
  /// the loader on screen forever. A slow download that keeps moving is fine.
  Future<http.Response> _download(String url) async {
    final client = http.Client();
    try {
      final response = await client
          .send(http.Request('GET', Uri.parse(url)))
          .timeout(const Duration(seconds: 15));
      final bytes = await http.ByteStream(
        response.stream.timeout(const Duration(seconds: 20)),
      ).toBytes();
      return http.Response.bytes(
        bytes,
        response.statusCode,
        headers: response.headers,
      );
    } finally {
      client.close();
    }
  }

  Future<void> _sync(ContentItem remote) async {
    if (remote.type != ContentType.prayer) return;

    var local = _localContentService.getSyncMetadata(remote.id) ??
        LocalSyncMetadata(contentId: remote.id, activeTrackId: '');

    final activeTrack = remote.tracks[remote.activeTrackId];
    if (activeTrack == null) return;

    bool needsAudio = false;
    bool needsTranscripts = false;

    // 1. Check if track changed
    if (local.activeTrackId != remote.activeTrackId) {
      needsAudio = true;
      needsTranscripts = true;
    } else {
      // Check versions
      if (activeTrack.audio != null &&
          activeTrack.audio!.version > local.audioVersion) {
        needsAudio = true;
      }
      activeTrack.transcripts.forEach((lang, file) {
        if (file.version > (local.transcriptVersions[lang] ?? 0)) {
          needsTranscripts = true;
        }
      });
    }

    if (!needsAudio && !needsTranscripts) {
      // Check if files actually exist
      if (activeTrack.audio != null) {
        final audioFile = await _assetService.existingAudio(
            prayerId: remote.id, trackId: activeTrack.id);
        if (audioFile == null) needsAudio = true;
      }
      for (var lang in activeTrack.transcripts.keys) {
        final transFile = await _assetService.existingTranscript(
          prayerId: remote.id,
          languageCode: lang,
          trackId: activeTrack.id,
        );
        if (transFile == null) needsTranscripts = true;
      }
    }

    if (local.transcriptLocalPaths.keys
            .any((lang) => !activeTrack.transcripts.containsKey(lang)) ||
        local.transcriptVersions.keys
            .any((lang) => !activeTrack.transcripts.containsKey(lang))) {
      needsTranscripts = true;
    }

    if (!needsAudio && !needsTranscripts) return;

    final previousTrackId = local.activeTrackId;
    final trackChanged = previousTrackId != remote.activeTrackId;
    try {
      String? newAudioPath = local.audioLocalPath;
      Map<String, int> newTranscriptVersions =
          trackChanged ? {} : Map.from(local.transcriptVersions);
      Map<String, String> newTranscriptPaths =
          trackChanged ? {} : Map.from(local.transcriptLocalPaths);

      // Keep only this track's scripts, before any text is saved.
      newTranscriptVersions
          .removeWhere((lang, _) => !activeTrack.transcripts.containsKey(lang));
      newTranscriptPaths
          .removeWhere((lang, _) => !activeTrack.transcripts.containsKey(lang));

      final texts = <String, String>{};

      Future<void> saveTexts() async {
        for (final entry in texts.entries) {
          final lang = entry.key;
          await _assetService.saveTranscript(
            prayerId: remote.id,
            languageCode: lang,
            trackId: activeTrack.id,
            content: entry.value,
          );
          newTranscriptVersions[lang] = activeTrack.transcripts[lang]!.version;
          newTranscriptPaths[lang] = await _assetService.transcriptPath(
            prayerId: remote.id,
            languageCode: lang,
            trackId: activeTrack.id,
          );
        }
      }

      // 1. Download text first. It is small, and enough to read the prayer.
      if (needsTranscripts) {
        for (final entry in activeTrack.transcripts.entries) {
          final isMissing = await _assetService.existingTranscript(
                prayerId: remote.id,
                languageCode: entry.key,
                trackId: activeTrack.id,
              ) ==
              null;
          if (isMissing ||
              trackChanged ||
              needsAudio ||
              entry.value.version >
                  (local.transcriptVersions[entry.key] ?? 0)) {
            final response = await _download(entry.value.url);
            if (response.statusCode == 200) texts[entry.key] = response.body;
          }
        }
      }

      // Without audio, save the text now, so it can be read even if the audio
      // fails. Otherwise wait, because its timings must match the audio.
      final hadAudio = local.audioLocalPath != null;
      if (!hadAudio && texts.isNotEmpty) {
        await saveTexts();
        local = local.copyWith(
          activeTrackId: remote.activeTrackId,
          transcriptVersions: newTranscriptVersions,
          transcriptLocalPaths: newTranscriptPaths,
        );
        await _localContentService.saveSyncMetadata(local);
      }

      // 2. Download audio
      if (needsAudio && activeTrack.audio != null) {
        final audioResponse = await _download(activeTrack.audio!.url);
        if (audioResponse.statusCode == 200) {
          await _assetService.saveAudioBytes(
            prayerId: remote.id,
            trackId: activeTrack.id,
            bytes: audioResponse.bodyBytes,
          );
          newAudioPath = await _assetService.audioPath(
              prayerId: remote.id, trackId: activeTrack.id);
        } else {
          throw Exception('Failed to download audio for ${remote.id}');
        }
      }
      if (hadAudio) await saveTexts();

      // 3. Update Metadata ONLY after success
      final updatedLocal = local.copyWith(
        activeTrackId: remote.activeTrackId,
        audioVersion: activeTrack.audio?.version ?? 0,
        transcriptVersions: newTranscriptVersions,
        audioLocalPath: newAudioPath,
        transcriptLocalPaths: newTranscriptPaths,
        lastSyncedAt: DateTime.now().millisecondsSinceEpoch,
      );

      await _localContentService.saveSyncMetadata(updatedLocal);

      // 4. Cleanup old track audio if track changed
      if (previousTrackId.isNotEmpty && trackChanged) {
        await runGarbageCollection();
      }
    } catch (e) {
      print('Sync failed for ${remote.id}: $e');
      // We don't update metadata, so it will retry next time
    }
  }

  Future<void> runGarbageCollection() async {
    try {
      final rootDir = await _assetService.root();
      if (!rootDir.existsSync()) return;

      final entities = await rootDir.list().toList();
      for (final entity in entities) {
        if (entity is Directory) {
          final prayerId = entity.path.split(Platform.pathSeparator).last;
          final localMetadata = _localContentService.getSyncMetadata(prayerId);

          if (localMetadata == null) {
            if (_running.containsKey(prayerId)) continue; // Still downloading.
            // No metadata exists for this prayer ID locally, clean up the directory
            await entity.delete(recursive: true);
            continue;
          }

          final activeTrackId = localMetadata.activeTrackId;
          final trackEntities = await entity.list().toList();
          for (final trackEntity in trackEntities) {
            if (trackEntity is Directory) {
              final trackId =
                  trackEntity.path.split(Platform.pathSeparator).last;
              if (trackId != activeTrackId) {
                // Delete obsolete track directory
                await trackEntity.delete(recursive: true);
              }
            }
          }
        }
      }
    } catch (e) {
      print('Garbage collection failed: $e');
    }
  }
}
