import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../models/content_item.dart';
import '../../../services/localization_service.dart';
import '../tokens/colors.dart';
import '../tokens/radius.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';

/// Audio-first tile for `ContentType.shabad` items showing primary/secondary
/// title, Ragi artist, and formatted track duration.
class ShabadAudioTile extends StatelessWidget {
  const ShabadAudioTile({
    super.key,
    required this.primaryTitle,
    required this.secondaryTitle,
    this.artist,
    this.durationSeconds,
    this.isPlaying = false,
    required this.onTap,
  });

  final String primaryTitle;
  final String secondaryTitle;
  final String? artist;
  final int? durationSeconds;
  final bool isPlaying;
  final VoidCallback onTap;

  static String? formatDuration(int? seconds) {
    if (seconds == null || seconds <= 0) return null;
    final mins = seconds ~/ 60;
    final secs = seconds % 60;
    return '$mins:${secs.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final durationLabel = formatDuration(durationSeconds);
    final showSecondary =
        secondaryTitle.isNotEmpty && secondaryTitle != primaryTitle;
    final hasArtist = artist != null && artist!.trim().isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: SacredSpacing.base,
        vertical: 5,
      ),
      child: Material(
        color: c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(SacredRadius.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(SacredRadius.md),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: SacredSpacing.sm + 2,
              vertical: SacredSpacing.sm,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(SacredRadius.md),
              border: Border.all(
                color: isPlaying
                    ? c.primaryAccent
                    : c.borderGold.withValues(alpha: 0.16),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isPlaying
                        ? c.primaryAccent
                        : c.primaryAccent.withValues(alpha: 0.14),
                  ),
                  child: Icon(
                    isPlaying
                        ? Icons.graphic_eq_rounded
                        : Icons.play_arrow_rounded,
                    color: isPlaying ? c.onPrimary : c.primaryAccent,
                    size: 22,
                  ),
                ),
                const SizedBox(width: SacredSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        primaryTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SacredTypography.bodyMd.copyWith(
                          color: c.primary,
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                          height: 1.3,
                        ),
                      ),
                      if (showSecondary) ...[
                        const SizedBox(height: 1),
                        Text(
                          secondaryTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SacredTypography.bodySm.copyWith(
                            color: c.textPrimary.withValues(alpha: 0.85),
                            fontSize: 12.5,
                            height: 1.3,
                          ),
                        ),
                      ],
                      if (hasArtist) ...[
                        const SizedBox(height: 2),
                        Text(
                          artist!.trim(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SacredTypography.meta.copyWith(
                            color: c.textSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (durationLabel != null) ...[
                  const SizedBox(width: SacredSpacing.base),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: c.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(SacredRadius.full),
                    ),
                    child: Text(
                      durationLabel,
                      style: SacredTypography.labelSm.copyWith(
                        color: c.textSecondary,
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ] else ...[
                  const SizedBox(width: SacredSpacing.xs),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: c.textSecondary,
                    size: 18,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tile for `ContentType.audio_stream` (LIVE radio) and
/// `ContentType.youtube_live` (VIDEO stream).
class LiveStreamTile extends StatelessWidget {
  const LiveStreamTile({
    super.key,
    required this.type,
    required this.primaryTitle,
    required this.subtitle,
    this.isPlaying = false,
    required this.onTap,
  });

  final ContentType type;
  final String primaryTitle;
  final String subtitle;
  final bool isPlaying;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final isAudioStream = type == ContentType.audio_stream;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: SacredSpacing.base,
        vertical: 5,
      ),
      child: Material(
        color: c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(SacredRadius.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(SacredRadius.md),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: SacredSpacing.sm + 2,
              vertical: SacredSpacing.sm,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(SacredRadius.md),
              border: Border.all(
                color: isPlaying
                    ? c.primaryAccent
                    : c.borderGold.withValues(alpha: 0.2),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(SacredRadius.sm + 4),
                    color: c.primaryAccent.withValues(alpha: 0.12),
                  ),
                  child: isAudioStream
                      ? Icon(
                          isPlaying
                              ? Icons.graphic_eq_rounded
                              : Icons.podcasts_rounded,
                          color: c.primaryAccent,
                          size: 20,
                        )
                      : SvgPicture.asset(
                          'assets/icons/ic_live.svg',
                          colorFilter: ColorFilter.mode(
                            c.primaryAccent,
                            BlendMode.srcIn,
                          ),
                        ),
                ),
                const SizedBox(width: SacredSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        primaryTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SacredTypography.bodyMd.copyWith(
                          color: c.primary,
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                          height: 1.3,
                        ),
                      ),
                      if (subtitle.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SacredTypography.meta.copyWith(
                            color: c.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: SacredSpacing.base),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: isAudioStream
                        ? const Color(0xFF34D399).withValues(alpha: 0.14)
                        : c.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(SacredRadius.full),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isAudioStream) ...[
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xFF34D399),
                          ),
                        ),
                        const SizedBox(width: 5),
                      ],
                      Text(
                        isAudioStream
                            ? (isPlaying ? tr('tile.playing') : tr('tile.live'))
                            : tr('tile.video'),
                        style: SacredTypography.labelSm.copyWith(
                          fontSize: 10,
                          letterSpacing:
                              LocalizationService.languageCode == 'en' ? 0.6 : 0,
                          color: isAudioStream
                              ? const Color(0xFF34D399)
                              : c.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
