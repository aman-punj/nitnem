import 'dart:io';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:flutter/material.dart';

import 'localization_service.dart';

class ShareService {
  Future<void> shareApp(BuildContext context) async {
    try {
      const imageAssetPath = 'assets/images/bani_sagar_logo.png';
      const playStoreUrl =
          'https://play.google.com/store/apps/details?id=com.banisagar.app';

      final byteData = await rootBundle.load(imageAssetPath);
      final buffer = byteData.buffer;

      final tempDir = await getTemporaryDirectory();
      final tempImageFile = File('${tempDir.path}/bani_sagar_logo.png');
      await tempImageFile.writeAsBytes(buffer.asUint8List());

      // Get the rect for iOS/iPad share sheet anchor
      final box = context.findRenderObject() as RenderBox?;
      final rect = box != null
          ? box.localToGlobal(Offset.zero) & box.size
          : null;

      // In latest share_plus (12.0.0+), SharePlus.instance.share() requires ShareParams.
      // This implementation also handles iPad support via sharePositionOrigin.
      await SharePlus.instance.share(
        ShareParams(
          text: tr('share.message', {'url': playStoreUrl}),
          subject: tr('share.subject'),
          files: [XFile(tempImageFile.path)],
          sharePositionOrigin: rect,
        ),
      );
    } catch (e) {
      debugPrint('Sharing failed: $e');
    }
  }
}
