import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/app_info_controller.dart';
import 'package:nitnem/controllers/font_size_controller.dart';
import 'package:nitnem/core/design_system/models/theme_config.dart';
import 'package:nitnem/core/design_system/theme/app_theme.dart';
import 'package:nitnem/core/design_system/widgets/operational_status_overlay.dart';
import 'package:nitnem/core/design_system/widgets/sacred_update_sheet.dart';
import 'package:nitnem/models/app_config_model.dart';
import 'package:nitnem/models/developer_support_model.dart';
import 'package:nitnem/models/feature_flags_model.dart';
import 'package:nitnem/services/app_info_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StreamAppInfoService implements AppInfoService {
  final StreamController<AppConfig?> streamController =
      StreamController<AppConfig?>.broadcast();

  @override
  Future<AppConfig?> fetchAppInfo() async => null;

  @override
  Stream<AppConfig?> watchAppInfo() => streamController.stream;

  @override
  Future<DeveloperSupport?> fetchDeveloperSupport() async => null;

  @override
  Future<FeatureFlags?> fetchFeatureFlags() async => null;

  @override
  Future<Menu?> fetchMenuSettings() async => null;

  void dispose() {
    streamController.close();
  }
}

AppConfig _config({
  bool maintenanceEnabled = false,
  int? forceUpdate,
  UpdateMessage? maintenanceMsg,
  UpdateMessage? forceUpdateMsg,
}) {
  return AppConfig(
    versions: Versions(latest: 15, forceUpdate: forceUpdate),
    messages: Messages(
      maintenance: maintenanceMsg,
      forceUpdate: forceUpdateMsg,
    ),
    maintenance: Maintenance(enabled: maintenanceEnabled),
    storeUrl: const StoreUrl(android: 'https://example.com/app', ios: ''),
    features: const Features(hukamnamaEnabled: true, kofiEnabled: false),
  );
}

void main() {
  setUp(() async {
    Get.testMode = true;
    SharedPreferences.setMockInitialValues({});
    await SharedPrefsService.resetForTest();
    Get.put(FontSizeController());
  });

  tearDown(() {
    Get.reset();
  });

  testWidgets(
    'OperationalStatusOverlay shows and dismisses maintenance mode in real time',
    (tester) async {
      final service = _StreamAppInfoService();
      addTearDown(service.dispose);

      final controller = Get.put(
        AppInfoController(
          service: service,
          buildNumberProvider: () async => 11,
        ),
      );

      var taps = 0;

      await tester.pumpWidget(
        GetMaterialApp(
          theme: AppTheme.resolve(
            const ThemeConfig(themeId: 'sacred_radiance_light', amoled: false),
          ),
          builder: (context, child) {
            return Stack(
              children: [
                if (child != null) child,
                const OperationalStatusOverlay(),
              ],
            );
          },
          home: Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => taps++,
                child: const Text('Underlying Action'),
              ),
            ),
          ),
        ),
      );

      // Initially no maintenance overlay
      expect(find.text('Maintenance Mode'), findsNothing);
      await tester.tap(find.text('Underlying Action'));
      expect(taps, 1);

      // Real-time Firestore update turns maintenance ON
      service.streamController.add(
        _config(
          maintenanceEnabled: true,
          maintenanceMsg: const UpdateMessage(
            title: 'System Maintenance',
            body: 'We are upgrading servers.',
            primaryButton: 'Close App',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('System Maintenance'), findsOneWidget);
      expect(find.text('We are upgrading servers.'), findsOneWidget);
      expect(find.text('Close App'), findsOneWidget);

      // Underlying button is blocked by modal barrier
      await tester.tap(find.text('Underlying Action'), warnIfMissed: false);
      expect(taps, 1);

      // Real-time Firestore update turns maintenance OFF
      service.streamController.add(_config(maintenanceEnabled: false));
      await tester.pumpAndSettle();

      expect(find.text('System Maintenance'), findsNothing);
      await tester.tap(find.text('Underlying Action'));
      expect(taps, 2);

      // Silence unused variable lint
      expect(controller.isUnderMaintenance, isFalse);
    },
  );

  testWidgets(
    'OperationalStatusOverlay shows force update when build is below forceUpdate',
    (tester) async {
      final service = _StreamAppInfoService();
      addTearDown(service.dispose);

      Get.put(
        AppInfoController(
          service: service,
          buildNumberProvider: () async => 11,
        ),
      );

      await tester.pumpWidget(
        GetMaterialApp(
          theme: AppTheme.resolve(
            const ThemeConfig(themeId: 'sacred_radiance_light', amoled: false),
          ),
          builder: (context, child) {
            return Stack(
              children: [
                if (child != null) child,
                const OperationalStatusOverlay(),
              ],
            );
          },
          home: const Scaffold(body: SizedBox.shrink()),
        ),
      );

      service.streamController.add(
        _config(
          forceUpdate: 12,
          forceUpdateMsg: const UpdateMessage(
            title: 'Required Update',
            body: 'Please update to continue.',
            primaryButton: 'Update Now',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Required Update'), findsOneWidget);
      expect(find.text('Please update to continue.'), findsOneWidget);
      expect(find.text('Update Now'), findsOneWidget);
    },
  );

  testWidgets(
    'SacredUpdateSheet stays visible until user dismisses with secondary button',
    (tester) async {
      await tester.pumpWidget(
        GetMaterialApp(
          theme: AppTheme.resolve(
            const ThemeConfig(themeId: 'sacred_radiance_light', amoled: false),
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    showModalBottomSheet<void>(
                      context: context,
                      backgroundColor: Colors.transparent,
                      isScrollControlled: true,
                      builder: (_) => const SacredUpdateSheet(
                        title: 'Update Available',
                        body: 'New improvements and fixes are available.',
                        primaryButtonText: 'Update',
                        secondaryButtonText: 'Skip for now',
                        storeUrl: 'https://example.com/app',
                        dismissOnPrimary: true,
                      ),
                    );
                  },
                  child: const Text('Open Sheet'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      expect(find.text('Update Available'), findsOneWidget);
      expect(find.text('Update'), findsOneWidget);
      expect(find.text('Skip for now'), findsOneWidget);

      // Sheet remains visible after additional frames
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('Update Available'), findsOneWidget);

      await tester.tap(find.text('Skip for now'));
      await tester.pumpAndSettle();
      expect(find.text('Update Available'), findsNothing);
    },
  );
}
