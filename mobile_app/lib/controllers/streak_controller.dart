import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/shared_prefs_service.dart';

class StreakCompletionResult {
  const StreakCompletionResult({
    required this.newlyCompletedPrayerToday,
    required this.streakIncremented,
    required this.newStreak,
  });

  final bool newlyCompletedPrayerToday;
  final bool streakIncremented;
  final int newStreak;
}

/// Manages local-only daily prayer streaks and per-day prayer completions.
class StreakController extends GetxController with WidgetsBindingObserver {
  StreakController({
    SharedPreferences? prefs,
    DateTime Function()? nowProvider,
  })  : _prefs = prefs,
        _now = nowProvider ?? DateTime.now;

  static const storageKey = 'nitnem_streak_data';
  static const int _maxStoredDates = 400;
  static const int _maxPrayerHistoryDays = 30;

  final SharedPreferences? _prefs;
  final DateTime Function() _now;

  final RxInt currentStreak = 0.obs;
  final RxInt bestStreak = 0.obs;
  final RxInt totalCompletions = 0.obs;
  final RxBool isCompletedToday = false.obs;
  final RxList<String> todayCompletedPrayerIds = <String>[].obs;
  final RxSet<String> completedDates = <String>{}.obs;

  int _storedStreak = 0;
  String? _lastCompletedDate;
  Map<String, List<String>> _completedPrayersByDate = {};

  SharedPreferences get _storage => _prefs ?? SharedPrefsService.instance;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    _loadFromStorage();
    refreshForToday();
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      refreshForToday();
    }
  }

  void _loadFromStorage() {
    final raw = _storage.getString(storageKey);
    if (raw == null || raw.isEmpty) return;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      final data = Map<String, dynamic>.from(decoded);

      _storedStreak = (data['currentStreak'] as num?)?.toInt() ?? 0;
      bestStreak.value = (data['bestStreak'] as num?)?.toInt() ?? 0;
      totalCompletions.value = (data['totalCompletions'] as num?)?.toInt() ?? 0;
      _lastCompletedDate = data['lastCompletedDate'] as String?;

      final datesList = (data['completedDates'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toSet();
      completedDates.assignAll(datesList);

      final rawByDate = data['completedPrayersByDate'];
      if (rawByDate is Map) {
        final parsed = <String, List<String>>{};
        rawByDate.forEach((key, value) {
          if (key is String && value is List) {
            parsed[key] = value.whereType<String>().toList();
          }
        });
        _completedPrayersByDate = parsed;
      }
    } catch (e) {
      debugPrint('StreakController: failed to decode streak data: $e');
    }
  }

  /// Re-evaluates active streak and today's list against the current local date.
  void refreshForToday() {
    final today = _now();
    final todayKey = dateKeyFor(today);
    final yesterdayKey = dateKeyFor(DateTime(today.year, today.month, today.day - 1));

    final completedToday = completedDates.contains(todayKey);
    if (isCompletedToday.value != completedToday) {
      isCompletedToday.value = completedToday;
    }

    final nextIds = _completedPrayersByDate[todayKey] ?? const <String>[];
    if (!listEquals(todayCompletedPrayerIds, nextIds)) {
      todayCompletedPrayerIds.assignAll(nextIds);
    }

    final nextStreak =
        (_lastCompletedDate == todayKey || _lastCompletedDate == yesterdayKey)
            ? _storedStreak
            : 0;
    if (currentStreak.value != nextStreak) {
      currentStreak.value = nextStreak;
    }
  }

  bool isPrayerCompletedToday(String prayerId) {
    return todayCompletedPrayerIds.contains(prayerId);
  }

  bool isDateCompleted(DateTime date) {
    return completedDates.contains(dateKeyFor(date));
  }

  int completedDaysInMonth(int year, int month) {
    final prefix = '$year-${month.toString().padLeft(2, '0')}-';
    return completedDates.where((d) => d.startsWith(prefix)).length;
  }

  /// Records a completed prayer for today and increments the daily streak at
  /// most once per calendar day.
  Future<StreakCompletionResult> recordPrayerCompletion(String prayerId) async {
    final today = _now();
    final todayKey = dateKeyFor(today);
    final yesterdayKey = dateKeyFor(DateTime(today.year, today.month, today.day - 1));

    final todayList = List<String>.from(
      _completedPrayersByDate[todayKey] ?? const [],
    );

    if (todayList.contains(prayerId)) {
      refreshForToday();
      return StreakCompletionResult(
        newlyCompletedPrayerToday: false,
        streakIncremented: false,
        newStreak: currentStreak.value,
      );
    }

    todayList.add(prayerId);
    _completedPrayersByDate[todayKey] = todayList;
    totalCompletions.value += 1;

    var streakIncremented = false;
    if (!completedDates.contains(todayKey)) {
      completedDates.add(todayKey);
      if (_lastCompletedDate == yesterdayKey) {
        _storedStreak += 1;
      } else {
        _storedStreak = 1;
      }
      _lastCompletedDate = todayKey;
      if (_storedStreak > bestStreak.value) {
        bestStreak.value = _storedStreak;
      }
      streakIncremented = true;
    }

    _pruneOldHistory(today);
    refreshForToday();
    await _saveToStorage();

    return StreakCompletionResult(
      newlyCompletedPrayerToday: true,
      streakIncremented: streakIncremented,
      newStreak: currentStreak.value,
    );
  }

  void _pruneOldHistory(DateTime today) {
    if (completedDates.length > _maxStoredDates) {
      final sorted = completedDates.toList()..sort();
      final toKeep = sorted.sublist(sorted.length - _maxStoredDates);
      completedDates.assignAll(toKeep);
    }

    final cutoffKey = dateKeyFor(
      DateTime(today.year, today.month, today.day - _maxPrayerHistoryDays),
    );
    _completedPrayersByDate.removeWhere((dateKey, _) => dateKey.compareTo(cutoffKey) < 0);
  }

  Future<void> _saveToStorage() async {
    final payload = {
      'currentStreak': _storedStreak,
      'bestStreak': bestStreak.value,
      'totalCompletions': totalCompletions.value,
      'lastCompletedDate': _lastCompletedDate,
      'completedDates': completedDates.toList()..sort(),
      'completedPrayersByDate': _completedPrayersByDate,
    };
    await _storage.setString(storageKey, jsonEncode(payload));
  }

  static String dateKeyFor(DateTime date) {
    return '${date.year}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }
}
