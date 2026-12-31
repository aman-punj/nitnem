import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nitnem/core/hukamnama_share/share_image_layout.dart';

void main() {
  String plain(String s) =>
      s.replaceAll('\u2060', '').replaceAll('\u00A0', ' ');

  test('puts misplaced signs in the right order', () {
    expect(shareDisplayText('ਤੰੂ'), 'ਤ\u0A42\u0A70');
    expect(shareDisplayText('ਹੰੁਦਾ'), 'ਹ\u0A41\u0A70ਦਾ');
    expect(shareDisplayText('ਤੱੁ੍ਰਠ'), 'ਤ\u0A4Dਰ\u0A41\u0A71ਠ');
  });

  test('keeps dandas and stanza numbers with their word', () {
    expect(shareDisplayText('ਹੋਈ ॥੨॥੩॥'),
        'ਹੋਈ\u00A0॥\u2060੨\u2060॥\u2060੩\u2060॥');
  });

  test('never changes Gurbani, and only reorders the explanation', () {
    final data = jsonDecode(
      File('test/hukamnama_share/fixtures/hukamnamas.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    List<int> sorted(String s) => s.runes.toList()..sort();
    for (final item in data.values) {
      final gurbani = item['gurmukhi'] as String;
      expect(plain(shareDisplayText(gurbani)), gurbani);
      final explanation = item['translationPunjabi'] as String;
      expect(sorted(plain(shareDisplayText(explanation))),
          sorted(explanation));
    }
  });
}
