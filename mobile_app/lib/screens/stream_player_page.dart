import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:path_provider/path_provider.dart';

import '../bindings/di.dart';
import '../controllers/kirtan_queue_controller.dart';
import '../controllers/mini_player_controller.dart';
import '../core/design_system/tokens/colors.dart';
import '../core/design_system/tokens/radius.dart';
import '../core/design_system/tokens/spacing.dart';
import '../core/design_system/tokens/typography.dart';
import '../core/design_system/widgets/cached_svg_image.dart';
import '../core/design_system/widgets/sacred_app_bar.dart';
import '../models/content_item.dart';
import '../services/audio_playback_service.dart';
import '../services/localization_service.dart';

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
  String? _initializingKey;

  /// Counts loads, so an older one still waiting gives up.
  int _loadCount = 0;

  /// What was loaded when the slider was touched.
  String? _draggedKey;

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
    final key = _resolvedKey;
    if (_initializingKey == key) return;
    if (!forceReload && _playbackService.isHandling(key)) return;

    _initializingKey = key;
    final load = ++_loadCount;
    // This State outlives a track change, so after every await widget.* may
    // already describe another track.
    bool superseded() => !mounted || load != _loadCount || key != _resolvedKey;
    try {
      await DependencyInjection.audioBackgroundReady;
      if (superseded()) return;

      final artUri = await _resolveArtworkUri();
      if (superseded()) return;
      final artistLabel = (widget.artist != null && widget.artist!.trim().isNotEmpty)
          ? widget.artist!.trim()
          : (widget.sourceName ?? tr(widget.isLive
                  ? 'common.live_kirtan'
                  : 'stream.gurbani_shabad'));

      if (!widget.isLive && Get.isRegistered<KirtanQueueController>()) {
        final queueCtrl = Get.find<KirtanQueueController>();
        if (forceReload) {
          await queueCtrl.reloadCurrentTrack(
            fallbackItem: widget.contentItem,
            fallbackUrl: widget.audioUrl,
            fallbackTitle: widget.title,
            fallbackArtist: artistLabel,
            artUri: artUri,
            autoPlay: widget.autoPlay,
          );
        } else {
          await queueCtrl.loadCurrentQueue(
            fallbackItem: widget.contentItem,
            fallbackUrl: widget.audioUrl,
            fallbackTitle: widget.title,
            fallbackArtist: artistLabel,
            artUri: artUri,
            autoPlay: widget.autoPlay,
          );
        }
        return;
      }

      final loaded = await _playbackService.loadAudio(
        audioPath: widget.audioUrl,
        isLocalFile: false,
        title: widget.title,
        artworkUri: artUri,
        contentId: _resolvedKey,
        artist: artistLabel,
        isLive: widget.isLive,
      );

      if (loaded && !superseded() && widget.autoPlay) {
        await _playbackService.play();
      }
    } finally {
      if (load == _loadCount) _initializingKey = null;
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
            title: widget.isLive
                ? tr('common.live_kirtan')
                : tr('stream.shabad_audio'),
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
            actions: widget.isLive
                ? [
                    Padding(
                      padding: const EdgeInsets.only(right: SacredSpacing.base),
                      child: Center(child: _buildHeaderBadge(c)),
                    ),
                  ]
                : null,
          ),
        ),
      ),
      body: SafeArea(
        bottom: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            // Small screens and large text: drop the artwork, and let the
            // controls scroll instead of running off the screen.
            final compact = constraints.maxHeight < 560 ||
                MediaQuery.textScalerOf(context).scale(10) > 12;
            return Column(
              children: [
                Expanded(
                  child: GestureDetector(
                    onVerticalDragUpdate: widget.onDragUpdate,
                    onVerticalDragEnd: widget.onDragEnd,
                    onVerticalDragCancel: widget.onDragCancel,
                    behavior: HitTestBehavior.translucent,
                    child: Center(
                      // The error message scrolls with the title, so neither
                      // can cover the other or push Play off the screen.
                      child: Obx(() => _buildTrackInfo(c, compact: compact)),
                    ),
                  ),
                ),
                // Outside every scroll view, so Retry is never hidden.
                _buildRetry(c),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    // Leaves room for the title above.
                    maxHeight: max(0, constraints.maxHeight - 150),
                  ),
                  child: SingleChildScrollView(
                    child: _buildPlayerDeck(context, c, draggable: !compact),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildTrackInfo(SacredColors c, {required bool compact}) {
    final errorKey = _playbackService.errorTextKey.value;
    if (!compact && errorKey == null) return _buildArtworkAndTitle(c);
    return SingleChildScrollView(
      // A new track starts at the top of its title.
      key: ValueKey(_resolvedKey),
      padding: EdgeInsets.symmetric(
        horizontal: SacredSpacing.xl,
        vertical: errorKey != null ? SacredSpacing.sm : SacredSpacing.lg,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ..._buildTitleLines(c),
          if (errorKey != null) ...[
            const SizedBox(height: SacredSpacing.sm),
            _buildError(c, errorKey),
          ],
        ],
      ),
    );
  }

  /// The title and artist take the height they need; the artwork gets what is
  /// left, shrinking or going when there is too little.
  Widget _buildArtworkAndTitle(SacredColors c) {
    const gap = SacredSpacing.xl;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: SacredSpacing.xl,
        vertical: SacredSpacing.lg,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Flexible(
              child: LayoutBuilder(
                builder: (context, left) => left.maxHeight < 96 + gap
                    ? const SizedBox.shrink()
                    : SizedBox(
                        height: min(188 + gap, left.maxHeight),
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: gap),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: _buildArtwork(c),
                          ),
                        ),
                      ),
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: constraints.maxHeight),
              child: SingleChildScrollView(
                key: ValueKey(_resolvedKey),
                child: Column(children: _buildTitleLines(c)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildTitleLines(SacredColors c) {
    return [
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
      if (widget.artist != null && widget.artist!.trim().isNotEmpty) ...[
        const SizedBox(height: SacredSpacing.sm),
        Text(
          widget.artist!,
          textAlign: TextAlign.center,
          style: SacredTypography.bodyMd.copyWith(
            color: c.textSecondary,
          ),
        ),
      ],
    ];
  }

  Widget _buildError(SacredColors c, String errorKey) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(SacredSpacing.sm),
      decoration: BoxDecoration(
        color: c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(SacredRadius.md),
        border: Border.all(
          color: c.primaryAccent.withValues(alpha: 0.35),
        ),
      ),
      child: Text(
        tr(errorKey),
        textAlign: TextAlign.center,
        style: SacredTypography.bodySm.copyWith(
          color: c.textSecondary,
        ),
      ),
    );
  }

  Widget _buildRetry(SacredColors c) {
    return Obx(() {
      if (_playbackService.errorTextKey.value == null) {
        return const SizedBox.shrink();
      }
      return TextButton.icon(
        onPressed: () => _playbackService.isWaitingForNetwork
            ? _playbackService.play()
            : _loadStreamIfNeeded(forceReload: true),
        style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
        icon: Icon(
          Icons.refresh_rounded,
          color: c.primaryAccent,
          size: 18,
        ),
        label: Text(
          tr('stream.retry'),
          style: TextStyle(color: c.primaryAccent),
        ),
      );
    });
  }

  Widget _buildHeaderBadge(SacredColors c) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: SacredSpacing.sm,
        vertical: 4,
      ),
      decoration: BoxDecoration(
        color: c.primaryAccent.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(SacredRadius.full),
        border: Border.all(
          color: c.primaryAccent.withValues(alpha: 0.35),
          width: 0.5,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: c.primaryAccent,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            tr('stream.live_badge'),
            style: SacredTypography.labelSm.copyWith(
              color: c.primaryAccent,
              fontWeight: FontWeight.w700,
              letterSpacing: LocalizationService.languageCode == 'en' ? 0.4 : 0,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildArtwork(SacredColors c) {
    final thumb = widget.thumbnailUrl;
    return Container(
      key: ValueKey(thumb),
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

  Widget _buildPlayerDeck(
    BuildContext context,
    SacredColors c, {
    required bool draggable,
  }) {
    // A drag on a compact deck scrolls it rather than collapsing the player.
    return GestureDetector(
      onVerticalDragUpdate: draggable ? widget.onDragUpdate : null,
      onVerticalDragEnd: draggable ? widget.onDragEnd : null,
      onVerticalDragCancel: draggable ? widget.onDragCancel : null,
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
                if (widget.isLive)
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      // Full width, so the lock sits clear of Play/Pause.
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [Obx(() => _buildPlayPauseButton(c))],
                      ),
                      Positioned(
                        left: 0,
                        child: _buildLockButton(c),
                      ),
                    ],
                  )
                else ...[
                  _buildShabadTransportRow(c),
                  const SizedBox(height: SacredSpacing.sm),
                  _buildShabadUtilityRow(c),
                ],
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
            Flexible(
              child: Row(
                mainAxisSize: MainAxisSize.min,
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
                  Flexible(
                    child: Text(
                      buffering
                          ? tr('stream.connecting')
                          : tr('stream.live_broadcast'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SacredTypography.labelSm.copyWith(
                        color: c.primaryAccent,
                        fontWeight: FontWeight.w600,
                        letterSpacing:
                            LocalizationService.languageCode == 'en' ? null : 0,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: SacredSpacing.sm),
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
            onChangeStart: (_) =>
                _draggedKey = _playbackService.currentContentKey,
            onChanged: totalMs > 0
                ? (value) {
                    // A drag begun on the last track must not seek this one.
                    if (_draggedKey != _playbackService.currentContentKey) {
                      return;
                    }
                    _playbackService.seekToWithDebounce(
                      Duration(milliseconds: value.toInt()),
                    );
                  }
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

  Widget _buildShabadTransportRow(SacredColors c) {
    final queueCtrl = Get.isRegistered<KirtanQueueController>()
        ? Get.find<KirtanQueueController>()
        : null;
    const compactConstraints = BoxConstraints(minWidth: 40, minHeight: 40);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        Flexible(
          child: Semantics(
            button: true,
            label: tr('player.previous'),
            child: IconButton(
              icon: Icon(
                Icons.skip_previous_rounded,
                color: queueCtrl != null
                    ? c.textPrimary
                    : c.textSecondary.withValues(alpha: 0.35),
                size: 28,
              ),
              tooltip: tr('player.previous'),
              onPressed: queueCtrl == null
                  ? null
                  : () {
                      queueCtrl.previous();
                    },
              constraints: compactConstraints,
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
            ),
          ),
        ),
        Flexible(
          child: Semantics(
            button: true,
            label: tr('player.skip_back_10'),
            child: IconButton(
              icon: Icon(
                Icons.replay_10_rounded,
                color: c.textPrimary,
                size: 25,
              ),
              tooltip: tr('player.skip_back_10'),
              onPressed: _playbackService.skipBackward,
              constraints: compactConstraints,
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
            ),
          ),
        ),
        Obx(() => _buildPlayPauseButton(c)),
        Flexible(
          child: Semantics(
            button: true,
            label: tr('player.skip_forward_10'),
            child: IconButton(
              icon: Icon(
                Icons.forward_10_rounded,
                color: c.textPrimary,
                size: 25,
              ),
              tooltip: tr('player.skip_forward_10'),
              onPressed: _playbackService.skipForward,
              constraints: compactConstraints,
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
            ),
          ),
        ),
        Flexible(
          child: Obx(() {
            final enabled = queueCtrl?.hasNext.value ?? false;
            return Semantics(
              button: true,
              enabled: enabled,
              label: tr('player.next'),
              child: IconButton(
                icon: Icon(
                  Icons.skip_next_rounded,
                  color: enabled
                      ? c.textPrimary
                      : c.textSecondary.withValues(alpha: 0.35),
                  size: 28,
                ),
                tooltip: tr('player.next'),
                onPressed: enabled
                    ? () {
                        queueCtrl!.next();
                      }
                    : null,
                constraints: compactConstraints,
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
              ),
            );
          }),
        ),
      ],
    );
  }

  Widget _buildShabadUtilityRow(SacredColors c) {
    final queueCtrl = Get.isRegistered<KirtanQueueController>()
        ? Get.find<KirtanQueueController>()
        : null;

    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: SacredSpacing.base,
      runSpacing: SacredSpacing.xs,
      children: [
        _buildLockButton(c),
        if (queueCtrl != null) ...[
          Obx(() => _buildQueueToggleChip(
                c,
                icon: Icons.shuffle_rounded,
                label: tr('player.shuffle'),
                active: queueCtrl.shuffle.value,
                tooltip: queueCtrl.shuffle.value
                    ? tr('player.shuffle_on')
                    : tr('player.shuffle_off'),
                onTap: () {
                  queueCtrl.toggleShuffle();
                },
              )),
          Obx(() => _buildQueueToggleChip(
                c,
                icon: Icons.playlist_play_rounded,
                label: tr('player.autoplay'),
                active: queueCtrl.autoPlay.value,
                tooltip: queueCtrl.autoPlay.value
                    ? tr('player.autoplay_on')
                    : tr('player.autoplay_off'),
                onTap: () {
                  queueCtrl.toggleAutoPlay();
                },
              )),
        ],
        Obx(() => _buildSpeedButton(c)),
      ],
    );
  }

  Widget _buildQueueToggleChip(
    SacredColors c, {
    required IconData icon,
    required String label,
    required bool active,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    final fg = active
        ? c.primaryAccent
        : c.textSecondary.withValues(alpha: 0.72);
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: true,
        toggled: active,
        label: tooltip,
        child: Material(
          color: active
              ? c.primaryAccent.withValues(alpha: 0.14)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(SacredRadius.full),
          child: InkWell(
            borderRadius: BorderRadius.circular(SacredRadius.full),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: SacredSpacing.sm,
                vertical: SacredSpacing.xs + 2,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(SacredRadius.full),
                border: Border.all(
                  color: active
                      ? c.primaryAccent.withValues(alpha: 0.45)
                      : c.textSecondary.withValues(alpha: 0.25),
                  width: 0.5,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 16, color: fg),
                  const SizedBox(width: SacredSpacing.xs),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SacredTypography.labelSm.copyWith(
                        color: fg,
                        fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                        letterSpacing:
                            LocalizationService.languageCode == 'en' ? 0.3 : 0,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPlayPauseButton(SacredColors c) {
    final buffering = _playbackService.isBuffering.value;
    final playing = _playbackService.isPlaying.value ||
        _playbackService.isWaitingToResume.value;
    final actionLabel = playing ? tr('player.pause') : tr('player.play');
    return Semantics(
      button: true,
      label: actionLabel,
      child: Tooltip(
        message: actionLabel,
        child: GestureDetector(
          onTap: () {
            if (_playbackService.isWaitingForNetwork ||
                _playbackService.isResumePending) {
              _playbackService.togglePlayback();
            } else if (!_playbackService.isLoadedFor(_resolvedKey) &&
                // Stopped from the notification: play() continues from the
                // place shown.
                !(_playbackService.errorTextKey.value == null &&
                    _playbackService.isHandling(_resolvedKey))) {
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
        tooltip: allowed
            ? tr('player.plays_when_locked')
            : tr('player.pauses_when_locked'),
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
