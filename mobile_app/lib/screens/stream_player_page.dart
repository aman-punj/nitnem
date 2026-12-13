import 'dart:async';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:path_provider/path_provider.dart';

import '../bindings/di.dart';
import '../controllers/mini_player_controller.dart';
import '../core/design_system/tokens/colors.dart';
import '../core/design_system/tokens/radius.dart';
import '../core/design_system/tokens/spacing.dart';
import '../core/design_system/tokens/typography.dart';
import '../core/design_system/widgets/cached_svg_image.dart';
import '../core/design_system/widgets/sacred_app_bar.dart';
import '../models/content_item.dart';
import '../services/audio_playback_service.dart';

class StreamPlayerPage extends StatefulWidget {
  final String title;
  final String? gurmukhiTitle;
  final String audioUrl;
  final String? artist;
  final String? sourceName;
  final String? thumbnailUrl;
  final ContentItem? contentItem;
  final bool isLive;
  final bool autoPlay;
  final VoidCallback? onCollapse;
  final GestureDragUpdateCallback? onDragUpdate;
  final GestureDragEndCallback? onDragEnd;
  final GestureDragCancelCallback? onDragCancel;

  const StreamPlayerPage({
    super.key,
    required this.title,
    this.gurmukhiTitle,
    required this.audioUrl,
    this.artist,
    this.sourceName,
    this.thumbnailUrl,
    this.contentItem,
    this.isLive = false,
    this.autoPlay = true,
    this.onCollapse,
    this.onDragUpdate,
    this.onDragEnd,
    this.onDragCancel,
  });

  @override
  State<StreamPlayerPage> createState() => _StreamPlayerPageState();
}

class _StreamPlayerPageState extends State<StreamPlayerPage> {
  late final AudioPlaybackService _playbackService;
  Uri? _fallbackArtUri;
  bool _isInitializing = false;

  String get _resolvedKey => widget.contentItem?.id ?? widget.audioUrl;

  @override
  void initState() {
    super.initState();
    _playbackService = Get.find<AudioPlaybackService>();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadStreamIfNeeded();
    });
  }

  @override
  void didUpdateWidget(covariant StreamPlayerPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.audioUrl != widget.audioUrl ||
        oldWidget.contentItem?.id != widget.contentItem?.id ||
        oldWidget.isLive != widget.isLive) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadStreamIfNeeded();
      });
    }
  }

  Future<Uri?> _resolveArtworkUri() async {
    final thumb = widget.thumbnailUrl;
    if (thumb != null &&
        thumb.startsWith('https://') &&
        !thumb.toLowerCase().endsWith('.svg')) {
      return Uri.tryParse(thumb);
    }

    if (_fallbackArtUri != null) return _fallbackArtUri;
    try {
      final bytes = await rootBundle.load('assets/images/bani_sagar_logo_black_bg.png');
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/bani_sagar_logo_notification.png');
      await file.writeAsBytes(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        flush: true,
      );
      _fallbackArtUri = Uri.file(file.path);
      return _fallbackArtUri;
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadStreamIfNeeded({bool forceReload = false}) async {
    if (_isInitializing) return;
    if (!forceReload && _playbackService.isLoadedFor(_resolvedKey)) {
      return;
    }

    _isInitializing = true;
    try {
      await DependencyInjection.audioBackgroundReady;
      if (!mounted) return;

      final artUri = await _resolveArtworkUri();
      final artistLabel = (widget.artist != null && widget.artist!.trim().isNotEmpty)
          ? widget.artist!.trim()
          : (widget.sourceName ?? (widget.isLive ? 'Live Kirtan' : 'Gurbani Shabad'));

      final loaded = await _playbackService.loadAudio(
        audioPath: widget.audioUrl,
        isLocalFile: false,
        title: widget.title,
        artworkUri: artUri,
        contentId: _resolvedKey,
        artist: artistLabel,
        isLive: widget.isLive,
      );

      if (loaded && widget.autoPlay && mounted) {
        await _playbackService.play();
      }
    } finally {
      _isInitializing = false;
    }
  }

  String _formatDuration(Duration duration) {
    final hours = duration.inHours;
    final minutes = duration.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = duration.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:$minutes:$seconds';
    }
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final handleClose = widget.onCollapse ?? () {
      if (Get.isRegistered<MiniPlayerController>()) {
        Get.find<MiniPlayerController>().collapse();
      } else {
        Navigator.maybePop(context);
      }
    };

    return Scaffold(
      backgroundColor: c.backgroundPrimary,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(kToolbarHeight),
        child: GestureDetector(
          onVerticalDragUpdate: widget.onDragUpdate,
          onVerticalDragEnd: widget.onDragEnd,
          onVerticalDragCancel: widget.onDragCancel,
          behavior: HitTestBehavior.opaque,
          child: SacredDsAppBar(
            title: widget.isLive ? 'Live Kirtan' : 'Shabad Audio',
            leading: IconButton(
              icon: Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 28,
                color: c.primaryAccent,
              ),
              onPressed: handleClose,
            ),
            appBarStyle: SacredTypography.headlineMd.copyWith(
              color: c.primaryAccent,
              fontWeight: FontWeight.w700,
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: SacredSpacing.base),
                child: Center(child: _buildHeaderBadge(c)),
              ),
            ],
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: GestureDetector(
                onVerticalDragUpdate: widget.onDragUpdate,
                onVerticalDragEnd: widget.onDragEnd,
                onVerticalDragCancel: widget.onDragCancel,
                behavior: HitTestBehavior.translucent,
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: SacredSpacing.xl,
                      vertical: SacredSpacing.lg,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _buildArtwork(c),
                        const SizedBox(height: SacredSpacing.xl),
                        if (widget.gurmukhiTitle != null &&
                            widget.gurmukhiTitle!.isNotEmpty &&
                            widget.gurmukhiTitle != widget.title) ...[
                          Text(
                            widget.gurmukhiTitle!,
                            textAlign: TextAlign.center,
                            style: SacredTypography.headlineMd.copyWith(
                              color: c.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: SacredSpacing.xs),
                        ],
                        Text(
                          widget.title,
                          textAlign: TextAlign.center,
                          style: SacredTypography.headlineMd.copyWith(
                            color: c.textPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (widget.artist != null &&
                            widget.artist!.trim().isNotEmpty) ...[
                          const SizedBox(height: SacredSpacing.sm),
                          Text(
                            widget.artist!,
                            textAlign: TextAlign.center,
                            style: SacredTypography.bodyMd.copyWith(
                              color: c.textSecondary,
                            ),
                          ),
                        ],
                        if (widget.sourceName != null &&
                            widget.sourceName!.trim().isNotEmpty) ...[
                          const SizedBox(height: SacredSpacing.sm),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: SacredSpacing.md,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: c.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(SacredRadius.full),
                              border: Border.all(
                                color: c.borderGold.withValues(alpha: 0.25),
                                width: 0.5,
                              ),
                            ),
                            child: Text(
                              'Streamed via ${widget.sourceName}',
                              style: SacredTypography.meta.copyWith(
                                color: c.textSecondary,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: SacredSpacing.lg),
                        Obx(() {
                          final error = _playbackService.errorMessage.value;
                          if (error == null) return const SizedBox.shrink();
                          return Container(
                            padding: const EdgeInsets.all(SacredSpacing.md),
                            decoration: BoxDecoration(
                              color: c.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(SacredRadius.md),
                              border: Border.all(
                                color: c.primaryAccent.withValues(alpha: 0.35),
                              ),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  error,
                                  textAlign: TextAlign.center,
                                  style: SacredTypography.bodySm.copyWith(
                                    color: c.textSecondary,
                                  ),
                                ),
                                const SizedBox(height: SacredSpacing.sm),
                                TextButton.icon(
                                  onPressed: () =>
                                      _loadStreamIfNeeded(forceReload: true),
                                  icon: Icon(
                                    Icons.refresh_rounded,
                                    color: c.primaryAccent,
                                    size: 18,
                                  ),
                                  label: Text(
                                    'Retry stream',
                                    style: TextStyle(color: c.primaryAccent),
                                  ),
                                ),
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            _buildPlayerDeck(context, c),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderBadge(SacredColors c) {
    final label = widget.isLive ? 'LIVE' : (widget.sourceName ?? 'STREAM');
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: SacredSpacing.sm,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: widget.isLive
            ? c.primaryAccent.withValues(alpha: 0.16)
            : c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(SacredRadius.full),
        border: Border.all(
          color: c.primaryAccent.withValues(alpha: 0.35),
          width: 0.5,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.isLive) ...[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: c.primaryAccent,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 5),
          ],
          Text(
            label,
            style: SacredTypography.labelSm.copyWith(
              color: c.primaryAccent,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildArtwork(SacredColors c) {
    final thumb = widget.thumbnailUrl;
    return Container(
      width: 188,
      height: 188,
      decoration: BoxDecoration(
        color: c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(SacredRadius.xl),
        border: Border.all(
          color: c.primaryAccent.withValues(alpha: 0.28),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: c.primaryAccent.withValues(alpha: 0.12),
            blurRadius: 36,
            spreadRadius: -4,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: thumb != null && thumb.isNotEmpty
          ? (thumb.toLowerCase().endsWith('.svg')
              ? Padding(
                  padding: const EdgeInsets.all(48),
                  child: CachedSvgImage(
                    url: thumb,
                    colorFilter: ColorFilter.mode(c.primaryAccent, BlendMode.srcIn),
                    placeholderBuilder: (_) => _buildFallbackArtwork(c),
                    errorWidget: _buildFallbackArtwork(c),
                  ),
                )
              : CachedNetworkImage(
                  imageUrl: thumb,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => _buildFallbackArtwork(c),
                  errorWidget: (_, __, ___) => _buildFallbackArtwork(c),
                ))
          : _buildFallbackArtwork(c),
    );
  }

  Widget _buildFallbackArtwork(SacredColors c) {
    return Padding(
      padding: const EdgeInsets.all(52),
      child: SvgPicture.asset(
        widget.isLive ? 'assets/icons/ic_live.svg' : 'assets/icons/ic_bani.svg',
        colorFilter: ColorFilter.mode(c.primaryAccent, BlendMode.srcIn),
      ),
    );
  }

  Widget _buildPlayerDeck(BuildContext context, SacredColors c) {
    return GestureDetector(
      onVerticalDragUpdate: widget.onDragUpdate,
      onVerticalDragEnd: widget.onDragEnd,
      onVerticalDragCancel: widget.onDragCancel,
      behavior: HitTestBehavior.translucent,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: c.surfaceContainerLowest,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(SacredRadius.lg),
          ),
          border: Border(
            top: BorderSide(
              color: c.primaryAccent.withValues(alpha: 0.12),
              width: 0.5,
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
              SacredSpacing.base,
              SacredSpacing.marginMobile,
              SacredSpacing.base,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.isLive)
                  _buildLiveStatusRow(c)
                else
                  _buildSeekSlider(c),
                const SizedBox(height: SacredSpacing.sm),
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (!widget.isLive) ...[
                          IconButton(
                            icon: Icon(
                              Icons.replay_10_rounded,
                              color: c.textPrimary,
                              size: 26,
                            ),
                            onPressed: _playbackService.skipBackward,
                            visualDensity: VisualDensity.compact,
                          ),
                          const SizedBox(width: SacredSpacing.xxl),
                        ],
                        Obx(() => _buildPlayPauseButton(c)),
                        if (!widget.isLive) ...[
                          const SizedBox(width: SacredSpacing.xxl),
                          IconButton(
                            icon: Icon(
                              Icons.forward_10_rounded,
                              color: c.textPrimary,
                              size: 26,
                            ),
                            onPressed: _playbackService.skipForward,
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ],
                    ),
                    Positioned(
                      left: 0,
                      child: _buildLockButton(c),
                    ),
                    if (!widget.isLive)
                      Positioned(
                        right: 0,
                        child: Obx(() => _buildSpeedButton(c)),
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

  Widget _buildLiveStatusRow(SacredColors c) {
    return Obx(() {
      final pos = _playbackService.currentPosition.value;
      final buffering = _playbackService.isBuffering.value;
      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: SacredSpacing.xs,
          vertical: SacredSpacing.xs,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: c.primaryAccent,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  buffering ? 'Connecting to stream...' : 'Live Audio Broadcast',
                  style: SacredTypography.labelSm.copyWith(
                    color: c.primaryAccent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            Text(
              _formatDuration(pos),
              style: SacredTypography.labelSm.copyWith(color: c.textSecondary),
            ),
          ],
        ),
      );
    });
  }

  Widget _buildSeekSlider(SacredColors c) {
    return Obx(() {
      final totalMs = _playbackService.totalDuration.value.inMilliseconds;
      final posMs = _playbackService.currentPosition.value.inMilliseconds
          .clamp(0, totalMs > 0 ? totalMs : 0);
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Slider(
            min: 0,
            max: totalMs > 0 ? totalMs.toDouble() : 0.0,
            value: posMs.toDouble(),
            onChanged: totalMs > 0
                ? (value) => _playbackService.seekToWithDebounce(
                      Duration(milliseconds: value.toInt()),
                    )
                : null,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: SacredSpacing.xs),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _formatDuration(_playbackService.currentPosition.value),
                  style: SacredTypography.labelSm.copyWith(color: c.textSecondary),
                ),
                Text(
                  _formatDuration(_playbackService.totalDuration.value),
                  style: SacredTypography.labelSm.copyWith(color: c.textSecondary),
                ),
              ],
            ),
          ),
        ],
      );
    });
  }

  Widget _buildPlayPauseButton(SacredColors c) {
    final buffering = _playbackService.isBuffering.value;
    final playing = _playbackService.isPlaying.value;
    return GestureDetector(
      onTap: () {
        if (!_playbackService.isLoadedFor(_resolvedKey)) {
          _loadStreamIfNeeded(forceReload: true);
        } else {
          _playbackService.togglePlayback();
        }
      },
      child: Container(
        width: 60,
        height: 60,
        decoration: BoxDecoration(
          color: c.primaryAccent,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: c.primaryAccent.withValues(alpha: 0.22),
              blurRadius: 16,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: buffering
            ? Padding(
                padding: const EdgeInsets.all(17),
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: c.onPrimary,
                ),
              )
            : Icon(
                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                color: c.onPrimary,
                size: 34,
              ),
      ),
    );
  }

  Widget _buildLockButton(SacredColors c) {
    if (!Get.isRegistered<MiniPlayerController>()) return const SizedBox.shrink();
    final miniCtrl = Get.find<MiniPlayerController>();
    return Obx(() {
      final allowed = miniCtrl.allowBackgroundPlay.value;
      return IconButton(
        icon: Icon(
          allowed ? Icons.lock_open_rounded : Icons.lock_rounded,
          size: 20,
          color: allowed ? c.primaryAccent : c.textSecondary.withValues(alpha: 0.5),
        ),
        tooltip: allowed ? 'Plays when locked' : 'Pauses when locked',
        onPressed: miniCtrl.toggleBackgroundPlay,
        visualDensity: VisualDensity.compact,
      );
    });
  }

  Widget _buildSpeedButton(SacredColors c) {
    return PopupMenuButton<double>(
      padding: EdgeInsets.zero,
      color: c.surfaceContainer,
      onSelected: _playbackService.changePlaybackSpeed,
      itemBuilder: (context) => [
        PopupMenuItem(value: 0.75, child: Text('0.75x', style: TextStyle(color: c.textPrimary))),
        PopupMenuItem(value: 1.0, child: Text('1x', style: TextStyle(color: c.textPrimary))),
        PopupMenuItem(value: 1.25, child: Text('1.25x', style: TextStyle(color: c.textPrimary))),
        PopupMenuItem(value: 1.5, child: Text('1.5x', style: TextStyle(color: c.textPrimary))),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: SacredSpacing.sm,
          vertical: SacredSpacing.xs,
        ),
        decoration: BoxDecoration(
          border: Border.all(
            color: c.primaryAccent.withValues(alpha: 0.25),
            width: 0.5,
          ),
          borderRadius: BorderRadius.circular(SacredRadius.full),
        ),
        child: Text(
          '${_playbackService.playbackSpeed.value}x',
          style: SacredTypography.meta.copyWith(
            color: c.primaryAccent,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
