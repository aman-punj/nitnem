import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nitnem/core/hukamnama_share/share_image_layout.dart';
import 'package:nitnem/core/hukamnama_share/share_image_palette.dart';
import 'package:nitnem/models/hukamnama_model.dart';

import 'test_helpers.dart';

String _stripWhitespace(String value) =>
    value.replaceAll(RegExp(r'\s+'), '');

double _measurePageHeight(ShareImagePage page) {
  var total = 0.0;
  if (page.heading != null) {
    total += measureShareBlockHeight(
      page.heading!,
      fontSize: ShareImageMetrics.explanationHeadingFontSize,
      lineHeight: ShareImageMetrics.explanationHeadingLineHeight,
      fontWeight: FontWeight.w700,
      textAlign: TextAlign.center,
    );
    if (page.blocks.isNotEmpty) {
      total += ShareImageMetrics.explanationHeadingGap;
    }
  }
  for (var i = 0; i < page.blocks.length; i++) {
    total += measureShareBlockHeight(
      page.blocks[i],
      fontSize: page.fontSize,
      lineHeight: page.lineHeight,
      fontWeight: page.fontWeight,
      textAlign: page.textAlign,
    );
    if (i < page.blocks.length - 1) {
      total += page.blockGap;
    }
  }
  return total;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Map<String, HukamnamaModel> fixtures;

  setUpAll(() async {
    await loadShareImageTestFonts();
    fixtures = loadHukamnamaFixtures();
  });

  group('palettes', () {
    test('match PRD colour values and darkenLogo flag', () {
      expect(ShareImagePalette.of(ShareImageTheme.green), same(ShareImagePalette.green));
      expect(ShareImagePalette.of(ShareImageTheme.light), same(ShareImagePalette.light));
      expect(ShareImagePalette.of(ShareImageTheme.dark), same(ShareImagePalette.dark));
      expect(ShareImagePalette.of(ShareImageTheme.purple), same(ShareImagePalette.purple));

      expect(ShareImagePalette.green.darkenLogo, isFalse);
      expect(ShareImagePalette.light.darkenLogo, isTrue);
      expect(ShareImagePalette.dark.darkenLogo, isFalse);
      expect(ShareImagePalette.purple.darkenLogo, isFalse);

      expect(
        ShareImagePalette.green.background,
        const [Color(0xFF0F5561), Color(0xFF0A3B45), Color(0xFF05222A), Color(0xFF03151A)],
      );
      expect(ShareImagePalette.green.glow, const Color(0xFFF6C95F));
      expect(ShareImagePalette.green.glowOpacity, 0.36);
      expect(ShareImagePalette.green.roomCenter, const Color(0xFF1B5D66));
      expect(ShareImagePalette.green.roomMiddle, const Color(0xFF11464F));
      expect(ShareImagePalette.green.roomEdge, const Color(0xFF0A343D));
      expect(ShareImagePalette.green.stoneTop, const Color(0xFFF1EEE2));
      expect(ShareImagePalette.green.stoneBottom, const Color(0xFF7F9C99));
      expect(ShareImagePalette.green.innerArchLine, const Color(0xFFE0AE48));
      expect(ShareImagePalette.green.title, const Color(0xFFFFE9AE));
      expect(ShareImagePalette.green.dateLine, const Color(0xFFCFE3E2));
      expect(ShareImagePalette.green.accent, const Color(0xFFF6CF70));
      expect(ShareImagePalette.green.text, const Color(0xFFF6F4EA));
      expect(ShareImagePalette.green.footerRule, const Color(0xFF3C7A83));

      expect(
        ShareImagePalette.light.background,
        const [Color(0xFFE3CD9C), Color(0xFFE8D9B8), Color(0xFFE6D8BA), Color(0xFFDDCBA4)],
      );
      expect(ShareImagePalette.light.glow, const Color(0xFFF6C24A));
      expect(ShareImagePalette.light.glowOpacity, 0.55);
      expect(ShareImagePalette.light.roomCenter, const Color(0xFFFFFDF7));
      expect(ShareImagePalette.light.roomMiddle, const Color(0xFFFCF6E8));
      expect(ShareImagePalette.light.roomEdge, const Color(0xFFF3E8D0));
      expect(ShareImagePalette.light.stoneTop, const Color(0xFFFFFFFF));
      expect(ShareImagePalette.light.stoneBottom, const Color(0xFFBFA871));
      expect(ShareImagePalette.light.innerArchLine, const Color(0xFFB8860B));
      expect(ShareImagePalette.light.title, const Color(0xFF8A4B00));
      expect(ShareImagePalette.light.dateLine, const Color(0xFF5C4A2A));
      expect(ShareImagePalette.light.accent, const Color(0xFF8A4B00));
      expect(ShareImagePalette.light.text, const Color(0xFF2B2212));
      expect(ShareImagePalette.light.footerRule, const Color(0xFFD0B878));

      expect(
        ShareImagePalette.dark.background,
        const [Color(0xFF2C2517), Color(0xFF1E1A12), Color(0xFF131313), Color(0xFF0E0E0E)],
      );
      expect(ShareImagePalette.dark.glow, const Color(0xFFF2CA50));
      expect(ShareImagePalette.dark.glowOpacity, 0.36);
      expect(ShareImagePalette.dark.roomCenter, const Color(0xFF33291A));
      expect(ShareImagePalette.dark.roomMiddle, const Color(0xFF261F14));
      expect(ShareImagePalette.dark.roomEdge, const Color(0xFF181510));
      expect(ShareImagePalette.dark.stoneTop, const Color(0xFFF3EAD8));
      expect(ShareImagePalette.dark.stoneBottom, const Color(0xFF8C7C5E));
      expect(ShareImagePalette.dark.innerArchLine, const Color(0xFFE0B640));
      expect(ShareImagePalette.dark.title, const Color(0xFFFFE9AE));
      expect(ShareImagePalette.dark.dateLine, const Color(0xFFD0C5AF));
      expect(ShareImagePalette.dark.accent, const Color(0xFFF2CA50));
      expect(ShareImagePalette.dark.text, const Color(0xFFF4EFE6));
      expect(ShareImagePalette.dark.footerRule, const Color(0xFF6B5A2E));

      expect(
        ShareImagePalette.purple.background,
        const [Color(0xFF632552), Color(0xFF451838), Color(0xFF290D22), Color(0xFF170612)],
      );
      expect(ShareImagePalette.purple.glow, const Color(0xFFFF8E50));
      expect(ShareImagePalette.purple.glowOpacity, 0.36);
      expect(ShareImagePalette.purple.roomCenter, const Color(0xFF7A3363));
      expect(ShareImagePalette.purple.roomMiddle, const Color(0xFF5A2349));
      expect(ShareImagePalette.purple.roomEdge, const Color(0xFF3B1431));
      expect(ShareImagePalette.purple.stoneTop, const Color(0xFFF9E8E2));
      expect(ShareImagePalette.purple.stoneBottom, const Color(0xFFA8718D));
      expect(ShareImagePalette.purple.innerArchLine, const Color(0xFFF08A4B));
      expect(ShareImagePalette.purple.title, const Color(0xFFFFD2AE));
      expect(ShareImagePalette.purple.dateLine, const Color(0xFFF0D9E5));
      expect(ShareImagePalette.purple.accent, const Color(0xFFFFAA6B));
      expect(ShareImagePalette.purple.text, const Color(0xFFFFF3EC));
      expect(ShareImagePalette.purple.footerRule, const Color(0xFF9A5280));
    });
  });

  group('date line formatting', () {
    const sep = ' \u00A0·\u00A0 ';
    final gurmukhiRegex = RegExp(r'[\u0A00-\u0A7F]');

    test('formats ISO date, place, Ang, and pagination', () {
      expect(
        formatShareDateLine(
          date: '2026-12-31',
          source: 'Sri Darbar Sahib, Amritsar — Ang 661',
        ),
        '31 December 2026${sep}Sri Darbar Sahib, Amritsar${sep}Ang 661',
      );
      expect(
        formatShareDateLine(
          date: '2026-01-05',
          source: 'Sri Darbar Sahib, Amritsar — Ang 661',
          pageNumber: 1,
          pageCount: 2,
        ),
        '5 January 2026${sep}Sri Darbar Sahib, Amritsar${sep}Ang 661${sep}1/2',
      );
    });

    test('keeps unparseable dates as-is', () {
      expect(
        formatShareDateLine(date: 'Today', source: ''),
        'Today',
      );
      expect(
        formatShareDateLine(date: '2026-13-45', source: ''),
        '2026-13-45',
      );
    });

    test('drops Gurmukhi and missing Ang segments', () {
      final normalGurmukhiLine =
          fixtures['normal']!.gurmukhi.split('\n').first;

      final withGurmukhiAfterDash = formatShareDateLine(
        date: '2026-12-31',
        source: 'Sri Darbar Sahib, Amritsar — $normalGurmukhiLine',
      );
      expect(
        withGurmukhiAfterDash,
        '31 December 2026${sep}Sri Darbar Sahib, Amritsar',
      );
      expect(gurmukhiRegex.hasMatch(withGurmukhiAfterDash), isFalse);

      final withMissingAng = formatShareDateLine(
        date: '2026-12-31',
        source: 'Sri Darbar Sahib, Amritsar —   ',
      );
      expect(
        withMissingAng,
        '31 December 2026${sep}Sri Darbar Sahib, Amritsar',
      );

      final withGurmukhiPlace = formatShareDateLine(
        date: '2026-12-31',
        source: '$normalGurmukhiLine — Ang 661',
      );
      expect(withGurmukhiPlace, '31 December 2026${sep}Ang 661');
      expect(gurmukhiRegex.hasMatch(withGurmukhiPlace), isFalse);

      expect(
        formatShareDateLine(date: '2026-12-31', source: ''),
        '31 December 2026',
      );
    });
  });

  group('fixture layouts', () {
    for (final key in const ['short', 'normal', 'long', 'very_long']) {
      test('hukamnama "$key" preserves all text, fits, and balances', () {
        final model = fixtures[key]!;
        final pages = layoutHukamnamaPages(model);
        expect(pages, isNotEmpty);

        final combined = pages.expand((p) => p.blocks).join();
        expect(_stripWhitespace(combined), _stripWhitespace(model.gurmukhi));

        final fontSize = pages.first.fontSize;
        final lineHeight = pages.first.lineHeight;
        expect(fontSize, inInclusiveRange(34, 50));
        expect(lineHeight, inInclusiveRange(48, 70));

        final heights = <double>[];
        for (var i = 0; i < pages.length; i++) {
          final page = pages[i];
          expect(page.kind, ShareImageKind.hukamnama);
          expect(page.heading, isNull);
          expect(page.fontSize, fontSize);
          expect(page.lineHeight, lineHeight);
          expect(page.pageNumber, i + 1);
          expect(page.pageCount, pages.length);

          final h = _measurePageHeight(page);
          expect(h, lessThanOrEqualTo(ShareImageMetrics.bodyHeight));
          heights.add(h);
        }

        if (pages.length > 1) {
          final tallest = heights.reduce((a, b) => a > b ? a : b);
          final shortest = heights.reduce((a, b) => a < b ? a : b);
          expect(shortest, greaterThan(tallest * 0.6));
          expect(pages.first.dateLine, endsWith('1/${pages.length}'));
        } else {
          expect(pages.first.dateLine, isNot(contains('1/1')));
        }
      });

      test('explanation "$key" preserves all text, fits, and balances', () {
        final model = fixtures[key]!;
        final pages = layoutExplanationPages(model);
        expect(pages, isNotEmpty);

        final combined = pages.expand((p) => p.blocks).join();
        expect(
          _stripWhitespace(combined),
          _stripWhitespace(model.translationPunjabi),
        );

        final fontSize = pages.first.fontSize;
        final lineHeight = pages.first.lineHeight;
        expect(fontSize, inInclusiveRange(32, 38));
        expect(lineHeight, inInclusiveRange(47, 57));

        final heights = <double>[];
        for (var i = 0; i < pages.length; i++) {
          final page = pages[i];
          expect(page.kind, ShareImageKind.explanation);
          expect(page.heading, ShareImageMetrics.explanationHeadingText);
          expect(page.fontSize, fontSize);
          expect(page.lineHeight, lineHeight);
          expect(page.pageNumber, i + 1);
          expect(page.pageCount, pages.length);

          final h = _measurePageHeight(page);
          expect(h, lessThanOrEqualTo(ShareImageMetrics.bodyHeight));
          heights.add(h);
        }

        if (pages.length > 1) {
          final tallest = heights.reduce((a, b) => a > b ? a : b);
          final shortest = heights.reduce((a, b) => a < b ? a : b);
          expect(shortest, greaterThan(tallest * 0.55));
          expect(pages.first.dateLine, endsWith('1/${pages.length}'));
        }
      });
    }
  });

  group('paragraph rules and edge cases', () {
    test('splits normal explanation into 5 stanza paragraphs', () {
      final paragraphs =
          prepareExplanationParagraphs(fixtures['normal']!.translationPunjabi);
      expect(paragraphs, hasLength(5));
      expect(paragraphs[0], endsWith('।੧।'));
      expect(paragraphs[1], contains('ਰਹਾਉ'));
      expect(paragraphs[2], endsWith('।੨।'));
      expect(paragraphs[3], endsWith('।੩।'));
      expect(paragraphs[4], endsWith('।੪।੩।੫।'));
    });

    test('splits on double danda stanza marks and standalone ਰਹਾਉ', () {
      final normalParagraphs =
          prepareExplanationParagraphs(fixtures['normal']!.translationPunjabi);
      final doubleDanda = [
        normalParagraphs[0].replaceAll('।੧।', '॥੧॥'),
        normalParagraphs[1].replaceAll('।੧।ਰਹਾਉ।', '॥੧॥ ਰਹਾਉ ॥'),
        normalParagraphs[2].replaceAll('।੨।', '॥੨॥'),
      ].join('\n');

      final parsed = prepareExplanationParagraphs(doubleDanda);
      expect(parsed, hasLength(3));
      expect(parsed[0], endsWith('॥੧॥'));
      expect(parsed[1], contains('ਰਹਾਉ'));
      expect(parsed[2], endsWith('॥੨॥'));
    });

    test('keeps text with no marks as a single paragraph', () {
      final stripped = fixtures['normal']!.translationPunjabi
          .replaceAll(RegExp(r'[।॥][੦-੯0-9]+[।॥]'), '')
          .replaceAll('ਰਹਾਉ', '');
      final parsed = prepareExplanationParagraphs(stripped);
      expect(parsed, hasLength(1));
      expect(_stripWhitespace(parsed.first), _stripWhitespace(stripped));
    });

    test('giant single paragraph without marks splits at word boundaries', () {
      final baseClean = fixtures['very_long']!.translationPunjabi
          .replaceAll(RegExp(r'[।॥][੦-੯0-9]+[।॥]'), '')
          .replaceAll('ਰਹਾਉ', '')
          .replaceAll('\n', ' ');
      final giant = List.filled(4, baseClean).join(' ');
      final model = HukamnamaModel(
        date: '2026-12-26',
        gurmukhi: fixtures['very_long']!.gurmukhi,
        translationEnglish: '',
        translationPunjabi: giant,
        source: fixtures['very_long']!.source,
      );

      final paragraphs = prepareExplanationParagraphs(model.translationPunjabi);
      expect(paragraphs, hasLength(1));

      final pages = layoutExplanationPages(model);
      expect(pages.length, greaterThan(1));

      final combined = pages.expand((p) => p.blocks).join(' ');
      expect(_stripWhitespace(combined), _stripWhitespace(giant));

      final heights = <double>[];
      for (final page in pages) {
        final h = _measurePageHeight(page);
        expect(h, lessThanOrEqualTo(ShareImageMetrics.bodyHeight));
        heights.add(h);
      }

      // Every page should contain whole words from the source.
      final sourceWords = giant.trim().split(RegExp(r'\s+')).toSet();
      for (final page in pages) {
        final pageWords = page.blocks.join(' ').trim().split(RegExp(r'\s+'));
        for (final word in pageWords) {
          expect(sourceWords, contains(word));
        }
      }

      final tallest = heights.reduce((a, b) => a > b ? a : b);
      final shortest = heights.reduce((a, b) => a < b ? a : b);
      expect(shortest, greaterThan(tallest * 0.6));
    });

    test('empty explanation and empty gurmukhi produce zero pages', () {
      const emptyModel = HukamnamaModel(
        date: '2026-12-31',
        gurmukhi: '   \n\n  ',
        translationEnglish: '',
        translationPunjabi: '\n  \n',
        source: 'Sri Darbar Sahib, Amritsar — Ang 661',
      );
      expect(layoutHukamnamaPages(emptyModel), isEmpty);
      expect(layoutExplanationPages(emptyModel), isEmpty);
    });
  });
}
