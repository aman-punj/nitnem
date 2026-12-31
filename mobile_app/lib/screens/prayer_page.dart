import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:get/get.dart';
import 'package:nitnem/controllers/mini_player_controller.dart';
import 'package:nitnem/core/design_system/theme/sacred_art.dart';
import 'package:nitnem/core/design_system/tokens/colors.dart';
import 'package:nitnem/core/design_system/tokens/radius.dart';
import 'package:nitnem/core/design_system/tokens/spacing.dart';
import 'package:nitnem/core/design_system/tokens/typography.dart';
import 'package:nitnem/core/design_system/widgets/focus_transcript_line.dart';
import 'package:nitnem/core/design_system/widgets/offline_notice.dart';
import 'package:nitnem/core/design_system/widgets/sacred_app_bar.dart';
import 'package:nitnem/core/design_system/widgets/sacred_arches.dart';
import 'package:nitnem/core/design_system/widgets/sacred_loader.dart';
import 'package:nitnem/core/design_system/widgets/sacred_mode_toggle.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../controllers/prayer_controller.dart';
import '../models/content_item.dart';
import '../services/local_content_service.dart';
import '../services/localization_service.dart';
import '../services/transcript_sync_engine.dart';
import '../services/transcript_sync_service.dart';

class PrayerPage extends StatefulWidget {
  final String title;
  final String? gurmukhiTitle;
  final String audioPath;
  final String transcriptPath;
  final bool audioIsLocalFile;
  final bool transcriptIsLocalFile;
  final ContentItem? contentItem;
  final String? currentLang;
  final VoidCallback? onCollapse;
  final GestureDragUpdateCallback? onDragUpdate;
  final GestureDragEndCallback? onDragEnd;
  final GestureDragCancelCallback? onDragCancel;

  const PrayerPage({
    super.key,
    required this.title,
    this.gurmukhiTitle,
    required this.audioPath,
    required this.transcriptPath,
    this.audioIsLocalFile = false,
    this.transcriptIsLocalFile = false,
    this.contentItem,
    this.currentLang,
    this.onCollapse,
    this.onDragUpdate,
    this.onDragEnd,
    this.onDragCancel,
  });

  @override
  State<PrayerPage> createState() => _PrayerPageState();
}

class _PrayerPageState extends State<PrayerPage> {
  late PrayerController controller;
  late String _controllerTag;

  PrayerController _resolveController() {
    _controllerTag = widget.contentItem?.id ?? widget.title;
    return Get.isRegistered<PrayerController>(tag: _controllerTag)
        ? Get.find<PrayerController>(tag: _controllerTag)
        : Get.put<PrayerController>(
            PrayerController(
              transcriptSyncEngine: const TranscriptSyncEngine(),
              syncService: Get.find<TranscriptSyncService>(),
              localContentService: Get.find<LocalContentService>(),
            ),
            tag: _controllerTag,
          );
  }

  void _scheduleLoadContent() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      controller.prayerTitle.value = widget.title;
      controller.loadContent(
        audioPath: widget.audioPath,
        transcriptPath: widget.transcriptPath,
        audioIsLocalFile: widget.audioIsLocalFile,
        transcriptIsLocalFile: widget.transcriptIsLocalFile,
        item: widget.contentItem,
        currentLang: widget.currentLang,
      );
    });
  }

  @override
  void initState() {
    super.initState();
    controller = _resolveController();
    controller.setPageMounted(true);
    _scheduleLoadContent();
  }

  @override
  void didUpdateWidget(covariant PrayerPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final newTag = widget.contentItem?.id ?? widget.title;
    final isNewPrayer = newTag != _controllerTag;
    if (isNewPrayer) {
      controller.setPageMounted(false);
      controller = _resolveController();
      controller.setPageMounted(true);
    }
    if (isNewPrayer ||
        oldWidget.audioPath != widget.audioPath ||
        oldWidget.transcriptPath != widget.transcriptPath ||
        oldWidget.currentLang != widget.currentLang ||
        oldWidget.contentItem?.id != widget.contentItem?.id) {
      _scheduleLoadContent();
    } else if (oldWidget.title != widget.title) {
      // Only the app language changed, so keep the loaded content.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) controller.prayerTitle.value = widget.title;
      });
    }
  }

  @override
  void dispose() {
    controller.setPageMounted(false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final art = SacredArt.maybeOf(context);

    final handleClose = widget.onCollapse ?? () {
      if (Get.isRegistered<MiniPlayerController>()) {
        Get.find<MiniPlayerController>().collapse();
      } else {
        Navigator.maybePop(context);
      }
    };

    final scaffold = Scaffold(
      backgroundColor: art != null ? Colors.transparent : c.backgroundPrimary,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: GestureDetector(
          onVerticalDragUpdate: widget.onDragUpdate,
          onVerticalDragEnd: widget.onDragEnd,
          onVerticalDragCancel: widget.onDragCancel,
          behavior: HitTestBehavior.opaque,
          child: SacredDsAppBar(
            title: widget.title,
            transparent: art != null,
            leading: IconButton(
              icon: Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 28,
                color: art != null ? c.textPrimary : c.primaryAccent,
              ),
              onPressed: handleClose,
            ),
            appBarStyle: SacredTypography.headlineMd.copyWith(
              color: art != null ? c.textPrimary : c.primaryAccent,
              fontWeight: FontWeight.w700,
            ),
            actions: [
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(right: SacredSpacing.base),
                  child: Obx(() {
                    final isAudio =
                        controller.primaryMode.value == PrimaryMode.audio;
                    return SacredModeToggle(
                      isAudio: isAudio,
                      onToggle: () => controller.setPrimaryMode(
                        isAudio ? PrimaryMode.focus : PrimaryMode.audio,
                      ),
                    );
                  }),
                ),
              ),
            ],
          ),
        ),
      ),

      body: Obx(() {
        if (controller.isLoading.value) {
          return SacredLoader(
            text: controller.loadingTextKey.value.isEmpty
                ? ''
                : tr(controller.loadingTextKey.value),
          );
        }

        if (controller.hasNothingToShow) {
          final isOffline = controller.isOffline;
          return OfflineNotice(
            message: tr(isOffline
                ? 'offline.download_prayer'
                : 'player.load_failed'),
            isOffline: isOffline,
            onRetry: controller.retryLoad,
          );
        }

        return SafeArea(
          bottom: false,
          child: LayoutBuilder(
          builder: (context, constraints) {
            final double verticalPadding = constraints.maxHeight * 0.38;
            final double horizontalPadding = art != null
                ? PrayerArch.horizontalContentPadding(constraints.maxWidth)
                : SacredSpacing.md;

            final listView = NotificationListener<ScrollNotification>(
              onNotification: (notification) {
                if ((notification is ScrollStartNotification &&
                        notification.dragDetails != null) ||
                    (notification is ScrollUpdateNotification &&
                        notification.dragDetails != null) ||
                    (notification is UserScrollNotification &&
                        notification.direction != ScrollDirection.idle)) {
                  controller.onUserScrollStart();
                }
                return false;
              },
              child: ScrollablePositionedList.builder(
                itemScrollController: controller.itemScrollController,
                itemPositionsListener: controller.itemPositionsListener,
                itemCount: controller.segments.length + 2,
                padding: EdgeInsets.symmetric(
                  horizontal: horizontalPadding,
                ).copyWith(
                  top: verticalPadding,
                  bottom: verticalPadding,
                ),
                itemBuilder: (context, index) {
                  if (index == 0) return _buildFlowerIcon(top: true, c: c);
                  if (index == controller.segments.length + 1) {
                    return _buildFlowerIcon(top: false, c: c);
                  }

                  final segmentIndex = index - 1;
                  final segment = controller.segments[segmentIndex];

                  return Obx(() {
                    final isPlaybackHighlighted =
                        controller.primaryMode.value == PrimaryMode.audio &&
                            segmentIndex == controller.currentSegmentIndex.value;

                    final isFocusHighlighted =
                        controller.primaryMode.value == PrimaryMode.focus &&
                            segmentIndex == controller.centerFocusIndex.value;

                    final isHighlightDimmed =
                        isPlaybackHighlighted &&
                            controller.isAutoScrollPaused.value;

                    return GestureDetector(
                      onTap: () {
                        controller.showHeader();
                        controller.onTapSegment(segmentIndex);
                      },
                      onDoubleTap: () {
                        controller.showHeader();
                        controller.onDoubleTapSegment(segment, segmentIndex);
                      },
                      child: FocusTranscriptLine(
                        text: segment.forLanguage(
                          controller.languageCode.value,
                          enableHindi: controller.enableHindi.value,
                          enableEnglish: controller.enableEnglish.value,
                        ),
                        isPlaybackHighlighted: isPlaybackHighlighted,
                        isFocusHighlighted: isFocusHighlighted,
                        isFocusMode: controller.primaryMode.value == PrimaryMode.focus,
                        isHighlightDimmed: isHighlightDimmed,
                      ),
                    );
                  });
                },
              ),
            );

            return Column(
              children: [
                Expanded(
                  child: Stack(
                    children: [
                      if (art != null)
                        const Positioned.fill(
                          child: PrayerArch(),
                        ),
                      if (art != null)
                        Obx(() {
                          final isAudioMode =
                              controller.primaryMode.value == PrimaryMode.audio;
                          return ShaderMask(
                          blendMode: BlendMode.dstIn,
                          shaderCallback: (bounds) => PrayerArch.textFade(
                            bounds.size,
                            fadeBottom: isAudioMode,
                          ).createShader(bounds),
                          child: listView,
                        );
                        })
                      else
                        listView,
                      if (art == null)
                        Obx(() => controller.primaryMode.value == PrimaryMode.audio
                            ? Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                child: IgnorePointer(
                                  child: Container(
                                    height: 72,
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          c.backgroundPrimary.withValues(alpha: 0),
                                          c.backgroundPrimary.withValues(alpha: 0.9),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              )
                            : const SizedBox.shrink()),
                      Obx(() {
                        final showSyncButton =
                            controller.primaryMode.value == PrimaryMode.audio &&
                                controller.hasTimings.value &&
                                controller.isAutoScrollPaused.value &&
                                controller.currentSegmentIndex.value >= 0;
                        final isUp = controller.syncReturnDirection.value ==
                            SyncReturnDirection.up;
                        return Positioned(
                          right: SacredSpacing.marginMobile,
                          bottom: SacredSpacing.md,
                          child: AnimatedSwitcher(
                            duration: const Duration(milliseconds: 220),
                            switchInCurve: Curves.easeOutCubic,
                            switchOutCurve: Curves.easeInCubic,
                            transitionBuilder: (child, animation) =>
                                FadeTransition(
                              opacity: animation,
                              child: ScaleTransition(
                                scale: Tween<double>(begin: 0.9, end: 1.0)
                                    .animate(animation),
                                child: child,
                              ),
                            ),
                            child: showSyncButton
                                ? _SyncReturnButton(
                                    key: const ValueKey('sync_return_button'),
                                    isUp: isUp,
                                    c: c,
                                    onTap: controller.resumeAutoScroll,
                                  )
                                : const SizedBox.shrink(
                                    key: ValueKey('sync_return_hidden'),
                                  ),
                          ),
                        );
                      }),
                    ],
                  ),
                ),

                // Minimal clean player panel
                Obx(() => AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  transitionBuilder: (child, animation) => SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 1),
                      end: Offset.zero,
                    ).animate(CurvedAnimation(parent: animation, curve: Curves.easeOutCubic)),
                    child: child,
                  ),
                  child: controller.primaryMode.value == PrimaryMode.audio
                      ? _buildPlayer(context, c, art, controller)
                      : const SizedBox.shrink(key: ValueKey('focus_spacer')),
                )),
              ],
            );
          },
        ),
        );
      }),
    );

    if (art != null) {
      return DecoratedBox(
        decoration: BoxDecoration(gradient: art.pageGradient),
        child: scaffold,
      );
    }
    return scaffold;
  }

  Widget _buildPlayer(
    BuildContext context,
    SacredColors c,
    SacredArt? art,
    PrayerController controller,
  ) {
    return GestureDetector(
      key: const ValueKey('audio_player'),
      onVerticalDragUpdate: widget.onDragUpdate,
      onVerticalDragEnd: widget.onDragEnd,
      onVerticalDragCancel: widget.onDragCancel,
      behavior: HitTestBehavior.translucent,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: art == null ? c.surfaceContainerLowest : null,
          gradient: art?.panelGradient,
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(art != null ? 24 : SacredRadius.lg),
          ),
          border: Border(
            top: BorderSide(
              color: art != null
                  ? art.panelBorder
                  : c.primaryAccent.withValues(alpha: 0.12),
              width: art != null ? 1.5 : 0.5,
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: c.primaryAccent.withValues(alpha: 0.08),
              blurRadius: 32,
              spreadRadius: -4,
              offset: const Offset(0, -8),
            ),
          ],
        ),
        child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            SacredSpacing.marginMobile,
            SacredSpacing.sm,
            SacredSpacing.marginMobile,
            SacredSpacing.base,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Progress slider + time labels
              Obx(() {
                final totalMs = controller.totalDuration.value.inMilliseconds;
                final posMs = controller.currentPosition.value.inMilliseconds
                    .clamp(0, totalMs > 0 ? totalMs : 0);
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Slider(
                      min: 0,
                      max: totalMs > 0 ? totalMs.toDouble() : 0.0,
                      value: posMs.toDouble(),
                      onChanged: totalMs > 0
                          ? (value) => controller.seekToWithDebounce(
                              Duration(milliseconds: value.toInt()))
                          : null,
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: SacredSpacing.xs),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            controller.formatDuration(controller.currentPosition.value),
                            style: SacredTypography.labelSm.copyWith(color: c.textSecondary),
                          ),
                          Text(
                            controller.formatDuration(controller.totalDuration.value),
                            style: SacredTypography.labelSm.copyWith(color: c.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              }),
              const SizedBox(height: SacredSpacing.sm),

              // Playback controls
              Stack(
                alignment: Alignment.center,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _iconBtn(Icons.replay_10_rounded, c.textPrimary, 26, controller.skipBackward),
                      const SizedBox(width: SacredSpacing.xxl),
                      Obx(() => _playPauseButton(c, art, controller)),
                      const SizedBox(width: SacredSpacing.xxl),
                      _iconBtn(Icons.forward_10_rounded, c.textPrimary, 26, controller.skipForward),
                    ],
                  ),
                  Positioned(
                    left: 0,
                    child: _buildLockButton(c, art),
                  ),
                  Positioned(
                    right: 0,
                    child: Obx(() => _buildSpeedButton(context, c, art, controller)),
                  ),
                ],
              ),
              const SizedBox(height: SacredSpacing.xs),
            ],
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildSpeedButton(
    BuildContext context,
    SacredColors c,
    SacredArt? art,
    PrayerController controller,
  ) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final accent = art != null && isLight ? art.highlight : c.primaryAccent;
    return PopupMenuButton<double>(
      padding: EdgeInsets.zero,
      color: c.surfaceContainer,
      onSelected: controller.changePlaybackSpeed,
      itemBuilder: (context) => [
        PopupMenuItem(value: 0.75, child: Text('0.75x', style: TextStyle(color: c.textPrimary))),
        PopupMenuItem(value: 1.0,  child: Text('1x',    style: TextStyle(color: c.textPrimary))),
        PopupMenuItem(value: 1.25, child: Text('1.25x', style: TextStyle(color: c.textPrimary))),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: SacredSpacing.sm,
          vertical: SacredSpacing.xs,
        ),
        decoration: BoxDecoration(
          border: Border.all(color: accent.withValues(alpha: 0.35), width: 0.5),
          borderRadius: BorderRadius.circular(SacredRadius.full),
        ),
        child: Text(
          '${controller.playbackSpeed.value}x',
          style: SacredTypography.meta.copyWith(
            color: accent,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildLockButton(SacredColors c, SacredArt? art) {
    if (!Get.isRegistered<MiniPlayerController>()) return const SizedBox.shrink();
    final miniCtrl = Get.find<MiniPlayerController>();
    final isLight = Theme.of(context).brightness == Brightness.light;
    final accent = art != null && isLight ? art.highlight : c.primaryAccent;
    return Obx(() {
      final allowed = miniCtrl.allowBackgroundPlay.value;
      return IconButton(
        icon: Icon(
          allowed ? Icons.lock_open_rounded : Icons.lock_rounded,
          size: 20,
          color: allowed ? accent : c.textSecondary.withValues(alpha: 0.6),
        ),
        tooltip: allowed
            ? tr('player.plays_when_locked')
            : tr('player.pauses_when_locked'),
        onPressed: miniCtrl.toggleBackgroundPlay,
        visualDensity: VisualDensity.compact,
      );
    });
  }

  Widget _playPauseButton(
    SacredColors c,
    SacredArt? art,
    PrayerController controller,
  ) {
    return GestureDetector(
      onTap: controller.togglePlayback,
      child: Container(
        width: 60,
        height: 60,
        decoration: BoxDecoration(
          color: art == null ? c.primaryAccent : null,
          gradient: art?.accentGradient,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: c.primaryAccent.withValues(alpha: 0.22),
              blurRadius: 16,
              spreadRadius: 0,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Icon(
          controller.isPlaying.value
              ? Icons.pause_rounded
              : Icons.play_arrow_rounded,
          color: art?.onAccent ?? c.onPrimary,
          size: 34,
        ),
      ),
    );
  }

  Widget _iconBtn(IconData icon, Color color, double size, VoidCallback onTap) {
    return IconButton(
      icon: Icon(icon, color: color, size: size),
      onPressed: onTap,
      visualDensity: VisualDensity.compact,
    );
  }

  Widget _buildFlowerIcon({required bool top, required SacredColors c}) {
    return Center(
      child: Padding(
        padding: EdgeInsets.only(
          top: top ? 0 : SacredSpacing.xl,
          bottom: top ? SacredSpacing.xl : 0,
        ),
        child: Icon(
          Icons.local_florist_rounded,
          size: 36,
          color: c.primaryAccent.withValues(alpha: 0.25),
        ),
      ),
    );
  }
}

class _SyncReturnButton extends StatelessWidget {
  const _SyncReturnButton({
    super.key,
    required this.isUp,
    required this.c,
    required this.onTap,
  });

  final bool isUp;
  final SacredColors c;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isLight = Theme.of(context).brightness == Brightness.light;
    final art = SacredArt.maybeOf(context);
    final accent = art != null && isLight ? art.highlight : c.primaryAccent;
    return Semantics(
      button: true,
      label: isUp
          ? tr('player.scroll_up')
          : tr('player.scroll_down'),
      child: Material(
        color: c.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(SacredRadius.full),
        elevation: 6,
        shadowColor: Colors.black.withValues(alpha: isLight ? 0.12 : 0.35),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(SacredRadius.full),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 10,
            ),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(SacredRadius.full),
              border: Border.all(
                color: accent.withValues(alpha: 0.4),
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isUp
                      ? Icons.arrow_upward_rounded
                      : Icons.arrow_downward_rounded,
                  size: 18,
                  color: accent,
                ),
                const SizedBox(width: 6),
                Text(
                  tr('player.sync'),
                  style: SacredTypography.labelSm.copyWith(
                    letterSpacing:
                        LocalizationService.languageCode == 'en' ? null : 0,
                    color: accent,
                    fontWeight: FontWeight.w600,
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
