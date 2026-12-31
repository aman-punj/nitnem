import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../services/localization_service.dart';
import '../tokens/colors.dart';
import '../tokens/motion.dart';
import '../tokens/radius.dart';
import '../tokens/typography.dart';

/// Compact sliding pill toggle matching the Sacred Radiance palette,
/// displaying a circular icon thumb and mode label (`LISTEN` / `READ`).
class SacredModeToggle extends StatelessWidget {
  const SacredModeToggle({
    super.key,
    required this.isAudio,
    required this.onToggle,
    this.audioLabel,
    this.readLabel,
  });

  final bool isAudio;
  final VoidCallback onToggle;
  final String? audioLabel;
  final String? readLabel;

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final trackColor = isAudio ? c.primaryAccent : c.surfaceContainerLow;
    final borderColor = isAudio
        ? Colors.transparent
        : c.borderGold.withValues(alpha: 0.18);
    final thumbColor = isAudio
        ? c.onPrimary
        : (isDark ? c.surfaceContainerHighest : c.onPrimary);
    final iconColor = c.primaryAccent;
    final labelColor = isAudio ? c.onPrimary : c.textPrimary;

    return Semantics(
      button: true,
      toggled: isAudio,
      label: isAudio
          ? tr('player.listen_mode_hint')
          : tr('player.read_mode_hint'),
      child: GestureDetector(
        onTap: onToggle,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: SacredMotion.normal),
          curve: Curves.easeOutCubic,
          width: 96,
          height: 32,
          padding: const EdgeInsets.all(2.5),
          decoration: BoxDecoration(
            color: trackColor,
            borderRadius: BorderRadius.circular(SacredRadius.full),
            border: Border.all(color: borderColor, width: 0.5),
            boxShadow: [
              BoxShadow(
                color: isAudio
                    ? c.primaryAccent.withValues(alpha: 0.20)
                    : Colors.black.withValues(alpha: 0.05),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: AnimatedPadding(
                  duration: const Duration(milliseconds: SacredMotion.normal),
                  curve: Curves.easeOutCubic,
                  padding: EdgeInsets.only(
                    left: isAudio ? 29 : 6,
                    right: isAudio ? 6 : 29,
                  ),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        isAudio
                            ? audioLabel ?? tr('player.listen')
                            : readLabel ?? tr('player.read'),
                        maxLines: 1,
                        softWrap: false,
                        style: SacredTypography.labelSm.copyWith(
                          color: labelColor,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          letterSpacing:
                              LocalizationService.languageCode == 'en' ? 0.5 : 0,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              AnimatedAlign(
                duration: const Duration(milliseconds: SacredMotion.normal),
                curve: Curves.easeOutCubic,
                alignment:
                    isAudio ? Alignment.centerLeft : Alignment.centerRight,
                child: Container(
                  width: 27,
                  height: 27,
                  decoration: BoxDecoration(
                    color: thumbColor,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.12),
                        blurRadius: 4,
                        offset: const Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Center(
                    child: SvgPicture.asset(
                      isAudio
                          ? 'assets/icons/ic_mode_listen.svg'
                          : 'assets/icons/ic_mode_read.svg',
                      width: 14,
                      height: 14,
                      colorFilter: ColorFilter.mode(iconColor, BlendMode.srcIn),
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
