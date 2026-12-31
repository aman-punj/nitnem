import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../services/localization_service.dart';
import '../theme/sacred_art.dart';

/// Builds a cusped arch opening closed at [base].
Path buildCuspedArchPath({
  required double cx,
  required double base,
  required double width,
  required double height,
  int cusps = 7,
  double pointiness = 1.15,
}) {
  final r = width / 2;
  final ys = base - height + r * pointiness;
  final points = <Offset>[
    for (var i = 0; i <= cusps; i++)
      Offset(
        cx + r * math.cos(math.pi * (1 - i / cusps)),
        ys - r * pointiness * math.sin(math.pi * (1 - i / cusps)),
      ),
  ];

  final path = Path()
    ..moveTo(cx - r, base)
    ..lineTo(points.first.dx, points.first.dy);
  for (var i = 0; i < points.length - 1; i++) {
    final p = points[i];
    final q = points[i + 1];
    final chord = (q - p).distance * 0.56;
    path.arcToPoint(
      q,
      radius: Radius.circular(chord),
      clockwise: true,
    );
  }
  return path
    ..lineTo(cx + r, base)
    ..close();
}

/// Creates a shader transformed to match an SVG `objectBoundingBox` ellipse.
Shader _ellipticalRadialShader({
  required Rect bounds,
  required double cxFrac,
  required double cyFrac,
  required double rFrac,
  required List<Color> colors,
  required List<double> stops,
}) {
  final w = math.max(bounds.width, 1.0);
  final h = math.max(bounds.height, 1.0);
  final cx = bounds.left + w * cxFrac;
  final cy = bounds.top + h * cyFrac;
  final rx = w * rFrac;
  final ry = h * rFrac;
  final unitRadius = math.max(rx, ry);
  final scaleY = ry / unitRadius;
  final scaleX = rx / unitRadius;

  return RadialGradient(
    center: Alignment.center,
    radius: 0.5,
    colors: colors,
    stops: stops,
    transform: _EllipseTransform(
      center: Offset(cx, cy),
      scaleX: scaleX,
      scaleY: scaleY,
    ),
  ).createShader(
    Rect.fromCenter(
      center: Offset.zero,
      width: unitRadius * 2,
      height: unitRadius * 2,
    ),
  );
}

class _EllipseTransform extends GradientTransform {
  const _EllipseTransform({
    required this.center,
    required this.scaleX,
    required this.scaleY,
  });

  final Offset center;
  final double scaleX;
  final double scaleY;

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) {
    return Matrix4.identity()
      ..translateByDouble(center.dx, center.dy, 0, 1)
      ..scaleByDouble(scaleX, scaleY, 1, 1);
  }
}

void _drawFlame(Canvas canvas, double x, double y, double s, SacredArt art) {
  canvas.drawOval(
    Rect.fromCenter(
      center: Offset(x, y + 1),
      width: 18 * s,
      height: 6 * s,
    ),
    Paint()..color = art.bowl,
  );
  final flame = Path()
    ..moveTo(x, y - 15 * s)
    ..cubicTo(x + 6 * s, y - 7 * s, x + 5 * s, y, x, y)
    ..cubicTo(x - 5 * s, y, x - 6 * s, y - 7 * s, x, y - 15 * s)
    ..close();
  canvas.drawPath(flame, Paint()..color = art.flame);
}

void _drawHalo(
  Canvas canvas, {
  required Offset center,
  required double rx,
  required double ry,
  required Color color,
}) {
  final rect = Rect.fromCenter(
    center: center,
    width: rx * 2,
    height: ry * 2,
  );
  final shader = _ellipticalRadialShader(
    bounds: rect,
    cxFrac: 0.5,
    cyFrac: 0.5,
    rFrac: 0.5,
    colors: [color.withValues(alpha: 0.5), color.withValues(alpha: 0.0)],
    stops: const [0.0, 1.0],
  );
  canvas.drawOval(rect, Paint()..shader = shader);
}

void _drawDashedPath(
  Canvas canvas,
  Path path,
  Paint paint, {
  required double dash,
  required double gap,
}) {
  for (final metric in path.computeMetrics()) {
    var distance = 0.0;
    while (distance < metric.length) {
      final end = math.min(distance + dash, metric.length);
      canvas.drawPath(metric.extractPath(distance, end), paint);
      distance += dash + gap;
    }
  }
}

void _drawLitArch(Canvas canvas, Path path, Rect bounds, SacredArt art) {
  final shader = _ellipticalRadialShader(
    bounds: bounds,
    cxFrac: 0.5,
    cyFrac: 0.85,
    rFrac: 0.95,
    colors: [art.litInner, art.litMid, art.litOuter],
    stops: const [0.0, 0.4, 1.0],
  );
  canvas.drawPath(path, Paint()..shader = shader);
}

void _drawDuskArch(Canvas canvas, Path path, Rect bounds, SacredArt art) {
  final shader = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [art.duskTop, art.duskBottom],
  ).createShader(bounds);
  canvas.drawPath(path, Paint()..shader = shader);
}

/// Marble arcade over water with glowing lit arches, a dotted next arch, and
/// water reflection. Scales proportionally when [total] exceeds 9.
class ArcadeScene extends StatelessWidget {
  const ArcadeScene({
    super.key,
    required this.total,
    required this.lit,
    this.height = 176,
  });

  final int total;
  final int lit;
  final double height;

  static const double _trimWidth = 2.5;

  static double _wallTop(double height) => height * 0.17;

  static double _crenelHeight(double height) =>
      math.min(12.0, _wallTop(height) * 0.45);

  /// Distance from the top of a scene of [height] to the crenel tips.
  static double crenelTop(double height) =>
      _wallTop(height) - _crenelHeight(height);

  /// Distance from the top of a scene of [height] to the gold trim's lower edge.
  static double trimBottom(double height) => _wallTop(height) + _trimWidth;

  @override
  Widget build(BuildContext context) {
    final art = SacredArt.maybeOf(context);
    if (art == null) return const SizedBox.shrink();

    final rawTotal = math.max(1, total);
    final rawLit = lit.clamp(0, rawTotal);
    final count = rawTotal.clamp(1, 9);
    final scaledLit = rawTotal > 9
        ? (rawLit >= rawTotal
            ? 9
            : rawLit <= 0
                ? 0
                : ((rawLit * 9) / rawTotal).round().clamp(1, 8))
        : rawLit;
    // Arches fill from the left, so the next one is the first unlit.
    final scaledNext = scaledLit < count ? scaledLit : null;

    return Semantics(
      image: true,
      label: tr('home.arcade_semantics', {'done': rawLit, 'total': rawTotal}),
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: SizedBox(
            width: double.infinity,
            height: height,
            child: CustomPaint(
              painter: _ArcadeScenePainter(
                art: art,
                count: count,
                lit: scaledLit,
                next: scaledNext,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ArcadeScenePainter extends CustomPainter {
  const _ArcadeScenePainter({
    required this.art,
    required this.count,
    required this.lit,
    required this.next,
  });

  final SacredArt art;
  final int count;
  final int lit;
  final int? next;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    // Keep reference proportions: sky halo room, wall, and water reflection.
    final top = ArcadeScene._wallTop(size.height);
    final base = size.height * 0.60;
    final wallH = base - top;
    final waterH = size.height - base;

    final slotW = size.width / count;
    final archH = math.max(12.0, wallH - 12.0);
    final archW = math.min(slotW * (64 / 78), archH * 0.86);
    final scale = (archW / 64.0).clamp(0.5, 1.15);

    // Warm halos behind lit arches.
    for (var i = 0; i < lit; i++) {
      final cx = slotW * (i + 0.5);
      _drawHalo(
        canvas,
        center: Offset(cx, top + wallH * 0.52),
        rx: math.min(slotW, wallH * 0.9),
        ry: wallH * 0.85,
        color: art.halo,
      );
    }

    void drawArcade() {
      final wallRect = Rect.fromLTWH(-2, top, size.width + 4, wallH);
      canvas.drawRect(
        wallRect,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [art.wallTop, art.wallBottom],
          ).createShader(wallRect),
      );

      // Crenels along the parapet.
      final crenelPaint = Paint()..color = art.crenel;
      final crenelW = 13.2;
      final crenelH = ArcadeScene._crenelHeight(size.height);
      final crenelCount = (size.width / crenelW).ceil() + 2;
      for (var i = 0; i < crenelCount; i++) {
        final x = -3.0 + i * crenelW;
        final merlon = Path()
          ..moveTo(x, top)
          ..cubicTo(
            x,
            top - crenelH * 0.5,
            x + 3.0,
            top - crenelH * 0.64,
            x + 6.6,
            top - crenelH,
          )
          ..cubicTo(
            x + 10.2,
            top - crenelH * 0.64,
            x + 13.2,
            top - crenelH * 0.5,
            x + 13.2,
            top,
          )
          ..close();
        canvas.drawPath(merlon, crenelPaint);
      }

      // Top trim and thin marble rule.
      canvas.drawRect(
        Rect.fromLTWH(-2, top, size.width + 4, ArcadeScene._trimWidth),
        Paint()..color = art.trim,
      );
      canvas.drawRect(
        Rect.fromLTWH(-2, top + 8, size.width + 4, 1.1),
        Paint()..color = art.innerRule,
      );

      final trimStroke = Paint()
        ..color = art.trim
        ..style = PaintingStyle.stroke
        ..strokeWidth = (5.0 * scale).clamp(2.2, 5.0);

      for (var i = 0; i < count; i++) {
        final cx = slotW * (i + 0.5);
        final outer = buildCuspedArchPath(
          cx: cx,
          base: base,
          width: archW,
          height: archH,
        );
        canvas.drawPath(outer, trimStroke);

        final innerW = math.max(8.0, archW - 2.0 * scale);
        final innerH = math.max(10.0, archH - 1.0 * scale);
        final inner = buildCuspedArchPath(
          cx: cx,
          base: base,
          width: innerW,
          height: innerH,
        );
        final innerBounds = inner.getBounds();

        if (i < lit) {
          _drawLitArch(canvas, inner, innerBounds, art);
          _drawFlame(canvas, cx, base - 6.5 * scale, 1.0 * scale, art);
        } else {
          _drawDuskArch(canvas, inner, innerBounds, art);
          if (i == next) {
            final dashed = buildCuspedArchPath(
              cx: cx,
              base: base,
              width: math.max(6.0, archW - 14.0 * scale),
              height: math.max(8.0, archH - 13.0 * scale),
            );
            _drawDashedPath(
              canvas,
              dashed,
              Paint()
                ..color = art.dashedLine
                ..style = PaintingStyle.stroke
                ..strokeWidth = (1.5 * scale).clamp(1.1, 1.6)
                ..strokeCap = StrokeCap.round,
              dash: math.max(0.9, 1.0 * scale),
              gap: math.max(3.0, 4.0 * scale),
            );
          }
        }
      }
    }

    drawArcade();

    // Water reflection clipped below the baseline.
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, base, size.width, waterH));
    canvas.translate(0, 2 * base);
    canvas.scale(1, -1);
    drawArcade();
    canvas.restore();

    // Deep water tint.
    final deepRect = Rect.fromLTWH(0, base, size.width, waterH);
    canvas.drawRect(
      deepRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [art.deepTop, art.deepBottom],
        ).createShader(deepRect),
    );

    // Subtle horizontal water ripples.
    final rippleCount = math.max(6, (waterH / 7.5).floor());
    final waterLinePaint = Paint()
      ..color = art.waterLine.withValues(alpha: 0.55);
    for (var j = 0; j < rippleCount; j++) {
      final y = base + 3 + j * (waterH / rippleCount);
      final h = 1.0 + j * 0.16;
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, h), waterLinePaint);
    }

    // Golden/peach reflection strokes under lit arches.
    final strokeCount = math.max(5, (waterH / 8.5).floor());
    for (var i = 0; i < lit; i++) {
      final cx = slotW * (i + 0.5);
      for (var j = 0; j < strokeCount; j++) {
        final rawW = (50 - j * 3.6) * (j.isOdd ? 1.0 : 0.72);
        final w = math.max(6.0, rawW * scale);
        final xShift = (j % 3 != 0 ? 3.0 : -4.0) * scale;
        final y = base + 5 + j * (waterH / strokeCount);
        final h = math.max(1.2, 2.6 - j * 0.15);
        final alpha = (0.85 - j * 0.075).clamp(0.12, 0.85);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(cx - w / 2 + xShift, y, w, h),
            const Radius.circular(1.5),
          ),
          Paint()..color = art.reflection.withValues(alpha: alpha),
        );
      }
    }

    // Marble waterline highlight.
    canvas.drawRect(
      Rect.fromLTWH(0, base - 1, size.width, 3),
      Paint()..color = art.waterEdge,
    );
  }

  @override
  bool shouldRepaint(covariant _ArcadeScenePainter old) =>
      old.art != art || old.count != count || old.lit != lit || old.next != next;
}

/// Large framed cusped arch placed behind the scrolling lines on [PrayerPage].
class PrayerArch extends StatelessWidget {
  const PrayerArch({super.key});

  /// Height of the crown relative to half the arch width.
  static const double _crownRise = 0.62;

  /// Horizontal padding that keeps scrolling prayer lines clear of the pillars
  /// at 320 px, phones, and tablets.
  static double horizontalContentPadding(double width) {
    final archWidth = _innerWidth(width);
    final sideOffset = (width - archWidth) / 2;
    final innerMargin = width < 350 ? 22.0 : 28.0;
    return math.max(28.0, sideOffset + innerMargin);
  }

  static double _innerWidth(double width) =>
      math.min(width * (352 / 390), width - 28).clamp(240.0, 620.0);

  static double _crownTop(double height) => math.max(18.0, height * 0.04);

  /// Fades prayer lines out below the scalloped crown, where the arch is too
  /// narrow for them, and at the bottom edge when [fadeBottom] is set.
  static LinearGradient textFade(Size size, {required bool fadeBottom}) {
    final h = math.max(size.height, 1.0);
    final crown = _innerWidth(size.width) / 2 * _crownRise;
    final top = _crownTop(h);
    final clear = ((top + crown * 0.85) / h).clamp(0.0, 0.3);
    final solid = ((top + crown * 1.2) / h).clamp(clear, 0.36);
    final bottom = fadeBottom ? 1.0 - math.min(36 / h, 0.1) : 1.0;
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      stops: [0, clear, solid, bottom, 1],
      colors: [
        Colors.transparent,
        Colors.transparent,
        Colors.white,
        Colors.white,
        fadeBottom ? Colors.transparent : Colors.white,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final art = SacredArt.maybeOf(context);
    if (art == null) return const SizedBox.shrink();

    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _PrayerArchPainter(art: art),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _PrayerArchPainter extends CustomPainter {
  const _PrayerArchPainter({required this.art});

  final SacredArt art;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final cx = size.width / 2;
    final innerW = PrayerArch._innerWidth(size.width);
    final topY = PrayerArch._crownTop(size.height);
    final base = size.height + 24;
    final innerH = math.max(120.0, base - topY);

    final innerPath = buildCuspedArchPath(
      cx: cx,
      base: base,
      width: innerW,
      height: innerH,
      cusps: 9,
      pointiness: PrayerArch._crownRise,
    );
    final innerBounds = innerPath.getBounds();

    canvas.drawPath(
      innerPath,
      Paint()
        ..shader = _ellipticalRadialShader(
          bounds: innerBounds,
          cxFrac: 0.5,
          cyFrac: 0.42,
          rFrac: 0.62,
          colors: [art.roomInner, art.roomMid, art.roomOuter],
          stops: const [0.0, 0.55, 1.0],
        ),
    );

    final outerBase = base + 20;
    final outerPath = buildCuspedArchPath(
      cx: cx,
      base: outerBase,
      width: innerW + 12,
      height: innerH + 27,
      cusps: 9,
      pointiness: PrayerArch._crownRise,
    );
    final outerBounds = outerPath.getBounds();

    canvas.drawPath(
      outerPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [art.stoneTop, art.stoneBottom],
        ).createShader(outerBounds),
    );

    canvas.drawPath(
      innerPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = art.archOutline,
    );
  }

  @override
  bool shouldRepaint(covariant _PrayerArchPainter old) => old.art != art;
}

/// Thin marble frieze of small glowing cusped arches used on Hukamnama.
class ArchFrieze extends StatelessWidget {
  const ArchFrieze({super.key, this.height = 35});

  final double height;

  @override
  Widget build(BuildContext context) {
    final art = SacredArt.maybeOf(context);
    if (art == null) return const SizedBox.shrink();

    return ExcludeSemantics(
      child: RepaintBoundary(
        child: SizedBox(
          width: double.infinity,
          height: height,
          child: CustomPaint(
            painter: _ArchFriezePainter(art: art),
          ),
        ),
      ),
    );
  }
}

class _ArchFriezePainter extends CustomPainter {
  const _ArchFriezePainter({required this.art});

  final SacredArt art;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final wallRect = Offset.zero & size;
    canvas.drawRect(
      wallRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [art.wallTop, art.wallBottom],
        ).createShader(wallRect),
    );
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, 2.5),
      Paint()..color = art.trim,
    );

    final count = math.max(1, (size.width / 39.0).ceil());
    final unitW = size.width / count;
    final archW = unitW * (31 / 39);
    final archH = math.max(12.0, size.height - 10.0);

    for (var i = 0; i < count; i++) {
      final cx = unitW * (i + 0.5);
      final arch = buildCuspedArchPath(
        cx: cx,
        base: size.height,
        width: archW,
        height: archH,
        cusps: 5,
        pointiness: 1.0,
      );
      _drawLitArch(canvas, arch, arch.getBounds(), art);
    }
  }

  @override
  bool shouldRepaint(covariant _ArchFriezePainter old) => old.art != art;
}

/// Journey hero silhouette with a glowing centre arch and two dusk side arches.
/// Centers proportions on wide screens while extending the side walls edge to edge.
class StreakArches extends StatelessWidget {
  const StreakArches({
    super.key,
    required this.child,
    this.height = 220,
  });

  /// Content displayed inside the glowing centre arch.
  final Widget child;
  final double height;

  @override
  Widget build(BuildContext context) {
    final art = SacredArt.maybeOf(context);
    if (art == null) return child;

    return SizedBox(
      width: double.infinity,
      height: height,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final refScale = math.min(width / 390.0, height / 212.0);
          final leftOffset = (width - 390.0 * refScale) / 2;
          final base = height - 10.0 * refScale;
          final centerArchW = 150.0 * refScale;
          final centerArchH = 176.0 * refScale;

          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned.fill(
                child: ExcludeSemantics(
                  child: RepaintBoundary(
                    child: CustomPaint(
                      painter: _StreakArchesPainter(art: art),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: leftOffset + 120.0 * refScale + 12.0 * refScale,
                width: math.max(40.0, centerArchW - 24.0 * refScale),
                top: base - centerArchH * 0.72,
                height: centerArchH * 0.64,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: child,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _StreakArchesPainter extends CustomPainter {
  const _StreakArchesPainter({required this.art});

  final SacredArt art;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    // Reference group spans 390x212 (tower top at 12, side wall at 62, base at 202).
    final scale = math.min(size.width / 390.0, size.height / 212.0);
    final ox = (size.width - 390.0 * scale) / 2;
    final base = size.height - 10.0 * scale;
    final towerTop = base - 190.0 * scale;
    final sideTop = base - 140.0 * scale;
    final towerLeft = ox + 100.0 * scale;
    final towerRight = ox + 290.0 * scale;

    _drawHalo(
      canvas,
      center: Offset(size.width / 2, base - 96.0 * scale),
      rx: 190.0 * scale,
      // Fades out before the top edge, where the app bar would cut it off.
      ry: math.min(130.0 * scale, base - 96.0 * scale),
      color: art.halo,
    );

    final wall = Path()
      ..moveTo(0, base)
      ..lineTo(0, sideTop)
      ..lineTo(towerLeft, sideTop)
      ..lineTo(towerLeft, towerTop)
      ..lineTo(towerRight, towerTop)
      ..lineTo(towerRight, sideTop)
      ..lineTo(size.width, sideTop)
      ..lineTo(size.width, base)
      ..close();

    canvas.drawPath(
      wall,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [art.wallTop, art.wallBottom],
        ).createShader(Rect.fromLTWH(0, towerTop, size.width, base - towerTop)),
    );

    final topOutline = Path()
      ..moveTo(0, sideTop)
      ..lineTo(towerLeft, sideTop)
      ..lineTo(towerLeft, towerTop)
      ..lineTo(towerRight, towerTop)
      ..lineTo(towerRight, sideTop)
      ..lineTo(size.width, sideTop);
    canvas.drawPath(
      topOutline,
      Paint()
        ..color = art.trim
        ..style = PaintingStyle.stroke
        ..strokeWidth = (3.0 * scale).clamp(2.0, 3.5),
    );

    final archSpecs = [
      (cx: 195.0, w: 150.0, h: 176.0, lit: true),
      (cx: 66.0, w: 84.0, h: 122.0, lit: false),
      (cx: 324.0, w: 84.0, h: 122.0, lit: false),
    ];

    final trimPaint = Paint()
      ..color = art.trim
      ..style = PaintingStyle.stroke
      ..strokeWidth = (5.0 * scale).clamp(2.5, 5.5);

    for (final spec in archSpecs) {
      final cx = ox + spec.cx * scale;
      final outer = buildCuspedArchPath(
        cx: cx,
        base: base,
        width: (spec.w + 5.0) * scale,
        height: (spec.h + 3.0) * scale,
      );
      canvas.drawPath(outer, trimPaint);

      final inner = buildCuspedArchPath(
        cx: cx,
        base: base,
        width: spec.w * scale,
        height: spec.h * scale,
      );
      if (spec.lit) {
        _drawLitArch(canvas, inner, inner.getBounds(), art);
      } else {
        _drawDuskArch(canvas, inner, inner.getBounds(), art);
      }
    }

    canvas.drawRect(
      Rect.fromLTWH(0, base - 1, size.width, 3),
      Paint()..color = art.waterEdge,
    );
  }

  @override
  bool shouldRepaint(covariant _StreakArchesPainter old) => old.art != art;
}
