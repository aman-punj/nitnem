import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart'
    show OverScrollHeaderStretchConfiguration;

import '../../../models/content_item.dart';
import '../../../services/localization_service.dart';
import '../theme/sacred_art.dart';
import '../tokens/typography.dart';
import 'sacred_arches.dart';

/// Maps a local wall-clock [DateTime] to its time-of-day band.
DayBand dayBandForTime(DateTime now) {
  final hour = now.hour;
  if (hour >= 3 && hour < 7) return DayBand.dawn;
  if (hour >= 7 && hour < 12) return DayBand.morning;
  if (hour >= 12 && hour < 16) return DayBand.afternoon;
  if (hour >= 16 && hour < 20) return DayBand.evening;
  return DayBand.night;
}

/// Returns how long until the next [DayBand] transition boundary.
Duration durationUntilNextBand(DateTime now) {
  const boundaries = [3, 7, 12, 16, 20];
  DateTime? next;
  for (final hour in boundaries) {
    final candidate = DateTime(now.year, now.month, now.day, hour);
    if (candidate.isAfter(now)) {
      next = candidate;
      break;
    }
  }
  next ??= DateTime(now.year, now.month, now.day + 1, boundaries.first);
  // Add 1s buffer so the fired timer lands cleanly inside the new band.
  return next.difference(now) + const Duration(seconds: 1);
}

/// Snaps a logical pixel measurement to the nearest whole device pixel so
/// adjacent surfaces meet cleanly without fractional-pixel seams.
double snapToDevicePixel(double logical, double devicePixelRatio) {
  if (devicePixelRatio <= 0 || !devicePixelRatio.isFinite) {
    return logical.roundToDouble();
  }
  return (logical * devicePixelRatio).round() / devicePixelRatio;
}

bool _matchesKeyword(ContentItem item, String keyword) {
  return item.id.toLowerCase().contains(keyword) ||
      item.titles.en.toLowerCase().contains(keyword);
}

/// Picks the prayer to highlight in the Home hero for [now].
///
/// Evening (16:00–19:59) prefers an undone prayer matching "rehras";
/// night (20:00–02:59) prefers "sohila". Both are looked up in [allPrayers],
/// as they may sit in their own category. Otherwise returns the first undone
/// one of [nitnem] that is neither of those two, then any undone one of
/// [nitnem], or `null` when the nitnem is complete.
ContentItem? selectHeroPrayer({
  required DateTime now,
  required List<ContentItem> nitnem,
  required List<ContentItem> allPrayers,
  required Set<String> completedIds,
}) {
  bool isUndone(ContentItem p) => !completedIds.contains(p.id);

  final band = dayBandForTime(now);
  final keyword = switch (band) {
    DayBand.evening => 'rehras',
    DayBand.night => 'sohila',
    _ => null,
  };
  if (keyword != null) {
    for (final item in allPrayers.where(isUndone)) {
      if (_matchesKeyword(item, keyword)) return item;
    }
  }

  final undone = nitnem.where(isUndone).toList(growable: false);

  for (final item in undone) {
    if (!_matchesKeyword(item, 'rehras') && !_matchesKeyword(item, 'sohila')) {
      return item;
    }
  }

  return undone.isEmpty ? null : undone.first;
}

/// Pinned collapsing header delegate for the sacred Home screen.
///
/// Keeps [ArcadeScene] at a fixed height inside its [RepaintBoundary] while
/// translating/clipping it as the list sheet rises over the water and arches,
/// leaving only the marble crenels and gold trim under the title row.
class SacredHomeHeaderDelegate extends SliverPersistentHeaderDelegate {
  SacredHomeHeaderDelegate._({
    required this.art,
    required this.dayBand,
    required this.screenHeight,
    required this.topInset,
    required this.width,
    required this.devicePixelRatio,
    required this.textScaler,
    required this.textDirection,
    required this.totalPrayers,
    required this.litCount,
    required this.nextPrayer,
    required this.baniName,
    required this.currentLang,
    required this.onPlay,
    required this.onSurface,
    required this.surface,
    required this.timeForLabel,
    required this.allDoneLabel,
    required this.startTooltip,
    required this.labelStyle,
    required this.expandedNameStyle,
    required this.collapsedNameStyle,
    required this.expHeaderBottom,
    required this.colRowBottom,
    required this.expWraps,
    required double minExtent,
    required double maxExtent,
  })  : _minExtent = minExtent,
        _maxExtent = maxExtent;

  static const double arcadeHeight = 214.0;
  static const double expandedCapHeight = 20.0;
  static const double expandedCapRadius = 28.0;
  static const double capBorderWidth = 1.5;
  static const double _horizontalPad = 20.0;
  static const double _playGap = 12.0;
  static const double _expandedPlaySize = 60.0;
  static const double _collapsedPlaySize = 44.0;
  static const double _expandedTopPad = 10.0;
  static const double _expandedBottomGap = 8.0;
  static const double _collapsedTopPad = 2.0;
  // Closed, the header ends on the arcade's gold trim: only the crenels and
  // that line stay visible, 2 px below the title row.
  static const double _collapsedCrenelGap = 2.0;
  static final double _arcadeCrenelTop = ArcadeScene.crenelTop(arcadeHeight);
  static final double _arcadeTrimBottom = ArcadeScene.trimBottom(arcadeHeight);

  final SacredArt art;
  final DayBand dayBand;
  final double screenHeight;
  final double topInset;
  final double width;
  final double devicePixelRatio;
  final TextScaler textScaler;
  final TextDirection textDirection;
  final int totalPrayers;
  final int litCount;
  final ContentItem? nextPrayer;
  final String baniName;
  final String currentLang;
  final ValueChanged<ContentItem> onPlay;
  final Color onSurface;
  final Color surface;
  final String timeForLabel;
  final String allDoneLabel;
  final String startTooltip;
  final TextStyle labelStyle;
  final TextStyle expandedNameStyle;
  final TextStyle collapsedNameStyle;
  final double expHeaderBottom;
  final double colRowBottom;
  final bool expWraps;
  final double _minExtent;
  final double _maxExtent;

  /// Measures text with [TextPainter] against the real [width] and [textScaler]
  /// and snaps both extents to whole device pixels.
  factory SacredHomeHeaderDelegate.measure({
    required SacredArt art,
    required DayBand dayBand,
    required double screenHeight,
    required double topInset,
    required double width,
    required double devicePixelRatio,
    required TextScaler textScaler,
    required TextDirection textDirection,
    required int totalPrayers,
    required int litCount,
    required ContentItem? nextPrayer,
    required String currentLang,
    required ValueChanged<ContentItem> onPlay,
    required Color onSurface,
    required Color surface,
  }) {
    final localized = nextPrayer?.titles.getForLanguage(currentLang) ?? '';
    final baniName =
        localized.isNotEmpty ? localized : (nextPrayer?.titles.en ?? '');
    final isAllDone = nextPrayer == null;
    final timeForLabel = tr('home.time_for');
    final allDoneLabel = tr('home.all_done');
    final startTooltip =
        isAllDone ? '' : tr('home.start_bani', {'name': baniName});
    final displayText = isAllDone ? allDoneLabel : baniName;

    final labelStyle = SacredTypography.bodySm.copyWith(
      color: art.heroLabel,
      height: 1.3,
    );
    final expandedNameStyle = TextStyle(
      fontFamily: kGurmukhiFontFamily,
      fontSize: isAllDone ? 24.0 : 30.0,
      fontWeight: FontWeight.w600,
      height: 1.25,
      color: onSurface,
    );
    final collapsedNameStyle = TextStyle(
      fontFamily: kGurmukhiFontFamily,
      fontSize: 20.0,
      fontWeight: FontWeight.w600,
      height: 1.25,
      color: onSurface,
    );

    final expTextW = math.max(
      48.0,
      width -
          _horizontalPad * 2 -
          (isAllDone ? 0.0 : _expandedPlaySize + _playGap),
    );
    final colTextW = math.max(
      48.0,
      width -
          _horizontalPad * 2 -
          (isAllDone ? 0.0 : _collapsedPlaySize + _playGap),
    );

    double measureHeight(
        String text, TextStyle style, double maxW, int maxLines) {
      final tp = TextPainter(
        text: TextSpan(text: text, style: style),
        maxLines: maxLines,
        ellipsis: '…',
        textDirection: textDirection,
        textScaler: textScaler,
      )..layout(maxWidth: maxW);
      return tp.height;
    }

    final labelH = isAllDone
        ? 0.0
        : measureHeight(timeForLabel, labelStyle, expTextW, 1) + 2.0;

    final expNamePainter = TextPainter(
      text: TextSpan(text: displayText, style: expandedNameStyle),
      maxLines: 2,
      ellipsis: '…',
      textDirection: textDirection,
      textScaler: textScaler,
    )..layout(maxWidth: expTextW);
    final expNameH = expNamePainter.height;
    final expWraps = expNamePainter.computeLineMetrics().length > 1;

    final colNameH =
        measureHeight(displayText, collapsedNameStyle, colTextW, 1);

    final expRowH = math.max(
      isAllDone ? 0.0 : _expandedPlaySize,
      labelH + expNameH,
    );
    final expHeaderBottom = _expandedTopPad + expRowH + _expandedBottomGap;

    final colRowH = math.max(_collapsedPlaySize, colNameH);
    final colRowBottom = _collapsedTopPad + colRowH;

    final maxExtent = snapToDevicePixel(
      expHeaderBottom + arcadeHeight,
      devicePixelRatio,
    );
    final minExtent = snapToDevicePixel(
      colRowBottom +
          _collapsedCrenelGap +
          (_arcadeTrimBottom - _arcadeCrenelTop),
      devicePixelRatio,
    );

    return SacredHomeHeaderDelegate._(
      art: art,
      dayBand: dayBand,
      screenHeight: screenHeight,
      topInset: topInset,
      width: width,
      devicePixelRatio: devicePixelRatio,
      textScaler: textScaler,
      textDirection: textDirection,
      totalPrayers: totalPrayers,
      litCount: litCount,
      nextPrayer: nextPrayer,
      baniName: baniName,
      currentLang: currentLang,
      onPlay: onPlay,
      onSurface: onSurface,
      surface: surface,
      timeForLabel: timeForLabel,
      allDoneLabel: allDoneLabel,
      startTooltip: startTooltip,
      labelStyle: labelStyle,
      expandedNameStyle: expandedNameStyle,
      collapsedNameStyle: collapsedNameStyle,
      expHeaderBottom: expHeaderBottom,
      colRowBottom: colRowBottom,
      expWraps: expWraps,
      minExtent: math.min(minExtent, maxExtent),
      maxExtent: maxExtent,
    );
  }

  @override
  double get minExtent => _minExtent;

  @override
  double get maxExtent => _maxExtent;

  @override
  OverScrollHeaderStretchConfiguration get stretchConfiguration =>
      OverScrollHeaderStretchConfiguration();

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final range = math.max(1.0, maxExtent - minExtent);
    final t = (shrinkOffset / range).clamp(0.0, 1.0);
    final isAllDone = nextPrayer == null;
    final displayText = isAllDone ? allDoneLabel : baniName;
    final labelOpacity = (1.0 - t * 2.0).clamp(0.0, 1.0);
    final rowTop = lerpDouble(_expandedTopPad, _collapsedTopPad, t)!;
    final rowBottom = lerpDouble(expHeaderBottom, colRowBottom, t)!;
    final capH = snapToDevicePixel(
      lerpDouble(expandedCapHeight, 0.0, t)!,
      devicePixelRatio,
    );
    final capR = lerpDouble(expandedCapRadius, 0.0, t)!;
    final playSize = lerpDouble(_expandedPlaySize, _collapsedPlaySize, t)!;
    final playIconSize = lerpDouble(32.0, 24.0, t)!;
    final gradient = art.pageGradientForBand(dayBand);
    final effectiveScreenH = math.max(screenHeight, topInset + maxExtent);

    return LayoutBuilder(
      builder: (context, constraints) {
        final currentH = constraints.maxHeight;
        final stretch = math.max(0.0, currentH - maxExtent);
        final stretchScale = 1.0 + (stretch / arcadeHeight).clamp(0.0, 0.25);
        final arcadeTop = stretch > 0
            ? currentH - arcadeHeight
            // The extra half pixel keeps the marble below the trim out of
            // the header's last row of pixels.
            : lerpDouble(
                expHeaderBottom,
                minExtent - _arcadeTrimBottom + 0.5,
                t,
              )!;

        return Stack(
          clipBehavior: Clip.none,
          children: [
            // Opaque page gradient aligned to the full screen so it stays
            // seamless with the transparent app bar and hides scrolled rows.
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _HeaderGradientPainter(
                    gradient: gradient,
                    topInset: topInset,
                    screenHeight: effectiveScreenH,
                  ),
                ),
              ),
            ),

            // Fixed-height arcade, only moved while scrolling. It is not cut
            // off under the title, so the lamp glow can fade out behind it.
            Positioned.fill(
              child: ClipRect(
                child: Stack(
                  children: [
                    Positioned(
                      left: 0,
                      right: 0,
                      top: arcadeTop,
                      height: arcadeHeight,
                      child: Transform.scale(
                        scale: stretchScale,
                        alignment: Alignment.bottomCenter,
                        child: ArcadeScene(
                          total: totalPrayers,
                          lit: litCount,
                          height: arcadeHeight,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Title row + fading label + single play button.
            Positioned(
              left: _horizontalPad,
              right: _horizontalPad,
              top: rowTop,
              height: math.max(0.0, rowBottom - rowTop),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: _buildTitle(
                      t: t,
                      isAllDone: isAllDone,
                      displayText: displayText,
                      labelOpacity: labelOpacity,
                    ),
                  ),
                  if (!isAllDone) ...[
                    const SizedBox(width: _playGap),
                    Tooltip(
                      message: startTooltip,
                      child: Semantics(
                        button: true,
                        label: startTooltip,
                        excludeSemantics: true,
                        child: Material(
                          color: Colors.transparent,
                          shape: const CircleBorder(),
                          clipBehavior: Clip.antiAlias,
                          child: Ink(
                            width: playSize,
                            height: playSize,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: art.accentGradient,
                            ),
                            child: InkWell(
                              onTap: () => onPlay(nextPrayer!),
                              customBorder: const CircleBorder(),
                              child: Icon(
                                Icons.play_arrow_rounded,
                                size: playIconSize,
                                color: art.onAccent,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // Sheet cap overlaps the list top by 1 px so fractional pixel
            // rounding can never expose a hairline seam of the page gradient.
            // It is gone when closed, where the gold trim is the edge.
            if (capH > 0)
              Positioned(
                left: 0,
                right: 0,
                bottom: -1,
                height: capH + 1,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: surface,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(capR),
                      ),
                      border: Border(
                        top: BorderSide(
                          color: art.panelBorder,
                          width: capBorderWidth,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildTitle({
    required double t,
    required bool isAllDone,
    required String displayText,
    required double labelOpacity,
  }) {
    final nameWidget = expWraps
        ? Stack(
            alignment: Alignment.centerLeft,
            children: [
              ExcludeSemantics(
                excluding: t >= 0.5,
                child: Opacity(
                  opacity: (1.0 - t * 1.9).clamp(0.0, 1.0),
                  child: Text(
                    displayText,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: expandedNameStyle,
                  ),
                ),
              ),
              ExcludeSemantics(
                excluding: t < 0.5,
                child: Opacity(
                  opacity: ((t - 0.3) / 0.7).clamp(0.0, 1.0),
                  child: Text(
                    displayText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: collapsedNameStyle,
                  ),
                ),
              ),
            ],
          )
        : Text(
            displayText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: expandedNameStyle.copyWith(
              fontSize: lerpDouble(expandedNameStyle.fontSize, 20.0, t),
            ),
          );

    if (isAllDone) {
      return Align(
        alignment: Alignment.centerLeft,
        child: nameWidget,
      );
    }

    return Stack(
      alignment: Alignment.centerLeft,
      children: [
        if (labelOpacity > 0.0)
          Align(
            alignment: Alignment.topLeft,
            child: Opacity(
              opacity: labelOpacity,
              child: Text(
                timeForLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: labelStyle,
              ),
            ),
          ),
        Align(
          alignment: Alignment.lerp(
            Alignment.bottomLeft,
            Alignment.centerLeft,
            t,
          )!,
          child: nameWidget,
        ),
      ],
    );
  }

  @override
  bool shouldRebuild(covariant SacredHomeHeaderDelegate old) =>
      old.art != art ||
      old.dayBand != dayBand ||
      old.screenHeight != screenHeight ||
      old.topInset != topInset ||
      old.width != width ||
      old.devicePixelRatio != devicePixelRatio ||
      old.textScaler != textScaler ||
      old.textDirection != textDirection ||
      old.totalPrayers != totalPrayers ||
      old.litCount != litCount ||
      old.nextPrayer?.id != nextPrayer?.id ||
      old.baniName != baniName ||
      old.currentLang != currentLang ||
      old.onSurface != onSurface ||
      old.surface != surface ||
      old.timeForLabel != timeForLabel ||
      old.allDoneLabel != allDoneLabel ||
      old.startTooltip != startTooltip ||
      old._minExtent != _minExtent ||
      old._maxExtent != _maxExtent;
}

class _HeaderGradientPainter extends CustomPainter {
  const _HeaderGradientPainter({
    required this.gradient,
    required this.topInset,
    required this.screenHeight,
  });

  final LinearGradient gradient;
  final double topInset;
  final double screenHeight;

  @override
  void paint(Canvas canvas, Size size) {
    final fullRect = Rect.fromLTWH(0, -topInset, size.width, screenHeight);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = gradient.createShader(fullRect),
    );
  }

  @override
  bool shouldRepaint(covariant _HeaderGradientPainter old) =>
      old.gradient != gradient ||
      old.topInset != topInset ||
      old.screenHeight != screenHeight;
}
