import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/language_controller.dart';
import 'package:nitnem/controllers/notification_settings_controller.dart';
import 'package:nitnem/screens/home_screen.dart';
import 'package:nitnem/services/notification_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingNotificationService extends NotificationService {
  _RecordingNotificationService()
      : super(configureAudioSession: false, setupFcm: false);

  final List<String> log = [];
  Completer<void>? gate;

  @override
  Future<NotificationService> init() async => this;

  @override
  Future<void> ensureInitialized() async {}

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
  Future<void> subscribeToTopic(String topic) async {
    log.add('sub:$topic');
    if (gate != null && !gate!.isCompleted) {
      await gate!.future;
    }
  }

  @override
  Future<void> unsubscribeFromTopic(String topic) async {
    log.add('unsub:$topic');
    if (gate != null && !gate!.isCompleted) {
      await gate!.future;
    }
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
    LanguageController.applyLocale = Get.updateLocale;
    Get.reset();
  });

  group('resolveCalendarTopics', () {
    test('debug/profile builds only ever use calendar_test', () {
      for (final lang in ['en', 'pa', 'hi']) {
        final onPlan = resolveCalendarTopics(
          languageCode: lang,
          enabled: true,
          isRelease: false,
        );
        expect(onPlan.subscribe, ['calendar_test']);
        expect(onPlan.unsubscribe, isEmpty);

        final offPlan = resolveCalendarTopics(
          languageCode: lang,
          enabled: false,
          isRelease: false,
        );
        expect(offPlan.subscribe, isEmpty);
        expect(offPlan.unsubscribe, ['calendar_test']);
      }
    });

    test('release builds subscribe to calendar_pa or calendar_en and never calendar_test', () {
      final paOn = resolveCalendarTopics(
        languageCode: 'pa',
        enabled: true,
        isRelease: true,
      );
      expect(paOn.subscribe, ['calendar_pa']);
      expect(paOn.unsubscribe, ['calendar_en']);

      final enOn = resolveCalendarTopics(
        languageCode: 'en',
        enabled: true,
        isRelease: true,
      );
      expect(enOn.subscribe, ['calendar_en']);
      expect(enOn.unsubscribe, ['calendar_pa']);

      final hiOn = resolveCalendarTopics(
        languageCode: 'hi',
        enabled: true,
        isRelease: true,
      );
      expect(hiOn.subscribe, ['calendar_en']);
      expect(hiOn.unsubscribe, ['calendar_pa']);

      for (final lang in ['en', 'pa', 'hi']) {
        final offPlan = resolveCalendarTopics(
          languageCode: lang,
          enabled: false,
          isRelease: true,
        );
        expect(offPlan.subscribe, isEmpty);
        expect(offPlan.unsubscribe, containsAll(['calendar_pa', 'calendar_en']));
        expect(offPlan.unsubscribe, isNot(contains('calendar_test')));
      }
    });
  });

  group('Calendar topic serialization on rapid language/switch changes', () {
    test('calendarEnabled defaults to true and persists under notif_calendar_enabled', () async {
      final svc = _RecordingNotificationService();
      final ctrl = NotificationSettingsController(
        notificationService: svc,
        isReleaseMode: true,
        languageCodeProvider: () => 'pa',
      );
      await ctrl.init(syncRemote: false);

      expect(ctrl.calendarEnabled.value, isTrue);
      await ctrl.setCalendarEnabled(false);
      expect(SharedPrefsService.getBool('notif_calendar_enabled'), isFalse);
      expect(svc.log, ['unsub:calendar_pa', 'unsub:calendar_en']);

      svc.log.clear();
      await ctrl.setCalendarEnabled(true);
      expect(SharedPrefsService.getBool('notif_calendar_enabled'), isTrue);
      expect(svc.log, ['unsub:calendar_en', 'sub:calendar_pa']);
    });

    test('language change during in-flight update settles on latest state and touches only calendar topics', () async {
      LanguageController.applyLocale = (_) async {};
      final langCtrl = Get.put(LanguageController());
      langCtrl.currentLang.value = 'en';

      final svc = _RecordingNotificationService();
      final ctrl = NotificationSettingsController(
        notificationService: svc,
        isReleaseMode: true,
        languageCodeProvider: () => langCtrl.currentLang.value,
      );
      await ctrl.init(syncRemote: false);

      // Pause first unsubscribe so subsequent language changes overlap it.
      svc.gate = Completer<void>();

      final first = ctrl.setCalendarEnabled(true);
      await Future<void>.delayed(Duration.zero);

      // Rapid language changes while first update is in flight: en -> pa -> en -> pa
      langCtrl.setLanguage('pa');
      langCtrl.setLanguage('en');
      langCtrl.setLanguage('pa');

      // Release gate and wait for serialized chain to finish.
      final gate = svc.gate!;
      svc.gate = null;
      gate.complete();

      await first;
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // Final two topic calls must leave user on calendar_pa only.
      expect(svc.log.sublist(svc.log.length - 2), [
        'unsub:calendar_en',
        'sub:calendar_pa',
      ]);
      // Existing non-calendar topics must not have been touched on language change.
      expect(
        svc.log.where((entry) =>
            entry.contains('hukamnama') ||
            entry.contains('announcement') ||
            entry.contains('live_kirtan')),
        isEmpty,
      );
    });
  });

  group('resolveNotificationTapTarget & resolveForegroundPayload', () {
    test('routes FCM data taps correctly', () {
      expect(
        resolveNotificationTapTarget(data: {'type': 'calendar'}),
        NotificationTapTarget.calendar,
      );
      expect(
        resolveNotificationTapTarget(data: {'type': 'hukamnama'}),
        NotificationTapTarget.hukamnama,
      );
      expect(
        resolveNotificationTapTarget(data: {'type': 'announcement'}),
        NotificationTapTarget.hukamnama,
      );
      expect(
        resolveNotificationTapTarget(data: {}),
        NotificationTapTarget.hukamnama,
      );
    });

    test('routes foreground local notification payloads correctly', () {
      expect(
        resolveNotificationTapTarget(payload: 'calendar'),
        NotificationTapTarget.calendar,
      );
      expect(
        resolveNotificationTapTarget(payload: 'hukamnama'),
        NotificationTapTarget.hukamnama,
      );
      expect(
        resolveNotificationTapTarget(payload: null),
        NotificationTapTarget.none,
      );
      expect(
        resolveNotificationTapTarget(payload: 'other'),
        NotificationTapTarget.none,
      );
    });

    test('maps foreground FCM payloads without changing untyped messages', () {
      expect(resolveForegroundPayload({'type': 'calendar'}), 'calendar');
      expect(resolveForegroundPayload({'type': 'hukamnama'}), 'hukamnama');
      expect(resolveForegroundPayload({'type': 'announcement'}), isNull);
      expect(resolveForegroundPayload({}), isNull);
    });
  });

  group('resolveColdStartAction & awaitInitialMessageOnce', () {
    test('routes only calendar initial message ahead of startup sequence', () {
      expect(resolveColdStartAction(null), ColdStartAction.normal);
      expect(
        resolveColdStartAction(const RemoteMessage(data: {'type': 'calendar'})),
        ColdStartAction.openCalendarFirst,
      );
      expect(
        resolveColdStartAction(const RemoteMessage(data: {'type': 'hukamnama'})),
        ColdStartAction.normal,
      );
      expect(
        resolveColdStartAction(const RemoteMessage(data: {})),
        ColdStartAction.normal,
      );
    });

    test('returns null on error without throwing', () async {
      final result = await awaitInitialMessageOnce(
        Future<RemoteMessage?>.error(StateError('fcm unavailable')),
      );
      expect(result, isNull);
    });

    test('times out without blocking and still forwards late message', () async {
      final pending = Completer<RemoteMessage?>();
      RemoteMessage? lateReceived;

      final result = await awaitInitialMessageOnce(
        pending.future,
        timeout: const Duration(milliseconds: 20),
        onLateMessage: (msg) => lateReceived = msg,
      );

      expect(result, isNull);
      expect(lateReceived, isNull);

      pending.complete(const RemoteMessage(data: {'type': 'calendar'}));
      await Future<void>.delayed(Duration.zero);

      expect(lateReceived?.data['type'], 'calendar');
    });
  });
}
