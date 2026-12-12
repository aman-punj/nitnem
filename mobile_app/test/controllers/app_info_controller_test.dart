import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nitnem/controllers/app_info_controller.dart';
import 'package:nitnem/models/app_config_model.dart';
import 'package:nitnem/models/developer_support_model.dart';
import 'package:nitnem/models/feature_flags_model.dart';
import 'package:nitnem/services/app_info_service.dart';

class _FakeAppInfoService implements AppInfoService {
  final StreamController<AppConfig?> streamController =
      StreamController<AppConfig?>.broadcast();
  AppConfig? initialConfig;

  @override
  Future<AppConfig?> fetchAppInfo() async => initialConfig;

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

AppConfig _makeConfig({
  int latest = 12,
  int? minorUpdate,
  int? forceUpdate,
  bool maintenanceEnabled = false,
  UpdateMessage? minorMessage,
  UpdateMessage? maintenanceMessage,
}) {
  return AppConfig(
    versions: Versions(
      latest: latest,
      minorUpdate: minorUpdate,
      forceUpdate: forceUpdate,
    ),
    messages: Messages(
      minorUpdate: minorMessage,
      maintenance: maintenanceMessage,
    ),
    maintenance: Maintenance(enabled: maintenanceEnabled),
    storeUrl: const StoreUrl(
      android: 'https://play.google.com/store/apps/details?id=com.banisagar.app',
      ios: '',
    ),
    features: const Features(hukamnamaEnabled: true, kofiEnabled: false),
  );
}

void main() {
  group('AppConfig.fromMap', () {
    test('parses int, double, and string version numbers safely', () {
      final config = AppConfig.fromMap({
        'versions': {
          'latest': 15.0,
          'minorUpdate': '14',
          'forceUpdate': 10,
        },
        'maintenance': {'enabled': true},
      });

      expect(config.versions.latest, 15);
      expect(config.versions.minorUpdate, 14);
      expect(config.versions.forceUpdate, 10);
      expect(config.maintenance.enabled, isTrue);
    });
  });

  group('AppInfoController', () {
    late _FakeAppInfoService service;
    late AppInfoController controller;

    setUp(() {
      service = _FakeAppInfoService();
      controller = AppInfoController(
        service: service,
        buildNumberProvider: () async => 11,
      );
      controller.onInit();
    });

    tearDown(() {
      controller.onClose();
      service.dispose();
    });

    test('detects minor update when local build is below minorUpdate', () async {
      service.initialConfig = _makeConfig(minorUpdate: 12);
      await controller.loadAppInfo();

      expect(await controller.shouldRecommendUpdate(), isTrue);
      expect(controller.isMinorUpdateAvailable.value, isTrue);
      expect(controller.isForceUpdateRequired.value, isFalse);
      expect(controller.isUnderMaintenance, isFalse);
    });

    test('does not recommend minor update when local build matches or exceeds',
        () async {
      service.initialConfig = _makeConfig(minorUpdate: 11);
      await controller.loadAppInfo();

      expect(await controller.shouldRecommendUpdate(), isFalse);
      expect(controller.isMinorUpdateAvailable.value, isFalse);
    });

    test('suppresses minor update when forceUpdate or maintenance is active',
        () async {
      service.initialConfig = _makeConfig(
        minorUpdate: 13,
        forceUpdate: 12,
      );
      await controller.loadAppInfo();
      expect(await controller.shouldForceUpdate(), isTrue);
      expect(await controller.shouldRecommendUpdate(), isFalse);

      service.streamController.add(_makeConfig(
        minorUpdate: 13,
        maintenanceEnabled: true,
      ));
      await pumpEventQueue();

      expect(controller.isUnderMaintenance, isTrue);
      expect(await controller.shouldRecommendUpdate(), isFalse);
    });

    test('reacts to real-time maintenance mode toggles and keeps state on error',
        () async {
      service.initialConfig = _makeConfig(maintenanceEnabled: false);
      await controller.loadAppInfo();
      expect(controller.isUnderMaintenance, isFalse);

      // Admin turns maintenance ON in Firestore
      service.streamController.add(_makeConfig(
        maintenanceEnabled: true,
        maintenanceMessage: const UpdateMessage(
          title: 'Scheduled Maintenance',
          body: 'Back soon.',
          primaryButton: 'Close',
        ),
      ));
      await pumpEventQueue();
      expect(controller.isUnderMaintenance, isTrue);
      expect(
        controller.appConfig.value?.messages.maintenance?.title,
        'Scheduled Maintenance',
      );

      // Transient stream error should not clear active config
      service.streamController.addError(Exception('transient network error'));
      await pumpEventQueue();
      expect(controller.isUnderMaintenance, isTrue);

      // Admin turns maintenance OFF in Firestore
      service.streamController.add(_makeConfig(maintenanceEnabled: false));
      await pumpEventQueue();
      expect(controller.isUnderMaintenance, isFalse);
    });
  });
}
