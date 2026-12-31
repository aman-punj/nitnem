import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../controllers/mini_player_controller.dart';
import '../../../models/content_item.dart';
import '../../../screens/prayer_page.dart';
import '../../../screens/stream_player_page.dart';
import '../tokens/colors.dart';
import 'mini_player_bar.dart';

class ExpandablePlayerOverlay extends StatefulWidget {
  final Widget child;

  const ExpandablePlayerOverlay({
    super.key,
    required this.child,
  });

  @override
  State<ExpandablePlayerOverlay> createState() => _ExpandablePlayerOverlayState();
}

class _ExpandablePlayerOverlayState extends State<ExpandablePlayerOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animCtrl;
  late final MiniPlayerController _playerCtrl;

  @override
  void initState() {
    super.initState();
    _playerCtrl = Get.find<MiniPlayerController>();

    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
      value: _playerCtrl.isExpanded.value ? 1.0 : 0.0,
    );

    _animCtrl.addListener(() {
      _playerCtrl.expandProgress.value = _animCtrl.value;
      if (_animCtrl.value == 0.0) {
        _playerCtrl.isExpanded.value = false;
      } else if (_animCtrl.value == 1.0) {
        _playerCtrl.isExpanded.value = true;
      }
    });

    _playerCtrl.animationController = _animCtrl;
  }

  @override
  void dispose() {
    if (_playerCtrl.animationController == _animCtrl) {
      _playerCtrl.animationController = null;
    }
    _animCtrl.dispose();
    super.dispose();
  }

  void _handleDragUpdate(DragUpdateDetails details, double dragDistance) {
    if (_playerCtrl.navArgs == null || dragDistance <= 0) return;
    final delta = (details.primaryDelta ?? 0.0) / dragDistance;
    _animCtrl.value = (_animCtrl.value - delta).clamp(0.0, 1.0);
  }

  void _handleDragEnd(DragEndDetails details) {
    if (_playerCtrl.navArgs == null) return;
    final velocity = details.primaryVelocity ?? 0.0;
    if (velocity < -300) {
      _playerCtrl.expand();
    } else if (velocity > 300) {
      _playerCtrl.collapse();
    } else {
      _snapToNearest();
    }
  }

  void _handleDragCancel() {
    if (_playerCtrl.navArgs == null) return;
    if (_animCtrl.value > 0.0 && _animCtrl.value < 1.0) {
      _snapToNearest();
    }
  }

  void _snapToNearest() {
    final threshold = _playerCtrl.isExpanded.value ? 0.6 : 0.2;
    if (_animCtrl.value < threshold) {
      _playerCtrl.collapse();
    } else {
      _playerCtrl.expand();
    }
  }

  /// One page for the whole kirtan queue: a new one on every track would drop a
  /// tap that is in progress. Anything else gets a page of its own.
  Key _streamPageKey(PrayerNavArgs args) {
    final queued = !args.isLiveStream &&
        args.contentItem?.type == ContentType.shabad;
    final id = queued ? 'queue' : args.contentItem?.id ?? args.audioPath;
    return ValueKey('stream_${id}_${args.currentLang ?? ''}');
  }

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final mediaQuery = MediaQuery.of(context);
    final screenWidth = mediaQuery.size.width;
    final screenHeight = mediaQuery.size.height;
    final bottomPadding = mediaQuery.padding.bottom;
    final totalMiniHeight = MiniPlayerBar.barHeight + bottomPadding;

    return Obx(() {
      final isActive = _playerCtrl.isActive.value;
      final navArgs = _playerCtrl.navArgs;
      final hasDock = isActive &&
          _playerCtrl.hasPlayedEnough.value &&
          navArgs != null;
      final dragDistance = hasDock
          ? (screenHeight - totalMiniHeight).clamp(1.0, screenHeight)
          : screenHeight;

      return PopScope(
        canPop: !_playerCtrl.isExpanded.value,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop && _playerCtrl.isExpanded.value) {
            _playerCtrl.collapse();
          }
        },
        child: Material(
          color: c.backgroundPrimary,
          child: Stack(
            children: [
              // 1. Main home view with bottom inset while mini-player dock is active
              AnimatedPadding(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                padding: EdgeInsets.only(
                  bottom: hasDock ? totalMiniHeight : 0,
                ),
                child: widget.child,
              ),

              // 2. Unified YouTube-Music-style expandable player / docked mini bar
              if (navArgs != null)
                AnimatedBuilder(
                  animation: _animCtrl,
                  child: navArgs.isOnlineAudio
                      ? StreamPlayerPage(
                          key: _streamPageKey(navArgs),
                          title: navArgs.displayTitle,
                          gurmukhiTitle: navArgs.gurmukhiTitle,
                          audioUrl: navArgs.audioPath,
                          artist: navArgs.artist,
                          sourceName: navArgs.sourceName,
                          thumbnailUrl:
                              navArgs.contentItem?.thumbnail ?? navArgs.contentItem?.iconUrl,
                          contentItem: navArgs.contentItem,
                          isLive: navArgs.isLiveStream,
                          autoPlay: navArgs.autoPlay,
                          onCollapse: _playerCtrl.collapse,
                          onDragUpdate: (d) => _handleDragUpdate(d, dragDistance),
                          onDragEnd: _handleDragEnd,
                          onDragCancel: _handleDragCancel,
                        )
                      : PrayerPage(
                          key: ValueKey(
                            '${navArgs.contentItem?.id ?? navArgs.title}_${navArgs.currentLang ?? ''}',
                          ),
                          title: navArgs.displayTitle,
                          gurmukhiTitle: navArgs.gurmukhiTitle,
                          audioPath: navArgs.audioPath,
                          transcriptPath: navArgs.transcriptPath,
                          audioIsLocalFile: navArgs.audioIsLocalFile,
                          transcriptIsLocalFile: navArgs.transcriptIsLocalFile,
                          contentItem: navArgs.contentItem,
                          currentLang: navArgs.currentLang,
                          onCollapse: _playerCtrl.collapse,
                          onDragUpdate: (d) => _handleDragUpdate(d, dragDistance),
                          onDragEnd: _handleDragEnd,
                          onDragCancel: _handleDragCancel,
                        ),
                  builder: (context, child) {
                    final progress = _animCtrl.value;
                    final dockHeight = hasDock ? totalMiniHeight : 0.0;
                    final topOffset = (1.0 - progress) * (screenHeight - dockHeight);
                    final currentHeight =
                        dockHeight + progress * (screenHeight - dockHeight);
                    final miniOpacity =
                        hasDock ? (1.0 - (progress / 0.25)).clamp(0.0, 1.0) : 0.0;
                    final fullOpacity = hasDock
                        ? ((progress - 0.10) / 0.40).clamp(0.0, 1.0)
                        : 1.0;
                    final isCollapsed =
                        progress <= 0.0 && !_playerCtrl.isExpanded.value;
                    final surfaceColor = hasDock
                        ? Color.lerp(
                            c.surfaceContainerLowest,
                            c.backgroundPrimary,
                            progress,
                          )!
                        : c.backgroundPrimary;

                    // Keep a single stable ancestor tree regardless of `hasDock` so
                    // `PrayerPage` / `ScrollablePositionedList` are never unmounted
                    // when `hasPlayedEnough` turns true 1s into playback.
                    return Positioned(
                      top: topOffset,
                      left: 0,
                      right: 0,
                      height: currentHeight,
                      child: ColoredBox(
                        color: surfaceColor,
                        child: ClipRect(
                          child: Stack(
                            children: [
                              OverflowBox(
                                alignment: Alignment.topCenter,
                                minWidth: screenWidth,
                                maxWidth: screenWidth,
                                minHeight: screenHeight,
                                maxHeight: screenHeight,
                                child: Visibility(
                                  visible: !isCollapsed,
                                  maintainState: true,
                                  child: IgnorePointer(
                                    ignoring: isCollapsed ||
                                        (hasDock && progress < 0.2),
                                    child: Opacity(
                                      opacity: fullOpacity,
                                      child: child!,
                                    ),
                                  ),
                                ),
                              ),
                              if (hasDock)
                                // Keep MiniPlayerBar mounted throughout the drag gesture
                                // so upward drags past miniOpacity == 0 still receive onDragEnd.
                                Positioned(
                                  top: 0,
                                  left: 0,
                                  right: 0,
                                  child: IgnorePointer(
                                    ignoring: progress > 0.05,
                                    child: Opacity(
                                      opacity: miniOpacity,
                                      child: MiniPlayerBar(
                                        onTap: _playerCtrl.expand,
                                        onVerticalDragUpdate: (d) =>
                                            _handleDragUpdate(d, dragDistance),
                                        onVerticalDragEnd: _handleDragEnd,
                                        onVerticalDragCancel: _handleDragCancel,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      );
    });
  }
}
