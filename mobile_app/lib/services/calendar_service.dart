import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/calendar_event.dart';
import 'shared_prefs_service.dart';

/// Origin of a loaded calendar snapshot.
enum CalendarSource { remote, cache }

/// Result of loading the Sikh calendar from Firestore or the saved local copy.
class CalendarLoadResult {
  const CalendarLoadResult({
    required this.calendar,
    required this.source,
  });

  final SikhCalendar calendar;
  final CalendarSource source;
}

class CalendarService {
  CalendarService({
    FirebaseFirestore? firestoreInstance,
    Future<Map<String, dynamic>?> Function()? remoteLoader,
  })  : _firestore = firestoreInstance,
        _remoteLoader = remoteLoader;

  final FirebaseFirestore? _firestore;
  final Future<Map<String, dynamic>?> Function()? _remoteLoader;

  /// True when the server answered that no calendar is published yet, which is
  /// not a failed load.
  bool notPublished = false;

  FirebaseFirestore get _db => _firestore ?? FirebaseFirestore.instance;

  /// Fetches `app_config/calendar`, caches valid remote data, and falls back
  /// to the saved copy on network error or bad remote payload.
  ///
  /// Returns `null` when neither remote nor a valid saved copy is available
  /// ("never loaded and failed").
  Future<CalendarLoadResult?> fetchCalendar() async {
    final cached = _loadCachedCalendar();
    notPublished = false;

    try {
      final raw = _remoteLoader != null
          ? await _remoteLoader()
          : await _fetchFromFirestore();

      notPublished = raw == null;
      if (raw != null) {
        final parsed = SikhCalendar.tryFromMap(raw);
        final rawEvents = raw['events'];
        final allRowsInvalid = rawEvents is List &&
            rawEvents.isNotEmpty &&
            parsed != null &&
            parsed.events.isEmpty;
        final emptyOverNonEmptyCache = parsed != null &&
            parsed.events.isEmpty &&
            cached != null &&
            cached.events.isNotEmpty;

        if (parsed != null && !allRowsInvalid && !emptyOverNonEmptyCache) {
          await SharedPrefsService.cacheCalendar(parsed.toMap());
          return CalendarLoadResult(
            calendar: parsed,
            source: CalendarSource.remote,
          );
        }
        debugPrint('CalendarService: ignoring invalid or empty remote document');
      }
    } catch (e) {
      debugPrint('CalendarService fetch error: $e');
    }

    if (cached != null) {
      return CalendarLoadResult(
        calendar: cached,
        source: CalendarSource.cache,
      );
    }
    return null;
  }

  SikhCalendar? _loadCachedCalendar() {
    final cachedRaw = SharedPrefsService.getCachedCalendar();
    if (cachedRaw == null) return null;
    return SikhCalendar.tryFromMap(cachedRaw);
  }

  Future<Map<String, dynamic>?> _fetchFromFirestore() async {
    final doc = await _db
        .collection('app_config')
        .doc('calendar')
        .get()
        .timeout(const Duration(seconds: 10));
    if (!doc.exists) {
      // Offline, Firestore can answer "missing" from its own cache.
      if (doc.metadata.isFromCache) throw StateError('calendar not reachable');
      return null;
    }
    return doc.data();
  }
}
