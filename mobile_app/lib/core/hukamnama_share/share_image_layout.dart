import 'dart:math' as math;

import 'package:flutter/painting.dart';

import '../../models/hukamnama_model.dart';

/// Fixed canvas and typography constants for Hukamnama share images.
abstract final class ShareImageMetrics {
  static const double width = 1080;
  static const double height = 1920;

  static const String fontFamily = 'Mukta Mahee';
  static const String titleText = 'ਹੁਕਮਨਾਮਾ ਸਾਹਿਬ';
  static const String explanationHeadingText = 'ਵਿਆਖਿਆ';
  static const String footerLine1Text = 'Download Bani Sagar';
  static const String footerLine2Text =
      'for daily Hukamnama, Nitnem and Kirtan';

  static const String dateSeparator = ' \u00A0·\u00A0 ';

  static const double headerLeft = 90;
  static const double headerTop = 200;
  static const double headerWidth = 900;

  static const double titleFontSize = 68;
  static const double titleLineHeight = 88;
  static const double dateFontSize = 30;
  static const double dateLineHeight = 40;

  static const double bodyLeft = 86;
  static const double bodyTop = 352;
  static const double bodyWidth = 908;
  static const double bodyHeight = 1376;

  static const double explanationHeadingFontSize = 42;
  static const double explanationHeadingLineHeight = 52;
  static const double explanationHeadingGap = 12;

  static const double hukamnamaBlockGap = 1;
  static const int hukamnamaMaxFontSize = 50;
  static const int hukamnamaMinFontSize = 34;
  static const double hukamnamaMaxLineHeight = 70;
  static const double hukamnamaMinLineHeight = 48;

  static const double explanationBlockGap = 20;
  static const int explanationMaxFontSize = 38;
  static const int explanationMinFontSize = 32;
  static const double explanationMaxLineHeight = 57;
  static const double explanationMinLineHeight = 47;

  static const double footerRuleLeft = 90;
  static const double footerRuleTop = 1744;
  static const double footerRuleWidth = 900;
  static const double footerRuleThickness = 2;
  static const double footerPaddingTop = 16;
  static const double footerLine1FontSize = 36;
  static const double footerLine1LineHeight = 48;
  static const double footerLine2FontSize = 30;
  static const double footerLine2LineHeight = 40;
}

/// Kind of content rendered on a share image page.
enum ShareImageKind { hukamnama, explanation }

/// Immutable layout data for a single 1080×1920 share image page.
class ShareImagePage {
  ShareImagePage({
    required this.kind,
    required this.title,
    required this.dateLine,
    required this.heading,
    required List<String> blocks,
    required this.fontSize,
    required this.lineHeight,
    required this.blockGap,
    required this.pageNumber,
    required this.pageCount,
  }) : blocks = List<String>.unmodifiable(blocks);

  final ShareImageKind kind;
  final String title;
  final String dateLine;
  final String? heading;
  final List<String> blocks;
  final double fontSize;
  final double lineHeight;
  final double blockGap;
  final int pageNumber;
  final int pageCount;

  TextAlign get textAlign =>
      kind == ShareImageKind.hukamnama ? TextAlign.center : TextAlign.left;

  FontWeight get fontWeight =>
      kind == ShareImageKind.hukamnama ? FontWeight.w500 : FontWeight.w400;
}

const List<String> _englishMonths = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

final RegExp _isoDatePrefix = RegExp(r'^(\d{4})-(\d{2})-(\d{2})(?:$|[T\s])');
final RegExp _gurmukhiChar = RegExp(r'[\u0A00-\u0A7F]');
final RegExp _dashSplit = RegExp(r'\s*[—–]\s*');
final RegExp _angPart = RegExp(r'\bAng\s+\d+', caseSensitive: false);
final RegExp _stanzaMarker = RegExp(r'[।॥][੦-੯0-9]+[।॥]');
final RegExp _whitespace = RegExp(r'\s+');

final RegExp _misplacedSigns = RegExp(
  r'([\u0A05-\u0A39\u0A59-\u0A5E\u0A72-\u0A74])'
  r'((?:[\u0A02\u0A3C\u0A3E-\u0A4C\u0A70\u0A71]|\u0A4D[\u0A15-\u0A39])+)',
);
final RegExp _sign = RegExp(r'\u0A4D[\u0A15-\u0A39]|[\u0A00-\u0A7F]');
final RegExp _spaceBeforeDanda = RegExp(r' +(?=[।॥])');
final RegExp _insideStanzaMark =
    RegExp(r'(?<=[।॥])(?=[੦-੯0-9])|(?<=[੦-੯0-9])(?=[।॥])');

/// Text as drawn. Same letters and signs as the source, but:
/// - signs stored in the wrong order (ਤੰੂ) are put in the order fonts expect
///   (ਤੂੰ), otherwise they show with a dotted circle;
/// - a danda or stanza number never moves to a row without its word.
String shareDisplayText(String text) {
  int rank(String sign) => switch (sign.codeUnitAt(0)) {
        0x0A3C => 0, // nukta
        0x0A4D => 1, // joined letter
        0x0A02 || 0x0A70 || 0x0A71 => 3, // bindi, tippi, addak
        _ => 2, // vowel signs
      };
  return text
      .replaceAllMapped(_misplacedSigns, (m) {
        final signs = [
          for (final s in _sign.allMatches(m[2]!)) s[0]!,
        ];
        // Grouping by rank keeps the source order inside each rank.
        return m[1]! +
            [
              for (var r = 0; r <= 3; r++) ...signs.where((s) => rank(s) == r),
            ].join();
      })
      .replaceAll(_spaceBeforeDanda, '\u00A0')
      .replaceAll(_insideStanzaMark, '\u2060');
}

/// Builds a [TextStyle] matching CSS even half-leading line-height behaviour.
TextStyle buildShareTextStyle({
  required double fontSize,
  required double lineHeight,
  required FontWeight fontWeight,
  Color? color,
}) {
  return TextStyle(
    fontFamily: ShareImageMetrics.fontFamily,
    fontSize: fontSize,
    height: lineHeight / fontSize,
    fontWeight: fontWeight,
    color: color,
    leadingDistribution: TextLeadingDistribution.even,
  );
}

/// Builds a [StrutStyle] that forces every line row to [lineHeight].
StrutStyle buildShareStrutStyle({
  required double fontSize,
  required double lineHeight,
}) {
  return StrutStyle(
    fontFamily: ShareImageMetrics.fontFamily,
    fontSize: fontSize,
    height: lineHeight / fontSize,
    leading: 0,
    forceStrutHeight: true,
    leadingDistribution: TextLeadingDistribution.even,
  );
}

/// Formats the English date line from [date], [source], and optional pagination.
String formatShareDateLine({
  required String date,
  required String source,
  int pageNumber = 1,
  int pageCount = 1,
}) {
  final parts = <String>[];

  final formattedDate = _formatEnglishDate(date);
  if (formattedDate.isNotEmpty) {
    parts.add(formattedDate);
  }

  final trimmedSource = source.trim();
  if (trimmedSource.isNotEmpty) {
    final segments = trimmedSource.split(_dashSplit);
    final place = segments.first.trim();
    if (place.isNotEmpty && !_gurmukhiChar.hasMatch(place)) {
      parts.add(place);
    }
    if (segments.length > 1) {
      final afterDash = segments.sublist(1).join(' — ').trim();
      if (afterDash.isNotEmpty &&
          !_gurmukhiChar.hasMatch(afterDash) &&
          _angPart.hasMatch(afterDash)) {
        parts.add(afterDash);
      }
    }
  }

  if (pageCount > 1) {
    parts.add('$pageNumber/$pageCount');
  }

  return parts.join(ShareImageMetrics.dateSeparator);
}

String _formatEnglishDate(String rawDate) {
  final trimmed = rawDate.trim();
  final match = _isoDatePrefix.firstMatch(trimmed);
  if (match == null) return trimmed;

  final year = int.tryParse(match.group(1)!);
  final month = int.tryParse(match.group(2)!);
  final day = int.tryParse(match.group(3)!);
  if (year == null || month == null || day == null) return trimmed;
  if (month < 1 || month > 12) return trimmed;

  final parsed = DateTime.tryParse(
    '${match.group(1)}-${match.group(2)}-${match.group(3)}',
  );
  if (parsed == null ||
      parsed.year != year ||
      parsed.month != month ||
      parsed.day != day) {
    return trimmed;
  }

  return '$day ${_englishMonths[month - 1]} $year';
}

/// Splits Gurmukhi text into non-empty trimmed source lines.
List<String> prepareHukamnamaLines(String gurmukhi) {
  return gurmukhi
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();
}

/// Groups explanation source lines into paragraphs ending after a stanza mark or ਰਹਾਉ.
List<String> prepareExplanationParagraphs(String explanation) {
  final lines = explanation
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();
  if (lines.isEmpty) return const [];

  final paragraphs = <String>[];
  final buffer = <String>[];

  for (final line in lines) {
    buffer.add(line);
    if (_stanzaMarker.hasMatch(line) || line.contains('ਰਹਾਉ')) {
      paragraphs.add(buffer.join(' '));
      buffer.clear();
    }
  }

  if (buffer.isNotEmpty) {
    paragraphs.add(buffer.join(' '));
  }

  return paragraphs;
}

/// Measures a block height using the exact font, strut, and text area width.
double measureShareBlockHeight(
  String text, {
  required double fontSize,
  required double lineHeight,
  required FontWeight fontWeight,
  required TextAlign textAlign,
  double maxWidth = ShareImageMetrics.bodyWidth,
}) {
  final painter = TextPainter(
    text: TextSpan(
      text: shareDisplayText(text),
      style: buildShareTextStyle(
        fontSize: fontSize,
        lineHeight: lineHeight,
        fontWeight: fontWeight,
      ),
    ),
    textAlign: textAlign,
    textDirection: TextDirection.ltr,
    textScaler: TextScaler.noScaling,
    strutStyle: buildShareStrutStyle(
      fontSize: fontSize,
      lineHeight: lineHeight,
    ),
  )..layout(maxWidth: maxWidth);
  final height = painter.height;
  painter.dispose();
  return height;
}

/// Builds fitted, balanced Hukamnama pages for [model].
List<ShareImagePage> layoutHukamnamaPages(HukamnamaModel model) {
  final lines = prepareHukamnamaLines(model.gurmukhi);
  if (lines.isEmpty) return const [];

  return _layoutPages(
    kind: ShareImageKind.hukamnama,
    model: model,
    rawBlocks: lines,
    heading: null,
    maxFontSize: ShareImageMetrics.hukamnamaMaxFontSize,
    minFontSize: ShareImageMetrics.hukamnamaMinFontSize,
    maxLineHeight: ShareImageMetrics.hukamnamaMaxLineHeight,
    minLineHeight: ShareImageMetrics.hukamnamaMinLineHeight,
    blockGap: ShareImageMetrics.hukamnamaBlockGap,
    fontWeight: FontWeight.w500,
    textAlign: TextAlign.center,
    availableHeight: ShareImageMetrics.bodyHeight,
  );
}

/// Builds fitted, balanced explanation pages for [model].
/// Returns an empty list when the Punjabi explanation is empty.
List<ShareImagePage> layoutExplanationPages(HukamnamaModel model) {
  final paragraphs = prepareExplanationParagraphs(model.translationPunjabi);
  if (paragraphs.isEmpty) return const [];

  final headingHeight = measureShareBlockHeight(
    ShareImageMetrics.explanationHeadingText,
    fontSize: ShareImageMetrics.explanationHeadingFontSize,
    lineHeight: ShareImageMetrics.explanationHeadingLineHeight,
    fontWeight: FontWeight.w700,
    textAlign: TextAlign.center,
  );
  final availableHeight = ShareImageMetrics.bodyHeight -
      headingHeight -
      ShareImageMetrics.explanationHeadingGap;

  return _layoutPages(
    kind: ShareImageKind.explanation,
    model: model,
    rawBlocks: paragraphs,
    heading: ShareImageMetrics.explanationHeadingText,
    maxFontSize: ShareImageMetrics.explanationMaxFontSize,
    minFontSize: ShareImageMetrics.explanationMinFontSize,
    maxLineHeight: ShareImageMetrics.explanationMaxLineHeight,
    minLineHeight: ShareImageMetrics.explanationMinLineHeight,
    blockGap: ShareImageMetrics.explanationBlockGap,
    fontWeight: FontWeight.w400,
    textAlign: TextAlign.left,
    availableHeight: availableHeight,
  );
}

double _interpolateLineHeight({
  required int fontSize,
  required int minFontSize,
  required int maxFontSize,
  required double minLineHeight,
  required double maxLineHeight,
}) {
  if (maxFontSize == minFontSize) return maxLineHeight;
  final t = (fontSize - minFontSize) / (maxFontSize - minFontSize);
  return minLineHeight + (maxLineHeight - minLineHeight) * t;
}

List<ShareImagePage> _layoutPages({
  required ShareImageKind kind,
  required HukamnamaModel model,
  required List<String> rawBlocks,
  required String? heading,
  required int maxFontSize,
  required int minFontSize,
  required double maxLineHeight,
  required double minLineHeight,
  required double blockGap,
  required FontWeight fontWeight,
  required TextAlign textAlign,
  required double availableHeight,
}) {
  // Fast path: try fitting all un-split blocks on a single page first.
  for (var fs = maxFontSize; fs >= minFontSize; fs--) {
    final lh = _interpolateLineHeight(
      fontSize: fs,
      minFontSize: minFontSize,
      maxFontSize: maxFontSize,
      minLineHeight: minLineHeight,
      maxLineHeight: maxLineHeight,
    );
    final heights = _measureBlocks(rawBlocks, fs.toDouble(), lh, fontWeight, textAlign);
    if (_totalHeight(heights, blockGap) <= availableHeight) {
      return [
        ShareImagePage(
          kind: kind,
          title: ShareImageMetrics.titleText,
          dateLine: formatShareDateLine(date: model.date, source: model.source),
          heading: heading,
          blocks: rawBlocks,
          fontSize: fs.toDouble(),
          lineHeight: lh,
          blockGap: blockGap,
          pageNumber: 1,
          pageCount: 1,
        ),
      ];
    }
  }

  // Find the fewest pages that work at the smallest allowed font size.
  final minLh = minLineHeight;
  final minFs = minFontSize.toDouble();
  final minBlocks = _splitOversizedBlocks(
    rawBlocks,
    availableHeight: availableHeight,
    fontSize: minFs,
    lineHeight: minLh,
    fontWeight: fontWeight,
    textAlign: textAlign,
  );
  final minHeights =
      _measureBlocks(minBlocks, minFs, minLh, fontWeight, textAlign);
  final targetPageCount = _minPageCount(minHeights, blockGap, availableHeight);

  // Pick the largest font size that still fits inside targetPageCount.
  var chosenFs = minFs;
  var chosenLh = minLh;
  var chosenBlocks = minBlocks;
  var chosenHeights = minHeights;

  for (var fs = maxFontSize; fs > minFontSize; fs--) {
    final lh = _interpolateLineHeight(
      fontSize: fs,
      minFontSize: minFontSize,
      maxFontSize: maxFontSize,
      minLineHeight: minLineHeight,
      maxLineHeight: maxLineHeight,
    );
    final candidateBlocks = _splitOversizedBlocks(
      rawBlocks,
      availableHeight: availableHeight,
      fontSize: fs.toDouble(),
      lineHeight: lh,
      fontWeight: fontWeight,
      textAlign: textAlign,
    );
    final candidateHeights =
        _measureBlocks(candidateBlocks, fs.toDouble(), lh, fontWeight, textAlign);
    if (_minPageCount(candidateHeights, blockGap, availableHeight) <=
        targetPageCount) {
      chosenFs = fs.toDouble();
      chosenLh = lh;
      chosenBlocks = candidateBlocks;
      chosenHeights = candidateHeights;
      break;
    }
  }

  // Balance pages by height to minimise the tallest page.
  final pageGroups = (rawBlocks.length == 1 && targetPageCount > 1)
      ? _splitSingleBlockBalanced(
          rawBlocks.first,
          pageCount: targetPageCount,
          maxHeight: availableHeight,
          fontSize: chosenFs,
          lineHeight: chosenLh,
          fontWeight: fontWeight,
          textAlign: textAlign,
        )
      : _balanceBlocks(
          chosenBlocks,
          chosenHeights,
          blockGap: blockGap,
          pageCount: targetPageCount,
          maxHeight: availableHeight,
        );

  final count = pageGroups.length;
  return [
    for (var i = 0; i < count; i++)
      ShareImagePage(
        kind: kind,
        title: ShareImageMetrics.titleText,
        dateLine: formatShareDateLine(
          date: model.date,
          source: model.source,
          pageNumber: i + 1,
          pageCount: count,
        ),
        heading: heading,
        blocks: pageGroups[i],
        fontSize: chosenFs,
        lineHeight: chosenLh,
        blockGap: blockGap,
        pageNumber: i + 1,
        pageCount: count,
      ),
  ];
}

List<double> _measureBlocks(
  List<String> blocks,
  double fontSize,
  double lineHeight,
  FontWeight fontWeight,
  TextAlign textAlign,
) {
  return [
    for (final block in blocks)
      measureShareBlockHeight(
        block,
        fontSize: fontSize,
        lineHeight: lineHeight,
        fontWeight: fontWeight,
        textAlign: textAlign,
      ),
  ];
}

double _totalHeight(List<double> heights, double blockGap) {
  if (heights.isEmpty) return 0;
  var sum = 0.0;
  for (final h in heights) {
    sum += h;
  }
  return sum + blockGap * (heights.length - 1);
}

int _minPageCount(List<double> heights, double blockGap, double maxHeight) {
  if (heights.isEmpty) return 0;
  var pages = 1;
  var current = 0.0;
  for (final h in heights) {
    if (current == 0.0) {
      current = h;
    } else if (current + blockGap + h <= maxHeight) {
      current += blockGap + h;
    } else {
      pages++;
      current = h;
    }
  }
  return pages;
}

/// Splits only blocks taller than [availableHeight] at word boundaries.
List<String> _splitOversizedBlocks(
  List<String> blocks, {
  required double availableHeight,
  required double fontSize,
  required double lineHeight,
  required FontWeight fontWeight,
  required TextAlign textAlign,
}) {
  final result = <String>[];
  for (final block in blocks) {
    final h = measureShareBlockHeight(
      block,
      fontSize: fontSize,
      lineHeight: lineHeight,
      fontWeight: fontWeight,
      textAlign: textAlign,
    );
    if (h <= availableHeight) {
      result.add(block);
    } else {
      result.addAll(
        _splitTextByWords(
          block,
          maxHeight: availableHeight,
          fontSize: fontSize,
          lineHeight: lineHeight,
          fontWeight: fontWeight,
          textAlign: textAlign,
        ),
      );
    }
  }
  return result;
}

List<String> _splitTextByWords(
  String text, {
  required double maxHeight,
  required double fontSize,
  required double lineHeight,
  required FontWeight fontWeight,
  required TextAlign textAlign,
}) {
  final words = text.trim().split(_whitespace).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return const [];

  final chunks = <String>[];
  var start = 0;

  while (start < words.length) {
    var lo = start + 1;
    var hi = words.length;
    var best = start + 1;

    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      final candidate = words.sublist(start, mid).join(' ');
      final h = measureShareBlockHeight(
        candidate,
        fontSize: fontSize,
        lineHeight: lineHeight,
        fontWeight: fontWeight,
        textAlign: textAlign,
      );
      if (h <= maxHeight) {
        best = mid;
        lo = mid + 1;
      } else {
        hi = mid - 1;
      }
    }

    chunks.add(words.sublist(start, best).join(' '));
    start = best;
  }

  return chunks;
}

/// Balances a single oversized paragraph across [pageCount] pages at word boundaries.
List<List<String>> _splitSingleBlockBalanced(
  String text, {
  required int pageCount,
  required double maxHeight,
  required double fontSize,
  required double lineHeight,
  required FontWeight fontWeight,
  required TextAlign textAlign,
}) {
  final words = text.trim().split(_whitespace).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return const [];

  final totalHeight = measureShareBlockHeight(
    words.join(' '),
    fontSize: fontSize,
    lineHeight: lineHeight,
    fontWeight: fontWeight,
    textAlign: textAlign,
  );
  var lo = math.max(lineHeight, totalHeight / pageCount - lineHeight);
  var hi = maxHeight;
  var bestChunks = _splitTextByWords(
    text,
    maxHeight: maxHeight,
    fontSize: fontSize,
    lineHeight: lineHeight,
    fontWeight: fontWeight,
    textAlign: textAlign,
  );

  // Binary search the tightest height cap that keeps chunk count <= pageCount.
  for (var i = 0; i < 10; i++) {
    final mid = (lo + hi) / 2;
    if (mid < lineHeight) {
      lo = mid;
      continue;
    }
    final chunks = _splitTextByWords(
      text,
      maxHeight: mid,
      fontSize: fontSize,
      lineHeight: lineHeight,
      fontWeight: fontWeight,
      textAlign: textAlign,
    );
    if (chunks.length <= pageCount) {
      bestChunks = chunks;
      hi = mid;
    } else {
      lo = mid;
    }
  }

  return [for (final chunk in bestChunks) [chunk]];
}

/// Exact DP partition of [blocks] into [pageCount] contiguous pages minimising
/// the tallest page height (and variance as a tie-breaker).
List<List<String>> _balanceBlocks(
  List<String> blocks,
  List<double> heights, {
  required double blockGap,
  required int pageCount,
  required double maxHeight,
}) {
  final n = blocks.length;
  final k = math.min(pageCount, n);
  if (k <= 1) return [blocks];

  final prefix = List<double>.filled(n + 1, 0);
  for (var i = 0; i < n; i++) {
    prefix[i + 1] = prefix[i] + heights[i];
  }

  double rangeHeight(int start, int end) {
    final count = end - start;
    if (count <= 0) return 0;
    return (prefix[end] - prefix[start]) + blockGap * (count - 1);
  }

  const inf = double.infinity;
  final dpMax = List.generate(k + 1, (_) => List<double>.filled(n + 1, inf));
  final dpSq = List.generate(k + 1, (_) => List<double>.filled(n + 1, inf));
  final split = List.generate(k + 1, (_) => List<int>.filled(n + 1, 0));

  dpMax[0][0] = 0;
  dpSq[0][0] = 0;

  for (var p = 1; p <= k; p++) {
    for (var i = p; i <= n; i++) {
      for (var j = p - 1; j < i; j++) {
        final seg = rangeHeight(j, i);
        if (seg > maxHeight + 0.01) continue;
        final prevMax = dpMax[p - 1][j];
        if (prevMax == inf) continue;

        final candMax = math.max(prevMax, seg);
        final candSq = dpSq[p - 1][j] + seg * seg;
        final better = candMax < dpMax[p][i] - 0.01 ||
            ((candMax - dpMax[p][i]).abs() <= 0.01 && candSq < dpSq[p][i]);
        if (better) {
          dpMax[p][i] = candMax;
          dpSq[p][i] = candSq;
          split[p][i] = j;
        }
      }
    }
  }

  // Fallback to greedy if floating-point tolerance ever prevented a DP path.
  if (dpMax[k][n] == inf) {
    return _greedyGroup(blocks, heights, blockGap, maxHeight);
  }

  final groups = List<List<String>>.filled(k, const []);
  var end = n;
  for (var p = k; p >= 1; p--) {
    final start = split[p][end];
    groups[p - 1] = blocks.sublist(start, end);
    end = start;
  }
  return groups;
}

List<List<String>> _greedyGroup(
  List<String> blocks,
  List<double> heights,
  double blockGap,
  double maxHeight,
) {
  final groups = <List<String>>[];
  var current = <String>[];
  var currentHeight = 0.0;

  for (var i = 0; i < blocks.length; i++) {
    final h = heights[i];
    if (current.isEmpty) {
      current.add(blocks[i]);
      currentHeight = h;
    } else if (currentHeight + blockGap + h <= maxHeight) {
      current.add(blocks[i]);
      currentHeight += blockGap + h;
    } else {
      groups.add(current);
      current = [blocks[i]];
      currentHeight = h;
    }
  }
  if (current.isNotEmpty) {
    groups.add(current);
  }
  return groups;
}
