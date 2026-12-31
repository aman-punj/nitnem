import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import 'share_image_layout.dart';
import 'share_image_palette.dart';
import 'share_image_painter.dart';

/// Loads the app logo and renders share image pages to 1080×1920 PNG bytes.
abstract final class ShareImageMaker {
  static const String logoAssetPath = 'assets/images/bani_sagar_logo.png';

  /// Decodes the logo asset into a [ui.Image]. Caller must dispose the image.
  static Future<ui.Image> loadLogo({AssetBundle? bundle}) async {
    final data = await (bundle ?? rootBundle).load(logoAssetPath);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    try {
      final frame = await codec.getNextFrame();
      return frame.image;
    } finally {
      codec.dispose();
    }
  }

  /// Renders a single [page] to PNG bytes at exactly 1080×1920 pixels.
  static Future<Uint8List> renderPage({
    required ShareImagePage page,
    required ShareImagePalette palette,
    ui.Image? logoImage,
    AssetBundle? bundle,
  }) async {
    ui.Image? ownedLogo;
    final logo = logoImage ?? (ownedLogo = await loadLogo(bundle: bundle));
    ui.Picture? picture;
    ui.Image? image;
    try {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(
        recorder,
        const ui.Rect.fromLTWH(
          0,
          0,
          ShareImageMetrics.width,
          ShareImageMetrics.height,
        ),
      );
      paintShareImage(
        canvas,
        page: page,
        palette: palette,
        logoImage: logo,
      );
      picture = recorder.endRecording();
      image = await picture.toImage(
        ShareImageMetrics.width.toInt(),
        ShareImageMetrics.height.toInt(),
      );
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) {
        throw StateError('Failed to encode share image as PNG.');
      }
      return bytes.buffer.asUint8List();
    } finally {
      image?.dispose();
      picture?.dispose();
      ownedLogo?.dispose();
    }
  }

  /// Renders multiple [pages] sequentially, decoding the logo once if needed.
  static Future<List<Uint8List>> renderPages({
    required List<ShareImagePage> pages,
    required ShareImagePalette palette,
    ui.Image? logoImage,
    AssetBundle? bundle,
  }) async {
    if (pages.isEmpty) return const [];
    ui.Image? ownedLogo;
    final logo = logoImage ?? (ownedLogo = await loadLogo(bundle: bundle));
    try {
      final results = <Uint8List>[];
      for (final page in pages) {
        results.add(
          await renderPage(
            page: page,
            palette: palette,
            logoImage: logo,
          ),
        );
      }
      return results;
    } finally {
      ownedLogo?.dispose();
    }
  }
}
