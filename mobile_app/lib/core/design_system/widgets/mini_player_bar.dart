import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../controllers/mini_player_controller.dart';
import '../../../services/localization_service.dart';
import '../tokens/colors.dart';
import '../tokens/radius.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';
import 'cached_svg_image.dart';

class MiniPlayerBar extends StatelessWidget {
  static const double barHeight = 60.0;

  final VoidCallback? onTap;
  final GestureDragUpdateCallback? onVerticalDragUpdate;
  final GestureDragEndCallback? onVerticalDragEnd;
  final GestureDragCancelCallback? onVerticalDragCancel;

  const MiniPlayerBar({
    super.key,
    this.onTap,
    this.onVerticalDragUpdate,
    this.onVerticalDragEnd,
    this.onVerticalDragCancel,
  });

  @override
  Widget build(BuildContext context) {
    final ctrl = Get.find<MiniPlayerController>();
    final c = SacredColors.of(context);

    return Obx(() {
      if (!ctrl.isActive.value) return const SizedBox.shrink();

      final total = ctrl.totalDuration.value.inMilliseconds;
      final progress = total > 0
          ? (ctrl.position.value.inMilliseconds / total).clamp(0.0, 1.0)
          : 0.0;

      return GestureDetector(
        onTap: onTap ?? ctrl.expand,
        onVerticalDragUpdate: onVerticalDragUpdate,
        onVerticalDragEnd: onVerticalDragEnd,
        onVerticalDragCancel: onVerticalDragCancel,
        behavior: HitTestBehavior.opaque,
        child: Material(
          color: c.surfaceContainerLowest,
          child: Container(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: c.primaryAccent.withValues(alpha: 0.14),
                  width: 0.5,
                ),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top Mini Progress bar
                _ProgressBar(
                  progress: ctrl.isLive.value ? null : progress,
                  c: c,
                ),

                SafeArea(
                  top: false,
                  child: SizedBox(
                    height: barHeight - 2,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: SacredSpacing.gutter,
                      ),
                      child: Row(
                        children: [
                          _Thumbnail(url: ctrl.thumbnailUrl.value, c: c),
                          const SizedBox(width: SacredSpacing.sm),
                          Expanded(
                            // The bar has a fixed height for two lines.
                            child: MediaQuery.withClampedTextScaling(
                              maxScaleFactor: 1.15,
                              child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  ctrl.displayTitle,
                                  style: SacredTypography.bodyMd.copyWith(
                                    color: c.textPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  _buildSubtitle(ctrl),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: SacredTypography.meta.copyWith(
                                    color: ctrl.isLive.value
                                        ? c.primaryAccent
                                        : c.textSecondary.withValues(alpha: 0.7),
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                              ),
                            ),
                          ),
                          const SizedBox(width: SacredSpacing.sm),
                          _PlayPauseButton(ctrl: ctrl, c: c),
                          const SizedBox(width: 4),
                          GestureDetector(
                            onTap: ctrl.dismiss,
                            behavior: HitTestBehavior.opaque,
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: Icon(
                                Icons.close_rounded,
                                size: 18,
                                color: c.textSecondary.withValues(alpha: 0.5),
                              ),
                            ),
                          ),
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
    });
  }
  String _buildSubtitle(MiniPlayerController ctrl) {
    if (ctrl.isLive.value) {
      final sub = ctrl.subtitle.value;
      return '${tr('stream.live_badge')} · '
          '${sub.isNotEmpty ? sub : tr('common.live_kirtan')}';
    }
    final timeStr =
        '${ctrl.formatDuration(ctrl.position.value)} / ${ctrl.formatDuration(ctrl.totalDuration.value)}';
    if (ctrl.subtitle.value.isNotEmpty) {
      return '${ctrl.subtitle.value} · $timeStr';
    }
    return timeStr;
  }
}


class _ProgressBar extends StatelessWidget {
  const _ProgressBar({required this.progress, required this.c});

  final double? progress;
  final SacredColors c;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 2,
      child: LinearProgressIndicator(
        value: progress ?? 1.0,
        backgroundColor: c.primaryAccent.withValues(alpha: 0.08),
        valueColor: AlwaysStoppedAnimation<Color>(
          c.primaryAccent.withValues(alpha: progress == null ? 0.55 : 0.7),
        ),
        minHeight: 2,
      ),
    );
  }
}

class _PlayPauseButton extends StatelessWidget {
  const _PlayPauseButton({required this.ctrl, required this.c});

  final MiniPlayerController ctrl;
  final SacredColors c;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: ctrl.togglePlayback,
      behavior: HitTestBehavior.opaque,
      child: Obx(() => Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: c.primaryAccent,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: c.primaryAccent.withValues(alpha: 0.3),
              blurRadius: 10,
              spreadRadius: 0,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: ctrl.isBuffering.value
            ? Padding(
                padding: const EdgeInsets.all(11),
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: c.onPrimary,
                ),
              )
            : Icon(
                ctrl.showsPause
                    ? Icons.pause_rounded
                    : Icons.play_arrow_rounded,
                color: c.onPrimary,
                size: 22,
              ),
      )),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  const _Thumbnail({required this.url, required this.c});

  final String url;
  final SacredColors c;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(SacredRadius.sm),
        color: c.surfaceContainerLow,
        border: Border.all(
          color: c.primaryAccent.withValues(alpha: 0.15),
          width: 0.5,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: url.isNotEmpty
          ? (url.toLowerCase().endsWith('.svg')
              ? Padding(
                  padding: const EdgeInsets.all(10),
                  child: CachedSvgImage(
                    url: url,
                    colorFilter: ColorFilter.mode(c.primaryAccent, BlendMode.srcIn),
                    placeholderBuilder: (_) => _FallbackIcon(c: c),
                    errorWidget: _FallbackIcon(c: c),
                  ),
                )
              : CachedNetworkImage(
                  imageUrl: url,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => _FallbackIcon(c: c),
                  errorWidget: (_, __, ___) => _FallbackIcon(c: c),
                ))
          : _FallbackIcon(c: c),
    );
  }
}

class _FallbackIcon extends StatelessWidget {
  const _FallbackIcon({required this.c});
  final SacredColors c;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Icon(
        Icons.spa_rounded,
        size: 20,
        color: c.primaryAccent.withValues(alpha: 0.6),
      ),
    );
  }
}
