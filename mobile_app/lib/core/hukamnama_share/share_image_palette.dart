import 'package:flutter/painting.dart';

/// Colour themes available for rendered Hukamnama share images.
enum ShareImageTheme { green, light, dark, purple }

/// Immutable colour set for one Hukamnama share image theme.
class ShareImagePalette {
  const ShareImagePalette({
    required this.theme,
    required this.background,
    required this.glow,
    required this.glowOpacity,
    required this.roomCenter,
    required this.roomMiddle,
    required this.roomEdge,
    required this.stoneTop,
    required this.stoneBottom,
    required this.innerArchLine,
    required this.title,
    required this.dateLine,
    required this.accent,
    required this.text,
    required this.footerRule,
    required this.darkenLogo,
  });

  /// Vertical background gradient stops matching the PRD spec.
  static const List<double> backgroundStops = [0.0, 0.30, 0.70, 1.0];

  final ShareImageTheme theme;
  final List<Color> background;
  final Color glow;
  final double glowOpacity;
  final Color roomCenter;
  final Color roomMiddle;
  final Color roomEdge;
  final Color stoneTop;
  final Color stoneBottom;
  final Color innerArchLine;
  final Color title;
  final Color dateLine;

  /// Colour for the explanation heading (`ਵਿਆਖਿਆ`) and footer line 1.
  final Color accent;

  /// Colour for body text and footer line 2.
  final Color text;
  final Color footerRule;

  /// Whether to darken/saturate the logo so it reads clearly on cream.
  final bool darkenLogo;

  static const ShareImagePalette green = ShareImagePalette(
    theme: ShareImageTheme.green,
    background: [
      Color(0xFF0F5561),
      Color(0xFF0A3B45),
      Color(0xFF05222A),
      Color(0xFF03151A),
    ],
    glow: Color(0xFFF6C95F),
    glowOpacity: 0.36,
    roomCenter: Color(0xFF1B5D66),
    roomMiddle: Color(0xFF11464F),
    roomEdge: Color(0xFF0A343D),
    stoneTop: Color(0xFFF1EEE2),
    stoneBottom: Color(0xFF7F9C99),
    innerArchLine: Color(0xFFE0AE48),
    title: Color(0xFFFFE9AE),
    dateLine: Color(0xFFCFE3E2),
    accent: Color(0xFFF6CF70),
    text: Color(0xFFF6F4EA),
    footerRule: Color(0xFF3C7A83),
    darkenLogo: false,
  );

  static const ShareImagePalette light = ShareImagePalette(
    theme: ShareImageTheme.light,
    background: [
      Color(0xFFE3CD9C),
      Color(0xFFE8D9B8),
      Color(0xFFE6D8BA),
      Color(0xFFDDCBA4),
    ],
    glow: Color(0xFFF6C24A),
    glowOpacity: 0.55,
    roomCenter: Color(0xFFFFFDF7),
    roomMiddle: Color(0xFFFCF6E8),
    roomEdge: Color(0xFFF3E8D0),
    stoneTop: Color(0xFFFFFFFF),
    stoneBottom: Color(0xFFBFA871),
    innerArchLine: Color(0xFFB8860B),
    title: Color(0xFF8A4B00),
    dateLine: Color(0xFF5C4A2A),
    accent: Color(0xFF8A4B00),
    text: Color(0xFF2B2212),
    footerRule: Color(0xFFD0B878),
    darkenLogo: true,
  );

  static const ShareImagePalette dark = ShareImagePalette(
    theme: ShareImageTheme.dark,
    background: [
      Color(0xFF2C2517),
      Color(0xFF1E1A12),
      Color(0xFF131313),
      Color(0xFF0E0E0E),
    ],
    glow: Color(0xFFF2CA50),
    glowOpacity: 0.36,
    roomCenter: Color(0xFF33291A),
    roomMiddle: Color(0xFF261F14),
    roomEdge: Color(0xFF181510),
    stoneTop: Color(0xFFF3EAD8),
    stoneBottom: Color(0xFF8C7C5E),
    innerArchLine: Color(0xFFE0B640),
    title: Color(0xFFFFE9AE),
    dateLine: Color(0xFFD0C5AF),
    accent: Color(0xFFF2CA50),
    text: Color(0xFFF4EFE6),
    footerRule: Color(0xFF6B5A2E),
    darkenLogo: false,
  );

  static const ShareImagePalette purple = ShareImagePalette(
    theme: ShareImageTheme.purple,
    background: [
      Color(0xFF632552),
      Color(0xFF451838),
      Color(0xFF290D22),
      Color(0xFF170612),
    ],
    glow: Color(0xFFFF8E50),
    glowOpacity: 0.36,
    roomCenter: Color(0xFF7A3363),
    roomMiddle: Color(0xFF5A2349),
    roomEdge: Color(0xFF3B1431),
    stoneTop: Color(0xFFF9E8E2),
    stoneBottom: Color(0xFFA8718D),
    innerArchLine: Color(0xFFF08A4B),
    title: Color(0xFFFFD2AE),
    dateLine: Color(0xFFF0D9E5),
    accent: Color(0xFFFFAA6B),
    text: Color(0xFFFFF3EC),
    footerRule: Color(0xFF9A5280),
    darkenLogo: false,
  );

  static ShareImagePalette of(ShareImageTheme theme) {
    return switch (theme) {
      ShareImageTheme.green => green,
      ShareImageTheme.light => light,
      ShareImageTheme.dark => dark,
      ShareImageTheme.purple => purple,
    };
  }
}
