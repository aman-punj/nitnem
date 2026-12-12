import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
// ignore: depend_on_referenced_packages
import 'package:flutter_local_notifications_platform_interface/flutter_local_notifications_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/notification_settings_controller.dart';
import 'package:nitnem/services/notification_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class _ScheduledCall {
  _ScheduledCall({
    required this.id,
    required this.title,
    required this.body,
    required this.scheduledDate,
    required this.scheduleMode,
  });

  final int id;
  final String? title;
  final String? body;
  final tz.TZDateTime scheduledDate;
  final AndroidScheduleMode scheduleMode;
}

class _FakeAndroidFlutterLocalNotificationsPlugin extends Fake
    implements AndroidFlutterLocalNotificationsPlugin {
  bool notificationsEnabled = true;
  bool exactAlarmsAllowed = true;
  final List<AndroidNotificationChannel> createdChannels = [];

  @override
  Future<void> createNotificationChannel(
    AndroidNotificationChannel notificationChannel,
  ) async {
    createdChannels.add(notificationChannel);
  }

  @override
  Future<bool?> areNotificationsEnabled() async => notificationsEnabled;

  @override
  Future<bool?> canScheduleExactNotifications() async => exactAlarmsAllowed;

  @override
  Future<bool?> requestNotificationsPermission() async => notificationsEnabled;

  @override
  Future<bool?> requestExactAlarmsPermission() async => exactAlarmsAllowed;
}

class _FakeFlutterLocalNotificationsPlugin extends Fake
    implements FlutterLocalNotificationsPlugin {
  _FakeFlutterLocalNotificationsPlugin(this.androidImpl);

  final _FakeAndroidFlutterLocalNotificationsPlugin androidImpl;
  bool initialized = false;
  bool throwExactNotPermittedOnce = false;
  int? throwOnId;

  final List<_ScheduledCall> scheduledCalls = [];
  final List<int> cancelledIds = [];
  final List<int> shownIds = [];

  @override
  Future<bool?> initialize(
    InitializationSettings initializationSettings, {
    DidReceiveNotificationResponseCallback? onDidReceiveNotificationResponse,
    DidReceiveBackgroundNotificationResponseCallback?
        onDidReceiveBackgroundNotificationResponse,
  }) async {
    initialized = true;
    return true;
  }

  @override
  T? resolvePlatformSpecificImplementation<
      T extends FlutterLocalNotificationsPlatform>() {
    if (T == AndroidFlutterLocalNotificationsPlugin) {
      return androidImpl as T;
    }
    return null;
  }

  @override
  Future<void> cancel(int id, {String? tag}) async {
    cancelledIds.add(id);
  }

  @override
  Future<void> zonedSchedule(
    int id,
    String? title,
    String? body,
    tz.TZDateTime scheduledDate,
    NotificationDetails notificationDetails, {
    required UILocalNotificationDateInterpretation
        uiLocalNotificationDateInterpretation,
    AndroidScheduleMode? androidScheduleMode,
    DateTimeComponents? matchDateTimeComponents,
    String? payload,
  }) async {
    if (throwOnId == id) {
      throw StateError('Simulated schedule failure for id=$id');
    }
    if (throwExactNotPermittedOnce &&
        androidScheduleMode == AndroidScheduleMode.exactAllowWhileIdle) {
      throwExactNotPermittedOnce = false;
      throw PlatformException(code: 'exact_alarms_not_permitted');
    }
    scheduledCalls.add(_ScheduledCall(
      id: id,
      title: title,
      body: body,
      scheduledDate: scheduledDate,
      scheduleMode: androidScheduleMode ?? AndroidScheduleMode.exact,
    ));
  }

  @override
  Future<void> show(
    int id,
    String? title,
    String? body,
    NotificationDetails? notificationDetails, {
    String? payload,
  }) async {
    shownIds.add(id);
  }

  @override
  Future<List<PendingNotificationRequest>> pendingNotificationRequests() async {
    return scheduledCalls
        .map((c) => PendingNotificationRequest(c.id, c.title, c.body, null))
        .toList();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    Get.testMode = true;
    Get.reset();
    SharedPreferences.setMockInitialValues({});
    await SharedPrefsService.resetForTest();
  });

  tearDown(() {
    Get.reset();
  });

  group('NotificationService timezone & time math', () {
    setUp(() {
      tz.initializeTimeZones();
    });

    test('resolveTimezoneLocation maps legacy aliases and handles unknown names', () {
      expect(
        NotificationService.resolveTimezoneLocation('Asia/Calcutta').name,
        equals('Asia/Kolkata'),
      );
      expect(
        NotificationService.resolveTimezoneLocation('Europe/Kiev').name,
        equals('Europe/Kyiv'),
      );

      final offsetMatch = NotificationService.resolveTimezoneLocation(
        'Invalid/Zone',
        fallbackOffset: const Duration(hours: 5, minutes: 30),
      );
      expect(
        offsetMatch.currentTimeZone.offset,
        equals(const Duration(hours: 5, minutes: 30).inMilliseconds),
      );

      final utcFallback = NotificationService.resolveTimezoneLocation(
        'Invalid/Zone',
        fallbackOffset: const Duration(hours: 23),
      );
      expect(utcFallback.name, equals('UTC'));
    });

    test('nextInstanceOfTime keeps future time today and rolls past/equal time to tomorrow', () {
      final kolkata = tz.getLocation('Asia/Kolkata');
      final now = tz.TZDateTime(kolkata, 2026, 12, 13, 10, 30, 15);

      final laterToday = NotificationService.nextInstanceOfTime(
        18,
        45,
        location: kolkata,
        now: now,
      );
      expect(laterToday, equals(tz.TZDateTime(kolkata, 2026, 12, 13, 18, 45)));

      final earlierToday = NotificationService.nextInstanceOfTime(
        6,
        0,
        location: kolkata,
        now: now,
      );
      expect(earlierToday, equals(tz.TZDateTime(kolkata, 2026, 12, 14, 6, 0)));

      final exactMinute = NotificationService.nextInstanceOfTime(
        10,
        30,
        location: kolkata,
        now: tz.TZDateTime(kolkata, 2026, 12, 13, 10, 30, 0),
      );
      expect(exactMinute, equals(tz.TZDateTime(kolkata, 2026, 12, 14, 10, 30)));
    });
  });

  group('NotificationService scheduling', () {
    late _FakeAndroidFlutterLocalNotificationsPlugin androidPlugin;
    late _FakeFlutterLocalNotificationsPlugin fakePlugin;
    late NotificationService service;

    setUp(() {
      androidPlugin = _FakeAndroidFlutterLocalNotificationsPlugin();
      fakePlugin = _FakeFlutterLocalNotificationsPlugin(androidPlugin);
      service = NotificationService(
        plugin: fakePlugin,
        getLocalTimezone: () async => 'Asia/Calcutta',
        configureAudioSession: false,
        setupFcm: false,
      );
    });

    test('init initializes plugin, resolves tz alias, and creates notification channel', () async {
      await service.init();

      expect(fakePlugin.initialized, isTrue);
      expect(tz.local.name, equals('Asia/Kolkata'));
      expect(androidPlugin.createdChannels.map((c) => c.id), contains('nitnem_daily'));
    });

    test('scheduleDailyNotification uses exact mode when allowed and lazily initializes', () async {
      androidPlugin.exactAlarmsAllowed = true;

      await service.scheduleDailyNotification(
        id: 0,
        title: 'Morning Nitnem',
        body: 'Time for Nitnem',
        hour: 6,
        minute: 0,
      );

      expect(fakePlugin.initialized, isTrue);
      expect(fakePlugin.cancelledIds, equals([0]));
      expect(fakePlugin.scheduledCalls.length, equals(1));
      expect(
        fakePlugin.scheduledCalls.single.scheduleMode,
        equals(AndroidScheduleMode.exactAllowWhileIdle),
      );
    });

    test('scheduleDailyNotification falls back to inexact when exact_alarms_not_permitted is thrown', () async {
      androidPlugin.exactAlarmsAllowed = true;
      fakePlugin.throwExactNotPermittedOnce = true;

      await service.scheduleDailyNotification(
        id: 1,
        title: 'Evening Nitnem',
        body: 'Time for Rehras',
        hour: 18,
        minute: 30,
      );

      expect(fakePlugin.scheduledCalls.length, equals(1));
      expect(
        fakePlugin.scheduledCalls.single.scheduleMode,
        equals(AndroidScheduleMode.inexactAllowWhileIdle),
      );
    });
  });

  group('NotificationSettingsController', () {
    late _FakeAndroidFlutterLocalNotificationsPlugin androidPlugin;
    late _FakeFlutterLocalNotificationsPlugin fakePlugin;
    late NotificationService service;
    late NotificationSettingsController controller;

    setUp(() async {
      androidPlugin = _FakeAndroidFlutterLocalNotificationsPlugin();
      fakePlugin = _FakeFlutterLocalNotificationsPlugin(androidPlugin);
      service = NotificationService(
        plugin: fakePlugin,
        getLocalTimezone: () async => 'Asia/Kolkata',
        configureAudioSession: false,
        setupFcm: false,
      );
      await service.init();
      controller = NotificationSettingsController(notificationService: service);
    });

    test('init schedules morning, evening, and enabled custom reminders offline', () async {
      SharedPreferences.setMockInitialValues({
        'notif_morning_enabled': true,
        'notif_evening_enabled': false,
        'notif_custom_reminders':
            '[{"id":105,"title":"Sukhmani Sahib","hour":8,"minute":15,"enabled":true},'
            '{"id":106,"title":"Paused","hour":12,"minute":0,"enabled":false}]',
      });
      await SharedPrefsService.resetForTest();

      await controller.init(syncRemote: false);

      expect(fakePlugin.scheduledCalls.map((c) => c.id), equals([0, 105]));
      expect(fakePlugin.cancelledIds, containsAll([1, 106]));
    });

    test('addCustomReminder avoids ID collision and toggle/delete update schedules', () async {
      SharedPreferences.setMockInitialValues({
        'notif_custom_id_counter': 100,
        'notif_custom_reminders':
            '[{"id":105,"title":"Existing","hour":7,"minute":0,"enabled":true}]',
      });
      await SharedPrefsService.resetForTest();
      await controller.init(syncRemote: false);
      fakePlugin.scheduledCalls.clear();
      fakePlugin.cancelledIds.clear();

      await controller.addCustomReminder(
        'Ardas',
        const TimeOfDay(hour: 20, minute: 0),
      );

      expect(controller.customReminders.length, equals(2));
      final added = controller.customReminders.last;
      expect(added.id, equals(106));
      expect(fakePlugin.scheduledCalls.single.id, equals(106));

      await controller.toggleCustomReminder(106);
      expect(controller.customReminders.last.enabled, isFalse);
      expect(fakePlugin.cancelledIds, contains(106));

      await controller.deleteCustomReminder(106);
      expect(controller.customReminders.length, equals(1));
    });

    test('rescheduleAll isolates per-item failures so remaining reminders still schedule', () async {
      SharedPreferences.setMockInitialValues({
        'notif_morning_enabled': true,
        'notif_evening_enabled': true,
        'notif_custom_reminders':
            '[{"id":101,"title":"Kirtan","hour":9,"minute":0,"enabled":true}]',
      });
      await SharedPrefsService.resetForTest();
      await controller.init(syncRemote: false);
      fakePlugin.scheduledCalls.clear();
      fakePlugin.throwOnId = 0;

      await controller.rescheduleAll();

      expect(fakePlugin.scheduledCalls.map((c) => c.id), equals([1, 101]));
    });
  });
}
