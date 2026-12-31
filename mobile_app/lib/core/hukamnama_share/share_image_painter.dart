import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../design_system/widgets/sacred_arches.dart';
import 'share_image_layout.dart';
import 'share_image_palette.dart';

/// Matches CSS `filter: brightness(0.8) saturate(1.7)` in sRGB.
const List<double> _lightLogoColorMatrix = [
  1.24072, -0.40040, -0.04032, 0, 0,
  -0.11928, 0.95960, -0.04032, 0, 0,
  -0.11928, -0.40040, 1.31968, 0, 0,
  0, 0, 0, 1, 0,
];

/// Paints a single [ShareImagePage] in fixed 1080×1920 logical coordinates.
void paintShareImage(
  Canvas canvas, {
  required ShareImagePage page,
  required ShareImagePalette palette,
  ui.Image? logoImage,
}) {
  const fullRect = Rect.fromLTWH(
    0,
    0,
    ShareImageMetrics.width,
    ShareImageMetrics.height,
  );

  // 1. Background vertical gradient.
  canvas.drawRect(
    fullRect,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: palette.background,
        stops: ShareImagePalette.backgroundStops,
      ).createShader(fullRect),
  );

  // 2. Top glow ellipse.
  final glowRect = Rect.fromCenter(
    center: const Offset(540, 200),
    width: 660 * 2,
    height: 420 * 2,
  );
  canvas.drawOval(
    glowRect,
    Paint()
      ..shader = _ellipticalRadialShader(
        bounds: glowRect,
        cxFrac: 0.5,
        cyFrac: 0.5,
        rFrac: 0.5,
        colors: [
          palette.glow.withValues(alpha: palette.glowOpacity),
          palette.glow.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 1.0],
      ),
  );

  // 3. Outer stone arch.
  final outerArch = buildCuspedArchPath(
    cx: 540,
    base: 1960,
    width: 1016,
    height: 1896,
    cusps: 9,
    pointiness: 0.58,
  );
  final outerBounds = outerArch.getBounds();
  canvas.drawPath(
    outerArch,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 14
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [palette.stoneTop, palette.stoneBottom],
      ).createShader(outerBounds),
  );

  // 4. Inner room arch fill and outline.
  final innerArch = buildCuspedArchPath(
    cx: 540,
    base: 1950,
    width: 992,
    height: 1868,
    cusps: 9,
    pointiness: 0.58,
  );
  final innerBounds = innerArch.getBounds();
  canvas.drawPath(
    innerArch,
    Paint()
      ..shader = _ellipticalRadialShader(
        bounds: innerBounds,
        cxFrac: 0.5,
        cyFrac: 0.4,
        rFrac: 0.66,
        colors: [palette.roomCenter, palette.roomMiddle, palette.roomEdge],
        stops: const [0.0, 0.55, 1.0],
      ),
  );
  canvas.drawPath(
    innerArch,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = palette.innerArchLine,
  );

  // 5. Logo (centre 310×300 crop drawn at 110×106).
  if (logoImage != null) {
    final cropW = math.min(310.0, logoImage.width.toDouble());
    final cropH = math.min(300.0, logoImage.height.toDouble());
    final src = Rect.fromCenter(
      center: Offset(logoImage.width / 2, logoImage.height / 2),
      width: cropW,
      height: cropH,
    );
    const dst = Rect.fromLTWH(485, 88, 110, 106);
    final paint = Paint()..filterQuality = FilterQuality.high;
    if (palette.darkenLogo) {
      paint.colorFilter = const ColorFilter.matrix(_lightLogoColorMatrix);
    }
    canvas.drawImageRect(logoImage, src, dst, paint);
  }

  // 6. Title.
  final titleBottom = _paintTextBlock(
    canvas,
    text: page.title,
    x: ShareImageMetrics.headerLeft,
    y: ShareImageMetrics.headerTop,
    width: ShareImageMetrics.headerWidth,
    fontSize: ShareImageMetrics.titleFontSize,
    lineHeight: ShareImageMetrics.titleLineHeight,
    fontWeight: FontWeight.w700,
    color: palette.title,
    textAlign: TextAlign.center,
  );

  // 7. Date line (shrunk to fit one row within 900 px if needed).
  _paintSingleLineFit(
    canvas,
    text: page.dateLine,
    x: ShareImageMetrics.headerLeft,
    y: titleBottom,
    maxWidth: ShareImageMetrics.headerWidth,
    baseFontSize: ShareImageMetrics.dateFontSize,
    baseLineHeight: ShareImageMetrics.dateLineHeight,
    fontWeight: FontWeight.w500,
    color: palette.dateLine,
  );

  // 8. Body text area, vertically centred.
  _paintBody(canvas, page: page, palette: palette);

  // 9. Footer rule (2 px border starting at y = 1744).
  const ruleY = ShareImageMetrics.footerRuleTop +
      ShareImageMetrics.footerRuleThickness / 2;
  canvas.drawLine(
    const Offset(ShareImageMetrics.footerRuleLeft, ruleY),
    const Offset(
      ShareImageMetrics.footerRuleLeft + ShareImageMetrics.footerRuleWidth,
      ruleY,
    ),
    Paint()
      ..color = palette.footerRule
      ..strokeWidth = ShareImageMetrics.footerRuleThickness,
  );

  // 10. Footer lines.
  const footerLine1Y = ShareImageMetrics.footerRuleTop +
      ShareImageMetrics.footerRuleThickness +
      ShareImageMetrics.footerPaddingTop;
  final footerLine2Y = _paintTextBlock(
    canvas,
    text: ShareImageMetrics.footerLine1Text,
    x: ShareImageMetrics.footerRuleLeft,
    y: footerLine1Y,
    width: ShareImageMetrics.footerRuleWidth,
    fontSize: ShareImageMetrics.footerLine1FontSize,
    lineHeight: ShareImageMetrics.footerLine1LineHeight,
    fontWeight: FontWeight.w700,
    color: palette.accent,
    textAlign: TextAlign.center,
  );
  _paintTextBlock(
    canvas,
    text: ShareImageMetrics.footerLine2Text,
    x: ShareImageMetrics.footerRuleLeft,
    y: footerLine2Y,
    width: ShareImageMetrics.footerRuleWidth,
    fontSize: ShareImageMetrics.footerLine2FontSize,
    lineHeight: ShareImageMetrics.footerLine2LineHeight,
    fontWeight: FontWeight.w500,
    color: palette.text,
    textAlign: TextAlign.center,
  );
}

void _paintBody(
  Canvas canvas, {
  required ShareImagePage page,
  required ShareImagePalette palette,
}) {
  final painters = <TextPainter>[];
  final gaps = <double>[];
  var totalHeight = 0.0;

  if (page.heading != null) {
    final headingPainter = _layoutPainter(
      text: page.heading!,
      width: ShareImageMetrics.bodyWidth,
      fontSize: ShareImageMetrics.explanationHeadingFontSize,
      lineHeight: ShareImageMetrics.explanationHeadingLineHeight,
      fontWeight: FontWeight.w700,
      color: palette.accent,
      textAlign: TextAlign.center,
    );
    painters.add(headingPainter);
    gaps.add(ShareImageMetrics.explanationHeadingGap);
    totalHeight += headingPainter.height;
    if (page.blocks.isNotEmpty) {
      totalHeight += ShareImageMetrics.explanationHeadingGap;
    }
  }

  for (var i = 0; i < page.blocks.length; i++) {
    final painter = _layoutPainter(
      text: page.blocks[i],
      width: ShareImageMetrics.bodyWidth,
      fontSize: page.fontSize,
      lineHeight: page.lineHeight,
      fontWeight: page.fontWeight,
      color: palette.text,
      textAlign: page.textAlign,
    );
    if (page.kind == ShareImageKind.hukamnama) _balanceRows(painter);
    painters.add(painter);
    final gap = i < page.blocks.length - 1 ? page.blockGap : 0.0;
    gaps.add(gap);
    totalHeight += painter.height + gap;
  }

  var y = ShareImageMetrics.bodyTop +
      (ShareImageMetrics.bodyHeight - totalHeight) / 2;
  for (var i = 0; i < painters.length; i++) {
    final painter = painters[i];
    final x = ShareImageMetrics.bodyLeft +
        (ShareImageMetrics.bodyWidth - painter.width) / 2;
    painter.paint(canvas, Offset(x, y));
    y += painter.height + gaps[i];
    painter.dispose();
  }
}

/// Narrows a wrapped line to the least width that keeps its row count, so no
/// row is left with a single word.
void _balanceRows(TextPainter painter) {
  final rows = painter.computeLineMetrics().length;
  if (rows < 2) return;
  var lo = painter.width / rows;
  var hi = painter.width;
  while (hi - lo > 1) {
    final mid = (lo + hi) / 2;
    painter.layout(minWidth: mid, maxWidth: mid);
    if (painter.computeLineMetrics().length > rows) {
      lo = mid;
    } else {
      hi = mid;
    }
  }
  painter.layout(minWidth: hi, maxWidth: hi);
}

TextPainter _layoutPainter({
  required String text,
  required double width,
  required double fontSize,
  required double lineHeight,
  required FontWeight fontWeight,
  required Color color,
  required TextAlign textAlign,
}) {
  return TextPainter(
    text: TextSpan(
      text: shareDisplayText(text),
      style: buildShareTextStyle(
        fontSize: fontSize,
        lineHeight: lineHeight,
        fontWeight: fontWeight,
        color: color,
      ),
    ),
    textAlign: textAlign,
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
    strutStyle: buildShareStrutStyle(
      fontSize: fontSize,
      lineHeight: lineHeight,
    ),
  )..layout(minWidth: width, maxWidth: width);
}

double _paintTextBlock(
  Canvas canvas, {
  required String text,
  required double x,
  required double y,
  required double width,
  required double fontSize,
  required double lineHeight,
  required FontWeight fontWeight,
  required Color color,
  required TextAlign textAlign,
}) {
  final painter = _layoutPainter(
    text: text,
    width: width,
    fontSize: fontSize,
    lineHeight: lineHeight,
    fontWeight: fontWeight,
    color: color,
    textAlign: textAlign,
  );
  painter.paint(canvas, Offset(x, y));
  final bottom = y + painter.height;
  painter.dispose();
  return bottom;
}

void _paintSingleLineFit(
  Canvas canvas, {
  required String text,
  required double x,
  required double y,
  required double maxWidth,
  required double baseFontSize,
  required double baseLineHeight,
  required FontWeight fontWeight,
  required Color color,
}) {
  if (text.isEmpty) return;

  final measure = TextPainter(
    text: TextSpan(
      text: text,
      style: buildShareTextStyle(
        fontSize: baseFontSize,
        lineHeight: baseLineHeight,
        fontWeight: fontWeight,
        color: color,
      ),
    ),
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
    maxLines: 1,
    strutStyle: buildShareStrutStyle(
      fontSize: baseFontSize,
      lineHeight: baseLineHeight,
    ),
  )..layout();

  final naturalWidth = measure.width;
  measure.dispose();

  var fontSize = baseFontSize;
  var lineHeight = baseLineHeight;
  if (naturalWidth > maxWidth && naturalWidth > 0) {
    final scale = maxWidth / naturalWidth;
    fontSize = baseFontSize * scale;
    lineHeight = baseLineHeight * scale;
  }

  final yOffset = (baseLineHeight - lineHeight) / 2;
  _paintTextBlock(
    canvas,
    text: text,
    x: x,
    y: y + yOffset,
    width: maxWidth,
    fontSize: fontSize,
    lineHeight: lineHeight,
    fontWeight: fontWeight,
    color: color,
    textAlign: TextAlign.center,
  );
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
  final scaleX = rx / unitRadius;
  final scaleY = ry / unitRadius;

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

/// [CustomPainter] that scales the 1080×1920 share image into any preview box.
class ShareImagePainter extends CustomPainter {
  const ShareImagePainter({
    required this.page,
    required this.palette,
    this.logoImage,
  });

  final ShareImagePage page;
  final ShareImagePalette palette;
  final ui.Image? logoImage;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final scale = math.min(
      size.width / ShareImageMetrics.width,
      size.height / ShareImageMetrics.height,
    );
    final dx = (size.width - ShareImageMetrics.width * scale) / 2;
    final dy = (size.height - ShareImageMetrics.height * scale) / 2;

    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(scale);
    paintShareImage(
      canvas,
      page: page,
      palette: palette,
      logoImage: logoImage,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant ShareImagePainter oldDelegate) {
    return oldDelegate.page != page ||
        oldDelegate.palette != palette ||
        oldDelegate.logoImage != logoImage;
  }
}
