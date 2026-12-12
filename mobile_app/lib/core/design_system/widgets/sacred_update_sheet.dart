import 'dart:io';

import 'package:flutter/material.dart';
import 'package:nitnem/core/design_system/widgets/sacred_app_sheet.dart';
import 'package:url_launcher/url_launcher.dart';

class SacredUpdateSheet extends StatelessWidget {
  final String title;
  final String body;
  final String primaryButtonText;
  final String? secondaryButtonText;
  final String storeUrl;
  final VoidCallback? onSecondaryPressed;
  final bool dismissOnPrimary;

  static const _defaultAndroidStoreUrl =
      'https://play.google.com/store/apps/details?id=com.banisagar.app';

  const SacredUpdateSheet({
    super.key,
    required this.title,
    required this.body,
    required this.primaryButtonText,
    this.secondaryButtonText,
    required this.storeUrl,
    this.onSecondaryPressed,
    this.dismissOnPrimary = false,
  });

  @override
  Widget build(BuildContext context) {
    return SacredAppSheet(
      title: title,
      body: body,
      primaryButtonText: primaryButtonText,
      secondaryButtonText: secondaryButtonText,
      onSecondaryPressed: onSecondaryPressed,
      type: SacredAppSheetType.update,
      onPrimaryPressed: () async {
        final trimmed = storeUrl.trim();
        final effectiveUrl = trimmed.isNotEmpty
            ? trimmed
            : (Platform.isAndroid ? _defaultAndroidStoreUrl : '');
        if (effectiveUrl.isNotEmpty) {
          final uri = Uri.tryParse(effectiveUrl);
          if (uri != null) {
            try {
              await launchUrl(uri, mode: LaunchMode.externalApplication);
            } catch (_) {}
          }
        }
        if (dismissOnPrimary && context.mounted) {
          Navigator.of(context).maybePop();
        }
      },
    );
  }
}
