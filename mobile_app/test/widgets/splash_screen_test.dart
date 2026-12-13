import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/app_info_controller.dart';
import 'package:nitnem/controllers/font_size_controller.dart';
import 'package:nitnem/core/design_system/models/theme_config.dart';
import 'package:nitnem/core/design_system/theme/app_theme.dart';
import 'package:nitnem/models/app_config_model.dart';
import 'package:nitnem/models/developer_support_model.dart';
import 'package:nitnem/models/feature_flags_model.dart';
import 'package:nitnem/screens/splash_screen.dart';
import 'package:nitnem/services/app_info_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubAppInfoService implements AppInfoService {
  final StreamController<AppConfig?> _controller =
      StreamController<AppConfig?>.broadcast();

  @override
  Future<AppConfig?> fetchAppInfo() async => null;

  @override
  Stream<AppConfig?> watchAppInfo() => _controller.stream;

  @override
  Future<DeveloperSupport?> fetchDeveloperSupport() async => null;

  @override
  Future<FeatureFlags?> fetchFeatureFlags() async => null;

  @override
  Future<Menu?> fetchMenuSettings() async => null;

  void dispose() {
    _controller.close();
  }
}

void main() {
  setUp(() async {
    Get.testMode = true;
    SharedPreferences.setMockInitialValues({'content_catalog': '[]'});
    await SharedPrefsService.resetForTest();
    Get.put(FontSizeController());
  });

  tearDown(() {
    Get.reset();
  });

  testWidgets(
    'SplashScreen bottom texts do not overlap with bottom SafeArea inset',
    (tester) async {
      final service = _StubAppInfoService();
      addTearDown(service.dispose);

      Get.put(
        AppInfoController(
          service: service,
          buildNumberProvider: () async => 15,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.resolve(
            const ThemeConfig(themeId: 'sacred_radiance_light', amoled: false),
          ),
          home: const MediaQuery(
            data: MediaQueryData(
              size: Size(390, 844),
              padding: EdgeInsets.only(top: 47, bottom: 34),
              textScaler: TextScaler.linear(1.3),
            ),
            child: SplashScreen(),
          ),
        ),
      );

      // Advance past the 1.5 s fade animation and 4 s splash delay.
      await tester.pump(const Duration(seconds: 5));

      final stillnessFinder = find.text('FINDING STILLNESS');
      final craftedFinder = find.text('Crafted for Mindfulness');

      expect(stillnessFinder, findsOneWidget);
      expect(craftedFinder, findsOneWidget);

      final stillnessRect = tester.getRect(stillnessFinder);
      final craftedRect = tester.getRect(craftedFinder);

      expect(
        stillnessRect.bottom,
        lessThanOrEqualTo(craftedRect.top),
        reason:
            'FINDING STILLNESS ($stillnessRect) must sit above Crafted for Mindfulness ($craftedRect)',
      );
      expect(tester.takeException(), isNull);
    },
  );
}
