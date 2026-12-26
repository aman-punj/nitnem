import 'package:flutter/material.dart';

import '../../../services/localization_service.dart';
import '../tokens/colors.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';

/// Fills a screen that has nothing to show yet, with a way to try again.
class OfflineNotice extends StatelessWidget {
  const OfflineNotice({
    super.key,
    required this.message,
    required this.isOffline,
    required this.onRetry,
  });

  final String message;
  final bool isOffline;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(SacredSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isOffline ? Icons.wifi_off_rounded : Icons.error_outline_rounded,
              size: 40,
              color: c.primaryAccent,
            ),
            const SizedBox(height: SacredSpacing.md),
            Text(
              message,
              textAlign: TextAlign.center,
              style: SacredTypography.bodyMd.copyWith(color: c.textPrimary),
            ),
            const SizedBox(height: SacredSpacing.md),
            FilledButton(
              onPressed: onRetry,
              style: FilledButton.styleFrom(
                backgroundColor: c.primaryAccent,
                foregroundColor: c.onPrimary,
              ),
              child: Text(tr('common.retry')),
            ),
          ],
        ),
      ),
    );
  }
}
