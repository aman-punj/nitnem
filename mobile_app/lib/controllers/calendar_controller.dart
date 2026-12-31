import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import '../models/calendar_event.dart';
import '../services/calendar_service.dart';

/// Holds Sikh calendar state, filters upcoming events relative to the phone's
/// local date, and refreshes the day on app resume and after midnight.
class CalendarController extends GetxController with WidgetsBindingObserver {
  CalendarController({
    CalendarService? service,
    DateTime Function()? nowProvider,
    bool autoLoad = true,
  })  : _service = service ?? CalendarService(),
        _now = nowProvider ?? DateTime.now,
        _autoLoad = autoLoad;

  final CalendarService _service;
  final DateTime Function() _now;
  final bool _autoLoad;

  final RxBool loading = false.obs;
  final RxBool error = false.obs;
  final Rxn<SikhCalendar> calendar = Rxn<SikhCalendar>();
  final Rxn<CalendarSource> source = Rxn<CalendarSource>();
  final Rx<DateTime> today = calendarDayOf(DateTime.now()).obs;
  final RxList<CalendarEvent> events = <CalendarEvent>[].obs;
  final Rxn<CalendarEvent> nextEvent = Rxn<CalendarEvent>();
  final RxBool expired = false.obs;

  Timer? _midnightTimer;
  Future<void>? _activeLoad;

  bool get hasLoaded => calendar.value != null;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    today.value = calendarDayOf(_now());
    _scheduleMidnightRefresh();
    if (_autoLoad) {
      load();
    }
  }

  @override
  void onClose() {
    _midnightTimer?.cancel();
    _midnightTimer = null;
    WidgetsBinding.instance.removeObserver(this);
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      refreshDay();
    }
  }

  /// Loads or refreshes calendar data from the service.
  Future<void> load() {
    final existing = _activeLoad;
    if (existing != null) return existing;

    final future = _doLoad().whenComplete(() {
      _activeLoad = null;
    });
    _activeLoad = future;
    return future;
  }

  Future<void> refreshCalendar() => load();

  Future<void> _doLoad() async {
    loading.value = true;
    try {
      final result = await _service.fetchCalendar();
      if (isClosed) return;
      if (result != null) {
        calendar.value = result.calendar;
        source.value = result.source;
        error.value = false;
      } else if (calendar.value == null) {
        // Distinguish "never loaded and failed" from keeping a loaded copy,
        // and from a calendar that is not published yet.
        error.value = !_service.notPublished;
      }
      refreshDay();
    } finally {
      if (!isClosed) {
        loading.value = false;
      }
    }
  }

  /// Re-evaluates [today], [expired], [events], and [nextEvent] against the
  /// injected clock and reschedules the midnight refresh timer.
  void refreshDay() {
    final currentDay = calendarDayOf(_now());
    if (calendarDaysBetween(today.value, currentDay) != 0) {
      today.value = currentDay;
    }
    _recompute();
    _scheduleMidnightRefresh();
  }

  void _recompute() {
    final cal = calendar.value;
    if (cal == null) {
      expired.value = false;
      events.clear();
      nextEvent.value = null;
      return;
    }

    final isExpired = cal.isExpiredOn(today.value);
    expired.value = isExpired;

    if (isExpired) {
      events.clear();
      nextEvent.value = null;
      return;
    }

    final upcoming = cal.upcomingFrom(today.value);
    events.assignAll(upcoming);
    nextEvent.value = upcoming.isNotEmpty ? upcoming.first : null;
  }

  void _scheduleMidnightRefresh() {
    _midnightTimer?.cancel();
    if (isClosed) return;

    final now = _now();
    final nextMidnight = DateTime(now.year, now.month, now.day + 1);
    var delay = nextMidnight.difference(now) + const Duration(seconds: 1);
    if (delay.isNegative || delay == Duration.zero) {
      delay = const Duration(seconds: 1);
    }

    _midnightTimer = Timer(delay, () {
      if (!isClosed) {
        refreshDay();
      }
    });
  }
}
