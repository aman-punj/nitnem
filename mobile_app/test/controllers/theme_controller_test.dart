import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/font_size_controller.dart';
import 'package:nitnem/controllers/theme_controller.dart';
import 'package:nitnem/core/design_system/models/app_tokens.dart';
import 'package:nitnem/core/design_system/models/theme_config.dart';
import 'package:nitnem/core/design_system/theme/app_theme.dart';
import 'package:nitnem/core/design_system/widgets/sacred_theme_picker.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

double _contrast(Color a, Color b) {
  final l = [a.computeLuminance(), b.computeLuminance()]..sort();
  return (l[1] + 0.05) / (l[0] + 0.05);
}

Future<ThemeController> _start(Map<String, Object> saved) async {
  SharedPreferences.setMockInitialValues(saved);
  await SharedPrefsService.resetForTest();
  return ThemeController()..onInit();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => Get.testMode = true);

  test('themes saved by older versions still load', () async {
    expect((await _start({})).selectedTheme.value, 'auto');
    expect((await _start({'theme_is_dark': true})).selectedTheme.value, 'dark');
    final light = await _start({'theme_is_light': true});
    expect(light.selectedTheme.value, 'light');
    expect(light.themeMode, ThemeMode.light);
    expect(light.darkThemeId, 'sacred_radiance_dark');
  });

  testWidgets('each theme is kept after a restart', (tester) async {
    await tester.pumpWidget(const GetMaterialApp(home: SizedBox()));
    final first = await _start({});
    for (final name in ['green', 'purple', 'dark', 'light', 'auto']) {
      first.setTheme(name);
      await tester.pumpAndSettle();
      final restarted = ThemeController()..onInit();
      expect(restarted.selectedTheme.value, name);
    }
  });

  // A widget test, because building a theme starts loading its fonts.
  testWidgets('green and purple are dark and use their own colours',
      (tester) async {
    for (final name in ['green', 'purple']) {
      final controller = await _start({'theme_is_$name': true});
      expect(controller.themeMode, ThemeMode.dark);
      expect(controller.darkThemeId, name);
      final theme = AppTheme.resolve(ThemeConfig(themeId: name));
      expect(theme.brightness, Brightness.dark);
      expect(
        theme.colorScheme.primary,
        name == 'green' ? AppTokens.green().primary : AppTokens.purple().primary,
      );
    }
  });

  test('green and purple text is easy to read', () {
    for (final t in [AppTokens.green(), AppTokens.purple()]) {
      for (final surface in [t.background, t.surfaceContainerHighest]) {
        for (final text in [t.onSurface, t.onSurfaceVariant, t.primary]) {
          expect(_contrast(text, surface), greaterThanOrEqualTo(4.5));
        }
      }
      expect(_contrast(t.onPrimary, t.primary), greaterThanOrEqualTo(4.5));
    }
  });

  testWidgets('picker shows all themes on a small phone', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    await SharedPrefsService.resetForTest();
    Get.put(FontSizeController());
    addTearDown(Get.reset);
    String? tapped;
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.resolve(const ThemeConfig(themeId: 'purple')),
      home: Scaffold(
        body: SacredThemePicker(
          selected: 'purple',
          onSelected: (theme) => tapped = theme,
        ),
      ),
    ));
    for (final label in ['Auto', 'Light', 'Dark', 'Green', 'Purple']) {
      expect(find.text(label), findsOneWidget);
    }
    await tester.tap(find.text('Green'));
    expect(tapped, 'green');
    expect(tester.takeException(), isNull);
  });
}
