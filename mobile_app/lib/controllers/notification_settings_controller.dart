import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/language_controller.dart';
import 'package:nitnem/services/analytics_service.dart';
import 'package:nitnem/services/localization_service.dart';
import 'package:nitnem/services/notification_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';

class CustomReminder {
  final int id;       // unique; used as the notification ID (100-based)
  final String title;
  final int hour;
  final int minute;
  final bool enabled;

  const CustomReminder({
    required this.id,
    required this.title,
    required this.hour,
    required this.minute,
    this.enabled = true,
  });

  TimeOfDay get time => TimeOfDay(hour: hour, minute: minute);

  CustomReminder copyWith({String? title, int? hour, int? minute, bool? enabled}) =>
      CustomReminder(
        id: id,
        title: title ?? this.title,
        hour: hour ?? this.hour,
        minute: minute ?? this.minute,
        enabled: enabled ?? this.enabled,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'hour': hour,
        'minute': minute,
        'enabled': enabled,
      };

  factory CustomReminder.fromJson(Map<String, dynamic> j) => CustomReminder(
        id: j['id'] as int,
        title: j['title'] as String,
        hour: j['hour'] as int,
        minute: j['minute'] as int,
        enabled: j['enabled'] as bool? ?? true,
      );
}

const String calendarTopicTest = 'calendar_test';
const String calendarTopicPa = 'calendar_pa';
const String calendarTopicEn = 'calendar_en';

class CalendarTopicPlan {
  const CalendarTopicPlan({
    required this.subscribe,
    required this.unsubscribe,
  });

  final List<String> subscribe;
  final List<String> unsubscribe;
}

/// Pure decision for which calendar FCM topics a build should hold.
///
/// - Debug/profile builds (`!isRelease`) only ever touch `calendar_test`.
/// - Release builds only ever touch `calendar_pa` and `calendar_en`.
CalendarTopicPlan resolveCalendarTopics({
  required String languageCode,
  required bool enabled,
  required bool isRelease,
}) {
  if (!isRelease) {
    return enabled
        ? const CalendarTopicPlan(
            subscribe: [calendarTopicTest],
            unsubscribe: [],
          )
        : const CalendarTopicPlan(
            subscribe: [],
            unsubscribe: [calendarTopicTest],
          );
  }

  if (!enabled) {
    return const CalendarTopicPlan(
      subscribe: [],
      unsubscribe: [calendarTopicPa, calendarTopicEn],
    );
  }

  return languageCode == 'pa'
      ? const CalendarTopicPlan(
          subscribe: [calendarTopicPa],
          unsubscribe: [calendarTopicEn],
        )
      : const CalendarTopicPlan(
          subscribe: [calendarTopicEn],
          unsubscribe: [calendarTopicPa],
        );
}

class NotificationSettingsController extends GetxService {
  NotificationSettingsController({
    NotificationService? notificationService,
    FirebaseFirestore? firestore,
    AnalyticsService? analyticsService,
    bool isReleaseMode = kReleaseMode,
    String Function()? languageCodeProvider,
  })  : _svcOverride = notificationService,
        _firestoreOverride = firestore,
        _analyticsOverride = analyticsService,
        _isReleaseMode = isReleaseMode,
        _languageCodeProvider =
            languageCodeProvider ?? (() => LocalizationService.languageCode);

  final NotificationService? _svcOverride;
  final FirebaseFirestore? _firestoreOverride;
  final AnalyticsService? _analyticsOverride;
  final bool _isReleaseMode;
  final String Function() _languageCodeProvider;

  // SharedPrefs keys
  static const _kMorningEnabled = 'notif_morning_enabled';
  static const _kMorningTime = 'notif_morning_time';
  static const _kMorningMsg = 'notif_morning_msg';
  static const _kMorningUserSet = 'notif_morning_user_set';
  static const _kEveningEnabled = 'notif_evening_enabled';
  static const _kEveningTime = 'notif_evening_time';
  static const _kEveningMsg = 'notif_evening_msg';
  static const _kEveningUserSet = 'notif_evening_user_set';
  static const _kKumnaamaEnabled = 'notif_kumnama_enabled';
  static const _kAnnouncementEnabled = 'notif_announcement_enabled';
  static const _kLiveEnabled = 'notif_live_enabled';
  static const _kCalendarEnabled = 'notif_calendar_enabled';
  static const _kCustomReminders = 'notif_custom_reminders';
  static const _kCustomIdCounter = 'notif_custom_id_counter';

  static const _fcmTopic = 'hukamnama';
  static const _fcmTopicAnnouncement = 'announcement';
  static const _fcmTopicLive = 'live_kirtan';
  // Legacy topic name used before the fix — unsubscribe once on upgrade.
  static const _fcmTopicLegacy = 'kumnama';
  static const _kLegacyTopicCleaned = 'notif_legacy_topic_cleaned';

  // Reactive state
  final morningEnabled = true.obs;
  final morningTime = const TimeOfDay(hour: 6, minute: 0).obs;
  final morningUserSetTime = false.obs;
  final eveningEnabled = true.obs;
  final eveningTime = const TimeOfDay(hour: 18, minute: 30).obs;
  final eveningUserSetTime = false.obs;
  final kumnaamaEnabled = true.obs;
  final announcementEnabled = true.obs;
  final liveEnabled = true.obs;
  final calendarEnabled = true.obs;
  final customReminders = <CustomReminder>[].obs;

  Future<void>? _calendarApplyChain;
  int _calendarApplyVersion = 0;

  // Server-controlled message text (not user-editable). Null until the server
  // has sent one; the app's own text is used meanwhile.
  String? _morningMsg;
  String? _eveningMsg;

  Worker? _languageWorker;

  NotificationService get _svc => _svcOverride ?? Get.find<NotificationService>();

  FirebaseFirestore? get _firestore {
    if (_firestoreOverride != null) return _firestoreOverride;
    if (Firebase.apps.isEmpty) return null;
    return FirebaseFirestore.instance;
  }

  AnalyticsService? get _analytics {
    if (_analyticsOverride != null) return _analyticsOverride;
    return Get.isRegistered<AnalyticsService>() ? Get.find<AnalyticsService>() : null;
  }

  Future<NotificationSettingsController> init({bool syncRemote = true}) async {
    _loadFromPrefs();
    final language = LocalizationService.languageCode;
    // Apply local notification schedules immediately so offline startup or
    // slow Firestore/FCM calls never block or drop user reminders.
    await _applyLocalSchedules();
    // Not after the remote sync, which can hang while offline.
    _followAppLanguage();
    if (LocalizationService.languageCode != language) {
      await _applyLocalSchedules();
    }
    if (syncRemote) {
      await _syncRemoteAndReschedule();
    }
    return this;
  }

  /// Scheduled reminders keep the text they were created with, so schedule them
  /// again when the app language changes.
  void _followAppLanguage() {
    if (isClosed || !Get.isRegistered<LanguageController>()) return;
    _languageWorker?.dispose();
    _languageWorker = ever<String>(
      Get.find<LanguageController>().currentLang,
      (_) {
        _applyLocalSchedules();
        _safeRun('calendar topic', _applyCalendar);
      },
    );
  }

  @override
  void onClose() {
    _languageWorker?.dispose();
    super.onClose();
  }

  Future<void> _syncRemoteAndReschedule() async {
    final changed = await _syncFromFirestore();
    if (changed) {
      await _safeRun('reschedule morning after sync', _applyMorning);
      await _safeRun('reschedule evening after sync', _applyEvening);
    }
    await _applyFcmSubscriptions();
  }

  void _loadFromPrefs() {
    final prefs = SharedPrefsService.instance;
    final raw = prefs.getString(_kCustomReminders);
    if (raw != null) {
      final list = json.decode(raw) as List<dynamic>;
      customReminders.value =
          list.map((e) => CustomReminder.fromJson(e as Map<String, dynamic>)).toList();
    }
    morningEnabled.value =
        SharedPrefsService.getBool(_kMorningEnabled, defaultValue: true);
    eveningEnabled.value =
        SharedPrefsService.getBool(_kEveningEnabled, defaultValue: true);
    kumnaamaEnabled.value =
        SharedPrefsService.getBool(_kKumnaamaEnabled, defaultValue: true);
    announcementEnabled.value =
        SharedPrefsService.getBool(_kAnnouncementEnabled, defaultValue: true);
    liveEnabled.value =
        SharedPrefsService.getBool(_kLiveEnabled, defaultValue: true);
    calendarEnabled.value =
        SharedPrefsService.getBool(_kCalendarEnabled, defaultValue: true);
    morningUserSetTime.value =
        SharedPrefsService.getBool(_kMorningUserSet, defaultValue: false);
    eveningUserSetTime.value =
        SharedPrefsService.getBool(_kEveningUserSet, defaultValue: false);
    morningTime.value = _parseTime(prefs.getString(_kMorningTime) ?? '06:00');
    eveningTime.value = _parseTime(prefs.getString(_kEveningTime) ?? '18:30');
    _morningMsg = prefs.getString(_kMorningMsg);
    _eveningMsg = prefs.getString(_kEveningMsg);
  }

  // Syncs server-defined defaults. Message text always updates.
  // Notification times only update if the user has not customised them.
  Future<bool> _syncFromFirestore() async {
    final firestore = _firestore;
    if (firestore == null) return false;
    try {
      final doc = await firestore
          .collection('settings')
          .doc('notifications')
          .get()
          .timeout(const Duration(seconds: 5));
      if (!doc.exists) return false;
      final data = doc.data()!;
      final prefs = SharedPrefsService.instance;
      var changed = false;

      if (data['morning_message'] is String &&
          data['morning_message'] != _morningMsg) {
        final message = data['morning_message'] as String;
        _morningMsg = message;
        await prefs.setString(_kMorningMsg, message);
        changed = true;
      }
      if (data['evening_message'] is String &&
          data['evening_message'] != _eveningMsg) {
        final message = data['evening_message'] as String;
        _eveningMsg = message;
        await prefs.setString(_kEveningMsg, message);
        changed = true;
      }
      if (!morningUserSetTime.value && data['morning_time'] is String) {
        final next = _parseTime(data['morning_time'] as String);
        if (next != morningTime.value) {
          morningTime.value = next;
          changed = true;
        }
        await prefs.setString(_kMorningTime, data['morning_time'] as String);
      }
      if (!eveningUserSetTime.value && data['evening_time'] is String) {
        final next = _parseTime(data['evening_time'] as String);
        if (next != eveningTime.value) {
          eveningTime.value = next;
          changed = true;
        }
        await prefs.setString(_kEveningTime, data['evening_time'] as String);
      }
      return changed;
    } catch (e) {
      debugPrint('Notification settings Firestore sync failed: $e');
      return false;
    }
  }

  // ── Public setters ────────────────────────────────────────────────────────

  Future<void> setMorningEnabled(bool val) async {
    morningEnabled.value = val;
    await SharedPrefsService.setBool(_kMorningEnabled, val);
    await _applyMorning();
    _analytics?.logReminderToggled(type: 'morning', enabled: val);
  }

  Future<void> setMorningTime(TimeOfDay time) async {
    morningTime.value = time;
    morningUserSetTime.value = true;
    await SharedPrefsService.instance.setString(
        _kMorningTime, _formatTime(time));
    await SharedPrefsService.setBool(_kMorningUserSet, true);
    await _applyMorning();
  }

  Future<void> setEveningEnabled(bool val) async {
    eveningEnabled.value = val;
    await SharedPrefsService.setBool(_kEveningEnabled, val);
    await _applyEvening();
    _analytics?.logReminderToggled(type: 'evening', enabled: val);
  }

  Future<void> setEveningTime(TimeOfDay time) async {
    eveningTime.value = time;
    eveningUserSetTime.value = true;
    await SharedPrefsService.instance.setString(
        _kEveningTime, _formatTime(time));
    await SharedPrefsService.setBool(_kEveningUserSet, true);
    await _applyEvening();
  }

  Future<void> setKumnaamaEnabled(bool val) async {
    kumnaamaEnabled.value = val;
    await SharedPrefsService.setBool(_kKumnaamaEnabled, val);
    await _applyKumnama();
    _analytics?.logReminderToggled(type: 'kumnama', enabled: val);
  }

  Future<void> setAnnouncementEnabled(bool val) async {
    announcementEnabled.value = val;
    await SharedPrefsService.setBool(_kAnnouncementEnabled, val);
    await _applyAnnouncement();
  }

  Future<void> setLiveEnabled(bool val) async {
    liveEnabled.value = val;
    await SharedPrefsService.setBool(_kLiveEnabled, val);
    await _applyLive();
  }

  Future<void> setCalendarEnabled(bool val) async {
    calendarEnabled.value = val;
    await SharedPrefsService.setBool(_kCalendarEnabled, val);
    await _applyCalendar();
  }

  /// Re-applies all schedules and FCM subscriptions with current permissions.
  /// Call this after the user grants notification permission so exact-alarm
  /// mode kicks in and all subscriptions are confirmed.
  Future<void> rescheduleAll() => _applyAllSchedules();

  // ── Schedule helpers ──────────────────────────────────────────────────────

  Future<void> _applyAllSchedules() async {
    await _applyLocalSchedules();
    await _applyFcmSubscriptions();
  }

  Future<void> _applyLocalSchedules() async {
    await _safeRun('morning reminder', _applyMorning);
    await _safeRun('evening reminder', _applyEvening);
    for (final r in customReminders) {
      await _safeRun('custom reminder ${r.id}', () => _applyCustomReminder(r));
    }
  }

  Future<void> _applyFcmSubscriptions() async {
    await Future.wait([
      _safeRun('hukamnama topic', _applyKumnama),
      _safeRun('announcement topic', _applyAnnouncement),
      _safeRun('live topic', _applyLive),
      _safeRun('calendar topic', _applyCalendar),
    ]);
  }

  Future<void> _safeRun(String label, Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      debugPrint('Failed $label: $e');
    }
  }

  Future<void> _applyMorning() async {
    if (morningEnabled.value) {
      await _svc.scheduleDailyNotification(
        id: 0,
        title: tr('reminders.morning_title'),
        body: _morningMsg ?? tr('reminders.morning_body'),
        hour: morningTime.value.hour,
        minute: morningTime.value.minute,
      );
    } else {
      await _svc.cancelNotification(0);
    }
  }

  Future<void> _applyEvening() async {
    if (eveningEnabled.value) {
      await _svc.scheduleDailyNotification(
        id: 1,
        title: tr('reminders.evening_title'),
        body: _eveningMsg ?? tr('reminders.evening_body'),
        hour: eveningTime.value.hour,
        minute: eveningTime.value.minute,
      );
    } else {
      await _svc.cancelNotification(1);
    }
  }

  Future<void> _applyKumnama() async {
    // One-time migration: unsubscribe from the old mis-named topic.
    if (!SharedPrefsService.getBool(_kLegacyTopicCleaned)) {
      await _svc.unsubscribeFromTopic(_fcmTopicLegacy);
      await SharedPrefsService.setBool(_kLegacyTopicCleaned, true);
    }
    if (kumnaamaEnabled.value) {
      await _svc.subscribeToTopic(_fcmTopic);
    } else {
      await _svc.unsubscribeFromTopic(_fcmTopic);
    }
  }

  Future<void> _applyAnnouncement() async {
    if (announcementEnabled.value) {
      await _svc.subscribeToTopic(_fcmTopicAnnouncement);
    } else {
      await _svc.unsubscribeFromTopic(_fcmTopicAnnouncement);
    }
  }

  Future<void> _applyLive() async {
    if (liveEnabled.value) {
      await _svc.subscribeToTopic(_fcmTopicLive);
    } else {
      await _svc.unsubscribeFromTopic(_fcmTopicLive);
    }
  }

  Future<void> _applyCalendar() {
    final version = ++_calendarApplyVersion;
    final previous = _calendarApplyChain;
    final future = () async {
      if (previous != null) {
        try {
          await previous;
        } catch (_) {}
      }
      if (version != _calendarApplyVersion) return;
      final plan = resolveCalendarTopics(
        languageCode: _languageCodeProvider(),
        enabled: calendarEnabled.value,
        isRelease: _isReleaseMode,
      );
      for (final topic in plan.unsubscribe) {
        await _svc.unsubscribeFromTopic(topic);
      }
      for (final topic in plan.subscribe) {
        await _svc.subscribeToTopic(topic);
      }
    }();
    _calendarApplyChain = future;
    return future;
  }

  Future<void> _applyCustomReminder(CustomReminder r) async {
    if (r.enabled) {
      await _svc.scheduleDailyNotification(
        id: r.id,
        title: r.title,
        body: r.title,
        hour: r.hour,
        minute: r.minute,
      );
    } else {
      await _svc.cancelNotification(r.id);
    }
  }

  Future<void> _saveCustomReminders() async {
    await SharedPrefsService.instance.setString(
      _kCustomReminders,
      json.encode(customReminders.map((r) => r.toJson()).toList()),
    );
  }

  int _nextCustomId() {
    final stored = SharedPrefsService.instance.getInt(_kCustomIdCounter) ?? 99;
    final maxExisting = customReminders.fold<int>(
      99,
      (prev, r) => math.max(prev, r.id),
    );
    final next = math.max(stored, maxExisting) + 1;
    SharedPrefsService.instance.setInt(_kCustomIdCounter, next);
    return next;
  }

  Future<void> addCustomReminder(String title, TimeOfDay time) async {
    final r = CustomReminder(
      id: _nextCustomId(),
      title: title,
      hour: time.hour,
      minute: time.minute,
    );
    customReminders.add(r);
    await _saveCustomReminders();
    await _applyCustomReminder(r);
    _analytics?.logCustomReminderAdded();
  }

  Future<void> toggleCustomReminder(int id) async {
    final idx = customReminders.indexWhere((r) => r.id == id);
    if (idx == -1) return;
    final updated = customReminders[idx].copyWith(enabled: !customReminders[idx].enabled);
    customReminders[idx] = updated;
    await _saveCustomReminders();
    await _applyCustomReminder(updated);
  }

  Future<void> deleteCustomReminder(int id) async {
    await _svc.cancelNotification(id);
    customReminders.removeWhere((r) => r.id == id);
    await _saveCustomReminders();
  }

  // ── Utilities ─────────────────────────────────────────────────────────────

  TimeOfDay _parseTime(String s) {
    final parts = s.split(':');
    if (parts.length != 2) return const TimeOfDay(hour: 6, minute: 0);
    return TimeOfDay(
      hour: int.tryParse(parts[0]) ?? 6,
      minute: int.tryParse(parts[1]) ?? 0,
    );
  }

  String _formatTime(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  String formatTimeLabel(TimeOfDay t) {
    final hour = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    final minute = t.minute.toString().padLeft(2, '0');
    final period = tr(t.period == DayPeriod.am ? 'date.am' : 'date.pm');
    return '$hour:$minute $period';
  }
}
