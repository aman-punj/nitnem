import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/font_size_controller.dart';
import 'package:nitnem/controllers/notification_settings_controller.dart';
import 'package:nitnem/core/design_system/models/theme_config.dart';
import 'package:nitnem/core/design_system/theme/app_theme.dart';
import 'package:nitnem/screens/notifications_settings_screen.dart';
import 'package:nitnem/services/notification_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeNotificationService extends NotificationService {
  _FakeNotificationService()
      : super(configureAudioSession: false, setupFcm: false);

  @override
  Future<NotificationService> init() async => this;

  @override
  Future<void> ensureInitialized() async {}

  @override
  Future<bool> areNotificationsEnabled() async => true;

  @override
  Future<bool> canScheduleExact() async => true;

  @override
  Future<bool> isNotificationPermissionPermanentlyDenied() async => false;

  @override
  Future<void> scheduleDailyNotification({
    required int id,
    required String title,
    required String body,
    required int hour,
    required int minute,
  }) async {}

  @override
  Future<void> cancelNotification(int id) async {}

  @override
  Future<void> subscribeToTopic(String topic) async {}

  @override
  Future<void> unsubscribeFromTopic(String topic) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    Get.testMode = true;
    Get.reset();
    SharedPreferences.setMockInitialValues({});
    await SharedPrefsService.resetForTest();
    Get.put<FontSizeController>(FontSizeController(), permanent: true);
    final svc = Get.put<NotificationService>(
      _FakeNotificationService(),
      permanent: true,
    );
    final ctrl = Get.put<NotificationSettingsController>(
      NotificationSettingsController(notificationService: svc),
      permanent: true,
    );
    ctrl.morningTime.value = const TimeOfDay(hour: 10, minute: 30);
    ctrl.morningEnabled.value = true;
    ctrl.eveningTime.value = const TimeOfDay(hour: 18, minute: 45);
    ctrl.eveningEnabled.value = true;
  });

  tearDown(() {
    Get.reset();
  });

  testWidgets(
    'NotificationsSettingsScreen does not overflow on narrow viewport or large text scale',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.resolve(
            const ThemeConfig(themeId: 'sacred_radiance_light', amoled: false),
          ),
          home: const MediaQuery(
            data: MediaQueryData(
              size: Size(320, 800),
              textScaler: TextScaler.linear(1.35),
            ),
            child: NotificationsSettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.textContaining('Every day at 10:30 AM'), findsOneWidget);
      expect(find.textContaining('Every day at 6:45 PM'), findsOneWidget);
      expect(find.byIcon(Icons.edit_rounded), findsNWidgets(2));
    },
  );

  testWidgets(
    'Daily prayer time and edit icon fit on one line at Large font scale on 390px phone',
    (tester) async {
      Get.find<FontSizeController>().setFontSizeStep(2);
      final ctrl = Get.find<NotificationSettingsController>();
      ctrl.morningTime.value = const TimeOfDay(hour: 6, minute: 0);
      ctrl.eveningTime.value = const TimeOfDay(hour: 18, minute: 30);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.resolve(
            const ThemeConfig(themeId: 'sacred_radiance_dark', amoled: false),
          ),
          home: const MediaQuery(
            data: MediaQueryData(size: Size(390, 844)),
            child: NotificationsSettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      final morningRect =
          tester.getRect(find.textContaining('Every day at 6:00 AM'));
      final editIconRect = tester.getRect(find.byIcon(Icons.edit_rounded).first);

      // Single-line text height at 14 * 1.2 * 1.5 = 25.2px (two lines would be ~50px)
      expect(morningRect.height, lessThan(36));
      expect(editIconRect.center.dy, closeTo(morningRect.center.dy, 6));
    },
  );

  testWidgets(
    'Switches expose their tile title as screen-reader label without duplicating it',
    (tester) async {
      final ctrl = Get.find<NotificationSettingsController>();
      ctrl.customReminders.value = const [
        CustomReminder(id: 101, title: 'Sukhmani Sahib', hour: 9, minute: 0),
      ];
      final handle = tester.ensureSemantics();

      tester.view.physicalSize = const Size(800, 3200);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.resolve(
            const ThemeConfig(themeId: 'sacred_radiance_light', amoled: false),
          ),
          home: const NotificationsSettingsScreen(),
        ),
      );
      await tester.pumpAndSettle();

      const expectedLabels = [
        'Japji Sahib',
        'Rehras Sahib',
        'Daily Hukamnama',
        'Announcements',
        'YouTube Live',
        'Gurpurab reminders',
        'Sukhmani Sahib',
      ];
      final switches = find.byType(Switch);
      expect(switches, findsNWidgets(expectedLabels.length));
      for (var i = 0; i < expectedLabels.length; i++) {
        final node = tester.getSemantics(switches.at(i));
        expect(node.label, expectedLabels[i]);
      }

      handle.dispose();
    },
  );
}
