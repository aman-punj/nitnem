import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:gal/gal.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../core/design_system/widgets/sacred_snack_bar.dart';
import '../core/hukamnama_share/share_image_layout.dart';
import '../core/hukamnama_share/share_image_maker.dart';
import '../core/hukamnama_share/share_image_palette.dart';
import 'localization_service.dart';

typedef SharePagesRenderer = Future<List<Uint8List>> Function({
  required List<ShareImagePage> pages,
  required ShareImagePalette palette,
});

typedef ShareFilesCallback = Future<ShareResult> Function(ShareParams params);

typedef SaveImageBytesCallback = Future<void> Function(
  Uint8List bytes, {
  required String name,
});

typedef TempDirectoryProvider = Future<Directory> Function();

/// Renders, shares, and saves Hukamnama share images.
class HukamnamaShareService {
  HukamnamaShareService({
    SharePagesRenderer? renderPages,
    ShareFilesCallback? shareFiles,
    SaveImageBytesCallback? saveImageBytes,
    TempDirectoryProvider? getTempDirectory,
    DateTime Function()? now,
  })  : _renderPages = renderPages ?? _defaultRenderPages,
        _shareFiles = shareFiles ?? SharePlus.instance.share,
        _saveImageBytes = saveImageBytes ?? _defaultSaveImageBytes,
        _getTempDirectory = getTempDirectory ?? getTemporaryDirectory,
        _now = now ?? DateTime.now;

  /// Fixed English caption shared with Hukamnama images. Never translated.
  static const String shareText =
      'Download Bani Sagar for daily Hukamnama, Nitnem and Kirtan 🙏\n'
      'https://play.google.com/store/apps/details?id=com.banisagar.app';

  static const String _tempFolderName = 'hukamnama_share';
  static const Duration _maxTempFolderAge = Duration(days: 1);
  static int _runCounter = 0;

  final SharePagesRenderer _renderPages;
  final ShareFilesCallback _shareFiles;
  final SaveImageBytesCallback _saveImageBytes;
  final TempDirectoryProvider _getTempDirectory;
  final DateTime Function() _now;

  static Future<List<Uint8List>> _defaultRenderPages({
    required List<ShareImagePage> pages,
    required ShareImagePalette palette,
  }) {
    return ShareImageMaker.renderPages(pages: pages, palette: palette);
  }

  static Future<void> _defaultSaveImageBytes(
    Uint8List bytes, {
    required String name,
  }) {
    return Gal.putImageBytes(bytes, name: name);
  }

  /// Sanitises [rawDate] into a safe file name segment.
  static String safeFileDate(String rawDate) {
    final cleaned = rawDate
        .trim()
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]+'), '-')
        .replaceAll(RegExp(r'-+'), '-')
        .replaceAll(RegExp(r'^-|-$'), '');
    return cleaned.isEmpty ? 'today' : cleaned;
  }

  /// Renders [pages] to a fresh temp subfolder and opens the native share sheet.
  Future<void> share(
    BuildContext context, {
    required List<ShareImagePage> pages,
    required ShareImagePalette palette,
    required String date,
  }) async {
    // Capture anchor rect before any await for iPad popover support.
    final box = context.findRenderObject() as RenderBox?;
    final sharePositionOrigin =
        box != null ? box.localToGlobal(Offset.zero) & box.size : null;

    if (pages.isEmpty) return;

    final images = await _renderPages(pages: pages, palette: palette);
    if (images.isEmpty) return;

    final tempDir = await _getTempDirectory();
    final baseDir = Directory('${tempDir.path}/$_tempFolderName');
    final currentTime = _now();

    await _cleanupOldSubfolders(baseDir, currentTime);

    final runDir = Directory(
      '${baseDir.path}/${currentTime.millisecondsSinceEpoch}-${++_runCounter}',
    );
    await runDir.create(recursive: true);

    final safeDate = safeFileDate(date);
    final files = <XFile>[];
    for (var i = 0; i < images.length; i++) {
      final fileName = 'hukamnama-$safeDate-${i + 1}.png';
      final file = File('${runDir.path}/$fileName');
      await file.writeAsBytes(images[i], flush: true);
      files.add(
        XFile(
          file.path,
          mimeType: 'image/png',
          name: fileName,
        ),
      );
    }

    // The user may have closed the preview while the images were being made.
    if (!context.mounted || ModalRoute.of(context)?.isCurrent == false) return;

    await _shareFiles(
      ShareParams(
        files: files,
        text: shareText,
        sharePositionOrigin: sharePositionOrigin,
      ),
    );
  }

  /// Renders [pages] and saves them in order to the device gallery without an album.
  Future<void> save(
    BuildContext context, {
    required List<ShareImagePage> pages,
    required ShareImagePalette palette,
    required String date,
  }) async {
    if (pages.isEmpty) return;

    final images = await _renderPages(pages: pages, palette: palette);
    if (images.isEmpty) return;

    final safeDate = safeFileDate(date);
    try {
      for (var i = 0; i < images.length; i++) {
        await _saveImageBytes(
          images[i],
          name: 'hukamnama-$safeDate-${i + 1}',
        );
      }
    } on GalException catch (e) {
      if (e.type == GalExceptionType.accessDenied) {
        if (context.mounted) {
          showSacredSnackBar(
            context,
            tr('hukamnama.share.no_access'),
            icon: Icons.photo_library_outlined,
          );
        }
        return;
      }
      rethrow;
    }

    if (context.mounted) {
      showSacredSnackBar(
        context,
        trCount('hukamnama.share.saved', images.length),
        icon: Icons.check_circle_outline_rounded,
      );
    }
  }

  Future<void> _cleanupOldSubfolders(Directory baseDir, DateTime currentTime) async {
    try {
      if (!await baseDir.exists()) return;
      final cutoff = currentTime.subtract(_maxTempFolderAge);

      await for (final entity in baseDir.list(followLinks: false)) {
        if (entity is! Directory) continue;
        final name = entity.uri.pathSegments.where((s) => s.isNotEmpty).last;
        final timestampMs = int.tryParse(name.split('-').first);
        final createdAt = timestampMs != null
            ? DateTime.fromMillisecondsSinceEpoch(timestampMs)
            : (await entity.stat()).modified;

        if (createdAt.isBefore(cutoff)) {
          await entity.delete(recursive: true);
        }
      }
    } catch (e) {
      debugPrint('Failed to clean up old share folders: $e');
    }
  }
}
