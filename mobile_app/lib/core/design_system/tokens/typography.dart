import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/font_size_controller.dart';
import 'package:nitnem/services/localization_service.dart';

/// Bundled Gurmukhi font. Inter and Playfair Display have no Gurmukhi letters.
const String kGurmukhiFontFamily = 'Mukta Mahee';

extension GurmukhiFallback on TextStyle {
  /// Uses the bundled font for Punjabi letters instead of the phone's own.
  TextStyle get withGurmukhi => copyWith(
        fontFamilyFallback: [...?fontFamilyFallback, kGurmukhiFontFamily],
      );
}

class SacredTypography {
  SacredTypography._();

  static double get _scale => Get.find<FontSizeController>().fontSizeScale;

  // ─── Heading roles — Playfair Display ────────────────────────────────────

  static TextStyle get displayLg => GoogleFonts.playfairDisplay(
    fontSize: 40 * _scale,
    fontWeight: FontWeight.w700,
    height: 1.2,
    letterSpacing: -0.8,
  ).withGurmukhi;

  static TextStyle get headlineLg => GoogleFonts.playfairDisplay(
    fontSize: 32 * _scale,
    fontWeight: FontWeight.w600,
    height: 1.25,
  ).withGurmukhi;

  /// Mobile-first headline — used in app bars and section titles.
  static TextStyle get headlineLgMobile => GoogleFonts.playfairDisplay(
    fontSize: 22 * _scale,
    fontWeight: FontWeight.w600,
    height: 1.3,
  ).withGurmukhi;

  static TextStyle get headlineMd => GoogleFonts.playfairDisplay(
    fontSize: 24 * _scale,
    fontWeight: FontWeight.w500,
    height: 1.33,
  ).withGurmukhi;

  // ─── Body roles — Inter ──────────────────────────────────────────────────

  static TextStyle get bodyLg => GoogleFonts.inter(
    fontSize: 18 * _scale,
    fontWeight: FontWeight.w400,
    height: 1.7,
  ).withGurmukhi;

  static TextStyle get bodyMd => GoogleFonts.inter(
    fontSize: 16 * _scale,
    fontWeight: FontWeight.w400,
    height: 1.6,
  ).withGurmukhi;

  static TextStyle get bodySm => GoogleFonts.inter(
    fontSize: 14 * _scale,
    fontWeight: FontWeight.w400,
    height: 1.5,
  ).withGurmukhi;

  /// Small uppercase label — navigation metadata, chips.
  static TextStyle get labelSm => GoogleFonts.inter(
    fontSize: 12 * _scale,
    fontWeight: FontWeight.w600,
    // Spacing pulls Gurmukhi words apart.
    letterSpacing: LocalizationService.languageCode == 'en' ? 0.6 : 0,
  ).withGurmukhi;

  static TextStyle get meta => GoogleFonts.inter(
    fontSize: 13 * _scale,
    fontWeight: FontWeight.w500,
  ).withGurmukhi;

  // ─── Gurmukhi — Mukta Mahee (bundled) ─────────────────────────────────

  /// Primary Gurbani reading text. Large, airy line-height for immersive reading.
  static TextStyle get transcript => TextStyle(
    fontFamily: kGurmukhiFontFamily,
    fontSize: 22 * _scale,
    fontWeight: FontWeight.w500,
    height: 1.8,
  );

  /// Compact Gurmukhi — sub-lines, transliterations.
  static TextStyle get transcriptSm => TextStyle(
    fontFamily: kGurmukhiFontFamily,
    fontSize: 18 * _scale,
    fontWeight: FontWeight.w400,
    height: 1.7,
  );

  // ─── Legacy aliases ───────────────────────────────────────────────────────
  static TextStyle get title => headlineLgMobile;
  static TextStyle get body  => bodyMd;
}
