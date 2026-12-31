import 'package:flutter_test/flutter_test.dart';
import 'package:nitnem/models/calendar_event.dart';
import 'package:nitnem/services/calendar_service.dart';
import 'package:nitnem/services/mock/mock_calendar_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _validDoc({
  String id = 'evt-1',
  String date = '2027-01-14',
  String titleEn = 'Sangrand',
  String titlePa = 'ਸੰਗਰਾਂਦ',
  int samvat = 558,
  String validTo = '2027-03-14',
}) =>
    {
      'schema': 1,
      'samvat': samvat,
      'validTo': validTo,
      'events': [
        {
          'id': id,
          'date': date,
          'title': {'en': titleEn, 'pa': titlePa},
          'type': 'sangrand',
          'notify': true,
        },
      ],
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPrefsService.resetForTest();
  });

  group('CalendarService', () {
    test('fetches valid remote document, saves copy, and returns remote source', () async {
      final svc = CalendarService(
        remoteLoader: () async => _validDoc(id: 'remote-1'),
      );

      final result = await svc.fetchCalendar();
      expect(result, isNotNull);
      expect(result!.source, CalendarSource.remote);
      expect(result.calendar.events.single.id, 'remote-1');
      expect(SharedPrefsService.getCachedCalendar(), isNotNull);
    });

    test('falls back to saved copy when offline / remote fails', () async {
      await SharedPrefsService.cacheCalendar(_validDoc(id: 'cached-1'));

      final svc = CalendarService(
        remoteLoader: () async => throw Exception('offline'),
      );

      final result = await svc.fetchCalendar();
      expect(result, isNotNull);
      expect(result!.source, CalendarSource.cache);
      expect(result.calendar.events.single.id, 'cached-1');
    });

    test('returns null when never loaded and remote fails', () async {
      final svc = CalendarService(
        remoteLoader: () async => throw Exception('offline'),
      );

      expect(await svc.fetchCalendar(), isNull);
    });

    test('bad remote document does not overwrite a good saved copy', () async {
      await SharedPrefsService.cacheCalendar(_validDoc(id: 'good-copy'));

      final badDocs = <Map<String, dynamic>>[
        // Wrong schema
        {'schema': 9, 'samvat': 559, 'validTo': '2028-03-14', 'events': []},
        // Invalid validTo
        {'schema': 1, 'samvat': 559, 'validTo': '2027-02-30', 'events': []},
        // All event rows invalid
        {
          'schema': 1,
          'samvat': 559,
          'validTo': '2028-03-14',
          'events': [
            {
              'id': 'bad',
              'date': '2027-02-30',
              'title': {'en': 'Bad'},
              'type': 'historic',
              'notify': false,
            },
          ],
        },
      ];

      for (final bad in badDocs) {
        final svc = CalendarService(remoteLoader: () async => bad);
        final result = await svc.fetchCalendar();
        expect(result, isNotNull);
        expect(result!.source, CalendarSource.cache);
        expect(result.calendar.events.single.id, 'good-copy');
        expect(SharedPrefsService.getCachedCalendar()!['events'][0]['id'], 'good-copy');
      }
    });

    test('valid remote empty events list does not overwrite non-empty saved copy', () async {
      await SharedPrefsService.cacheCalendar(_validDoc(id: 'saved-event'));

      final svc = CalendarService(
        remoteLoader: () async => {
          'schema': 1,
          'samvat': 559,
          'validTo': '2028-03-14',
          'events': <dynamic>[],
        },
      );

      final result = await svc.fetchCalendar();
      expect(result, isNotNull);
      expect(result!.source, CalendarSource.cache);
      expect(result.calendar.events.single.id, 'saved-event');
      expect(SharedPrefsService.getCachedCalendar()!['events'][0]['id'], 'saved-event');
    });

    test('valid remote empty events list with no saved copy loads as empty', () async {
      final svc = CalendarService(
        remoteLoader: () async => {
          'schema': 1,
          'samvat': 559,
          'validTo': '2028-03-14',
          'events': <dynamic>[],
        },
      );

      final result = await svc.fetchCalendar();
      expect(result, isNotNull);
      expect(result!.source, CalendarSource.remote);
      expect(result.calendar.events, isEmpty);
    });
  });

  group('MockCalendarService', () {
    test('covers every concrete event type relative to today and is not expired', () async {
      final today = DateTime(2027, 6, 15, 14, 30);
      final svc = MockCalendarService(nowProvider: () => today);
      final result = await svc.fetchCalendar();

      expect(result, isNotNull);
      expect(result!.calendar.isExpiredOn(today), isFalse);

      final types = result.calendar.events.map((e) => e.type).toSet();
      expect(
        types,
        containsAll([
          CalendarEventType.gurpurab,
          CalendarEventType.shaheedi,
          CalendarEventType.sangrand,
          CalendarEventType.puranmashi,
          CalendarEventType.masya,
          CalendarEventType.bhagat,
          CalendarEventType.historic,
        ]),
      );
    });
  });
}
