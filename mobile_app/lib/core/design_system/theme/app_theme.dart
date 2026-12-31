import 'package:flutter/material.dart';

import '../models/app_tokens.dart';
import '../models/theme_config.dart';
import 'sacred_art.dart';
import 'sacred_dark_theme.dart';

class AppTheme {
  AppTheme._();

  /// Resolve a [ThemeData] from [config].
  ///
  /// Base tokens come from the [ThemeConfig.themeId] preset.
  /// If [ThemeConfig.tokenOverrides] is provided (e.g. fetched from
  /// Firebase Remote Config), those values are patched on top before building.
  static ThemeData resolve(ThemeConfig config) {
    AppTokens tokens = _baseTokens(config.themeId);

    if (config.tokenOverrides != null && config.tokenOverrides!.isNotEmpty) {
      tokens = tokens.mergeFromJson(config.tokenOverrides!);
    }

    final brightness = config.themeId == 'sacred_radiance_light'
        ? Brightness.light
        : Brightness.dark;

    final sacredArt = switch (config.themeId) {
      'sacred_radiance_light' => SacredArt.light,
      'green' => SacredArt.green,
      'purple' => SacredArt.purple,
      'sacred_radiance_dark' || _ => SacredArt.dark,
    };

    return buildThemeFromTokens(
      tokens,
      brightness: brightness,
      sacredArt: sacredArt,
    );
  }

  static AppTokens _baseTokens(String themeId) {
    switch (themeId) {
      case 'sacred_radiance_light':
        return AppTokens.sacredRadianceLight();
      case 'green':
        return AppTokens.green();
      case 'purple':
        return AppTokens.purple();
      case 'sacred_radiance_dark':
      default:
        return AppTokens.sacredRadianceDark();
    }
  }
}
