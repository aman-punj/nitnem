import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../theme/sacred_art.dart';
import '../tokens/colors.dart';
import '../tokens/motion.dart';
import '../tokens/typography.dart';

class FocusTranscriptLine extends StatelessWidget {
  const FocusTranscriptLine({
    super.key,
    required this.text,
    required this.isPlaybackHighlighted,
    required this.isFocusHighlighted,
    required this.isFocusMode,
    this.isHighlightDimmed = false,
  });

  final String text;
  final bool isPlaybackHighlighted;
  final bool isFocusHighlighted;
  final bool isFocusMode;
  final bool isHighlightDimmed;

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final art = SacredArt.maybeOf(context);
    final isHighlighted = isPlaybackHighlighted || isFocusHighlighted;
    final isDimmedHighlight = isHighlighted && isHighlightDimmed;

    if (art != null) {
      final double opacity = isHighlighted
          ? (isDimmedHighlight ? 0.65 : 1.0)
          : (isFocusMode ? 0.45 : 1.0);
      final double scale = (isHighlighted && !isDimmedHighlight) ? 1.04 : 1.0;
      final Color textColor = isHighlighted
          ? (isDimmedHighlight
              ? Color.lerp(art.prayerText, art.highlight, 0.45)!
              : art.highlight)
          : art.prayerText;

      return AnimatedScale(
        duration: const Duration(milliseconds: SacredMotion.slow),
        scale: scale,
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: SacredMotion.normal),
          opacity: opacity,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
            child: Obx(() => Text(
              text,
              textAlign: TextAlign.center,
              style: SacredTypography.transcript.copyWith(
                color: textColor,
                fontWeight: isHighlighted ? FontWeight.w600 : FontWeight.w500,
              ),
            )),
          ),
        ),
      );
    }

    final double opacity = isHighlighted
        ? (isDimmedHighlight ? 0.65 : 1.0)
        : (isFocusMode ? 0.25 : 0.6);

    final double scale = (isHighlighted && !isDimmedHighlight) ? 1.02 : 1.0;

    final Color textColor = isHighlighted
        ? (isDimmedHighlight
            ? Color.lerp(c.textPrimary, c.primaryAccent, 0.45)!
            : c.primaryAccent)
        : c.textPrimary;

    return AnimatedScale(
      duration: const Duration(milliseconds: SacredMotion.slow),
      scale: scale,
      curve: Curves.easeOutCubic,
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: SacredMotion.normal),
        opacity: opacity,
        child: Container(
          width: double.infinity,
          margin: const EdgeInsets.symmetric(vertical: 12),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            children: [
              Obx(() => Text(
                text,
                textAlign: TextAlign.center,
                style: SacredTypography.transcript.copyWith(
                  color: textColor,
                  fontWeight: FontWeight.w500,
                  shadows: (isHighlighted && !isDimmedHighlight)
                      ? [
                          Shadow(
                            color: c.primaryAccent.withValues(alpha: 0.3),
                            blurRadius: 15,
                          ),
                        ]
                      : null,
                ),
              )),
              AnimatedOpacity(
                duration: const Duration(milliseconds: SacredMotion.normal),
                opacity: isHighlighted ? (isDimmedHighlight ? 0.4 : 1.0) : 0.0,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: SacredMotion.normal),
                  margin: const EdgeInsets.only(top: 8),
                  height: 1,
                  width: isHighlighted ? (isDimmedHighlight ? 24 : 40) : 0,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.transparent,
                        c.primaryAccent.withValues(
                          alpha: isDimmedHighlight ? 0.3 : 0.5,
                        ),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
