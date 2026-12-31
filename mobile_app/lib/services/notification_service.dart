import 'package:audio_session/audio_session.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:get/get.dart';
import 'package:nitnem/services/localization_service.dart';
import 'package:permission_handler/permission_handler.dart' as ph;
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  debugPrint('FCM background: ${message.messageId}');
}

/// Required by flutter_local_notifications v18 so the plugin can route
/// notification interaction events when the app is terminated.
@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse response) {
  debugPrint('Notification tap background: id=${response.id} payload=${response.payload}');
}

/// Destination screen for a tapped notification.
enum NotificationTapTarget { hukamnama, calendar, none }

/// Pure routing decision for notification taps.
///
/// - For FCM messages (pass [data], leave [payload] null): only
///   `data['type'] == 'calendar'` opens the calendar screen; every other
///   message (including untyped or hukamnama messages) opens Hukamnama.
/// - For local notifications (pass [payload], leave [data] null): `'calendar'`
///   opens calendar, `'hukamnama'` opens Hukamnama, and anything else
///   (including null) does nothing.
NotificationTapTarget resolveNotificationTapTarget({
  Map<String, dynamic>? data,
  String? payload,
}) {
  if (data != null) {
    return data['type'] == 'calendar'
        ? NotificationTapTarget.calendar
        : NotificationTapTarget.hukamnama;
  }
  if (payload == 'calendar') return NotificationTapTarget.calendar;
  if (payload == 'hukamnama') return NotificationTapTarget.hukamnama;
  return NotificationTapTarget.none;
}

/// Maps foreground FCM `data` to the local notification payload string.
String? resolveForegroundPayload(Map<String, dynamic> data) {
  final type = data['type'];
  if (type == 'calendar') return 'calendar';
  if (type == 'hukamnama') return 'hukamnama';
  return null;
}

class NotificationService extends GetxService {
  NotificationService({
    FlutterLocalNotificationsPlugin? plugin,
    FirebaseMessaging? fcm,
    Future<String> Function()? getLocalTimezone,
    bool configureAudioSession = true,
    bool setupFcm = true,
  })  : _plugin = plugin ?? FlutterLocalNotificationsPlugin(),
        _fcmOverride = fcm,
        _getLocalTimezone = getLocalTimezone ?? FlutterTimezone.getLocalTimezone,
        _configureAudioSession = configureAudioSession,
        _setupFcm = setupFcm;

  final FlutterLocalNotificationsPlugin _plugin;
  final FirebaseMessaging? _fcmOverride;
  final Future<String> Function() _getLocalTimezone;
  final bool _configureAudioSession;
  final bool _setupFcm;

  FirebaseMessaging? get _fcm {
    if (_fcmOverride != null) return _fcmOverride;
    if (Firebase.apps.isEmpty) return null;
    return FirebaseMessaging.instance;
  }

  bool _initialized = false;
  Future<NotificationService>? _initFuture;

  /// Set by HomeScreen to handle hukamnama notification taps.
  void Function()? onHukamnamaTap;

  /// Set by HomeScreen to handle calendar notification taps.
  void Function()? onCalendarTap;

  static const _channelId = 'nitnem_daily';
  static String get _channelName => tr('reminders.channel_daily');

  // Some Android versions return deprecated IANA names; map to canonical ones.
  static const _tzAliases = {
    'Asia/Calcutta': 'Asia/Kolkata',
    'Asia/Katmandu': 'Asia/Kathmandu',
    'Asia/Rangoon': 'Asia/Yangon',
    'Asia/Saigon': 'Asia/Ho_Chi_Minh',
    'Asia/Ulan_Bator': 'Asia/Ulaanbaatar',
    'America/Buenos_Aires': 'America/Argentina/Buenos_Aires',
    'America/Godthab': 'America/Nuuk',
    'Europe/Kiev': 'Europe/Kyiv',
    'Pacific/Ponape': 'Pacific/Pohnpei',
    'Pacific/Truk': 'Pacific/Chuuk',
  };

  Future<NotificationService> init() {
    if (_initialized) return Future.value(this);
    return _initFuture ??= _doInit().whenComplete(() {
      _initFuture = null;
    });
  }

  /// Ensures [init] has completed before scheduling or showing notifications.
  Future<void> ensureInitialized() async {
    if (!_initialized) {
      await init();
    }
  }

  Future<NotificationService> _doInit() async {
    await _configureTimezone();

    const android = AndroidInitializationSettings('ic_notification');
    const ios = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    await _plugin.initialize(
      const InitializationSettings(android: android, iOS: ios),
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        final target = resolveNotificationTapTarget(payload: response.payload);
        if (target == NotificationTapTarget.calendar) {
          onCalendarTap?.call();
        } else if (target == NotificationTapTarget.hukamnama) {
          onHukamnamaTap?.call();
        }
      },
      onDidReceiveBackgroundNotificationResponse: notificationTapBackground,
    );

    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(
      AndroidNotificationChannel(
        _channelId,
        _channelName,
        importance: Importance.max,
      ),
    );

    _initialized = true;

    if (_configureAudioSession) {
      try {
        final session = await AudioSession.instance;
        await session.configure(const AudioSessionConfiguration.music());
      } catch (e) {
        debugPrint('AudioSession configure failed in NotificationService: $e');
      }
    }

    if (_setupFcm) {
      final fcm = _fcm;
      if (fcm != null) {
        FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

        // Show local notification when FCM arrives in foreground
        FirebaseMessaging.onMessage.listen(_onForegroundMessage);

        // Log token so FCM delivery can be verified during development.
        fcm.getToken().then((token) => debugPrint('FCM token: $token'));
      }
    }

    return this;
  }

  Future<void> _configureTimezone() async {
    tz.initializeTimeZones();
    String? rawTz;
    try {
      rawTz = await _getLocalTimezone();
    } catch (e) {
      debugPrint('Failed to read local timezone: $e');
    }

    final location = resolveTimezoneLocation(rawTz);
    tz.setLocalLocation(location);
  }

  /// Resolves an OS timezone name to a [tz.Location], mapping legacy aliases
  /// and falling back by current UTC offset before defaulting to UTC.
  @visibleForTesting
  static tz.Location resolveTimezoneLocation(
    String? rawTz, {
    Duration? fallbackOffset,
  }) {
    if (rawTz != null && rawTz.isNotEmpty) {
      final canonical = _tzAliases[rawTz] ?? rawTz;
      try {
        return tz.getLocation(canonical);
      } catch (_) {
        // Fall through to offset-based match.
      }
    }

    final offsetMs =
        (fallbackOffset ?? DateTime.now().timeZoneOffset).inMilliseconds;
    for (final loc in tz.timeZoneDatabase.locations.values) {
      if (loc.currentTimeZone.offset == offsetMs) {
        return loc;
      }
    }
    return tz.UTC;
  }

  void _onForegroundMessage(RemoteMessage message) {
    final notification = message.notification;
    if (notification == null) return;
    final payload = resolveForegroundPayload(message.data);
    // Keep foreground FCM IDs separated from local reminder IDs (0, 1, 100+).
    final id = 10000 + (message.hashCode.abs() % 1000000);
    showNotification(
      id: id,
      title: notification.title ?? '',
      body: notification.body ?? '',
      payload: payload,
    );
  }

  // ── Permissions ──────────────────────────────────────────────────────────

  /// Requests basic notification permissions (FCM + POST_NOTIFICATIONS + SCHEDULE_EXACT_ALARM).
  /// Includes exact alarm since scheduled local notifications require it on Android 12+.
  Future<void> requestBasicPermissions() async {
    await ensureInitialized();
    await _fcm?.requestPermission(alert: true, badge: true, sound: true);
    final android = _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestNotificationsPermission();
    if (!(await canScheduleExact())) {
      await android?.requestExactAlarmsPermission();
    }
  }

  /// Returns true when the user has permanently denied notification permission
  /// (i.e. "Don't ask again" on Android, or denied twice on iOS).
  /// In this state only [openAppSettings] can re-enable notifications.
  Future<bool> isNotificationPermissionPermanentlyDenied() async {
    final status = await ph.Permission.notification.status;
    return status.isPermanentlyDenied;
  }

  Future<bool> canScheduleExact() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return true;
    return await android.canScheduleExactNotifications() ?? false;
  }

  Future<bool> areNotificationsEnabled() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (android != null) {
      return await android.areNotificationsEnabled() ?? false;
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
    if (ios != null) {
      final perms = await ios.checkPermissions();
      return perms?.isEnabled ?? false;
    }
    return true;
  }

  Future<void> openAppSettings() async {
    await ph.openAppSettings();
  }

  Future<void> openAlarmSettings() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await android?.requestExactAlarmsPermission();
  }

  // ── FCM topics ───────────────────────────────────────────────────────────

  Future<void> subscribeToTopic(String topic) async {
    final fcm = _fcm;
    if (fcm == null) return;
    try {
      await fcm.subscribeToTopic(topic);
      debugPrint('FCM subscribed to "$topic"');
    } catch (e) {
      debugPrint('FCM subscribe "$topic" error: $e');
    }
  }

  Future<void> unsubscribeFromTopic(String topic) async {
    final fcm = _fcm;
    if (fcm == null) return;
    try {
      await fcm.unsubscribeFromTopic(topic);
      debugPrint('FCM unsubscribed from "$topic"');
    } catch (e) {
      debugPrint('FCM unsubscribe "$topic" error: $e');
    }
  }

  // ── Local notifications ──────────────────────────────────────────────────

  static const _largeIcon = DrawableResourceAndroidBitmap('ic_notification_large');

  Future<void> scheduleDailyNotification({
    required int id,
    required String title,
    required String body,
    required int hour,
    required int minute,
  }) async {
    await ensureInitialized();
    await _plugin.cancel(id);
    final useExact = await canScheduleExact();
    var scheduleMode = useExact
        ? AndroidScheduleMode.exactAllowWhileIdle
        : AndroidScheduleMode.inexactAllowWhileIdle;

    final nextTime = nextInstanceOfTime(hour, minute);
    try {
      await _zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledTime: nextTime,
        scheduleMode: scheduleMode,
      );
      debugPrint('Scheduled notification: id=$id, $title at ${nextTime.toString()}, '
          'exact=$useExact, mode=$scheduleMode');
    } on PlatformException catch (e) {
      if (useExact && e.code == 'exact_alarms_not_permitted') {
        scheduleMode = AndroidScheduleMode.inexactAllowWhileIdle;
        debugPrint('Exact alarm not permitted for id=$id; retrying with $scheduleMode');
        await _zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledTime: nextTime,
          scheduleMode: scheduleMode,
        );
      } else {
        debugPrint('ERROR scheduling notification id=$id: $e');
        rethrow;
      }
    } catch (e) {
      debugPrint('ERROR scheduling notification id=$id: $e');
      rethrow;
    }
  }

  Future<void> _zonedSchedule({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledTime,
    required AndroidScheduleMode scheduleMode,
  }) {
    return _plugin.zonedSchedule(
      id,
      title,
      body,
      scheduledTime,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          importance: Importance.max,
          priority: Priority.high,
          largeIcon: _largeIcon,
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: false,
          presentSound: true,
        ),
      ),
      androidScheduleMode: scheduleMode,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: DateTimeComponents.time,
    );
  }

  Future<void> cancelNotification(int id) async {
    await ensureInitialized();
    await _plugin.cancel(id);
  }

  Future<void> showNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    await ensureInitialized();
    await _plugin.show(
      id,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          importance: Importance.max,
          priority: Priority.high,
          largeIcon: _largeIcon,
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: false,
          presentSound: true,
        ),
      ),
      payload: payload,
    );
  }

  /// Returns a list of IDs of all pending scheduled notifications.
  /// Useful for debugging whether notifications are actually scheduled.
  Future<List<int>> getPendingNotifications() async {
    await ensureInitialized();
    final pending = await _plugin.pendingNotificationRequests();
    return pending.map((n) => n.id).toList();
  }

  /// Computes the next strictly-future occurrence of [hour]:[minute] in [location].
  @visibleForTesting
  static tz.TZDateTime nextInstanceOfTime(
    int hour,
    int minute, {
    tz.Location? location,
    tz.TZDateTime? now,
  }) {
    final loc = location ?? tz.local;
    final current = now ?? tz.TZDateTime.now(loc);
    var scheduled = tz.TZDateTime(
      loc,
      current.year,
      current.month,
      current.day,
      hour,
      minute,
    );
    if (!scheduled.isAfter(current)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }
}
