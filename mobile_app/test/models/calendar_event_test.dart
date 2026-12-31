import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nitnem/models/calendar_event.dart';

void main() {
  group('parseCalendarDate & date helpers', () {
    test('parses valid dates as local calendar days without timezone shift', () {
      final date = parseCalendarDate('2027-01-14');
      expect(date, isNotNull);
      expect(date!.year, 2027);
      expect(date.month, 1);
      expect(date.day, 14);
      expect(date.isUtc, isFalse);
      expect(date.hour, 0);
      expect(date.minute, 0);
      expect(formatCalendarDate(date), '2027-01-14');
    });

    test('rejects impossible or malformed dates', () {
      expect(parseCalendarDate('2027-02-30'), isNull);
      expect(parseCalendarDate('2027-02-29'), isNull);
      expect(parseCalendarDate('2028-02-29'), isNotNull);
      expect(parseCalendarDate('2027-04-31'), isNull);
      expect(parseCalendarDate('2027-13-01'), isNull);
      expect(parseCalendarDate('2027-00-10'), isNull);
      expect(parseCalendarDate('2027-01-14T00:00:00Z'), isNull);
      expect(parseCalendarDate('14-01-2027'), isNull);
      expect(parseCalendarDate(20270114), isNull);
    });

    test('calendarDaysBetween computes exact whole-day differences', () {
      expect(
        calendarDaysBetween(DateTime(2027, 3, 14), DateTime(2027, 3, 14)),
        0,
      );
      expect(
        calendarDaysBetween(DateTime(2027, 3, 14), DateTime(2027, 3, 15)),
        1,
      );
      expect(
        calendarDaysBetween(DateTime(2027, 3, 15), DateTime(2027, 3, 14)),
        -1,
      );
      // Spans typical US spring-forward DST day (23 hours in local time).
      expect(
        calendarDaysBetween(DateTime(2027, 3, 13), DateTime(2027, 3, 15)),
        2,
      );
    });
  });

  group('SikhCalendar.tryFromMap', () {
    test('skips bad rows, keeps valid rows, maps unknown type to generic, and falls back title language', () {
      final cal = SikhCalendar.tryFromMap({
        'schema': 1,
        'samvat': 558,
        'validTo': '2027-03-14',
        'events': [
          // Good row with unknown type
          {
            'id': 'evt-unknown-type',
            'date': '2027-01-20',
            'title': {'en': 'Community Event', 'pa': 'ਸਮਾਗਮ'},
            'type': 'custom_festival',
            'notify': true,
          },
          // Impossible date -> skip
          {
            'id': 'evt-bad-date',
            'date': '2027-02-30',
            'title': {'en': 'Impossible', 'pa': 'ਅਸੰਭਵ'},
            'type': 'historic',
            'notify': false,
          },
          // Empty id -> skip
          {
            'id': '   ',
            'date': '2027-01-10',
            'title': {'en': 'No ID', 'pa': 'ਬਿਨਾਂ ਆਈਡੀ'},
            'type': 'gurpurab',
            'notify': false,
          },
          // Missing both titles -> skip
          {
            'id': 'evt-no-title',
            'date': '2027-01-11',
            'title': {'en': '', 'pa': '  '},
            'type': 'sangrand',
            'notify': false,
          },
          // Only English title -> Punjabi falls back to English
          {
            'id': 'evt-en-only',
            'date': '2027-01-05',
            'title': {'en': 'Only English'},
            'type': 'gurpurab',
            'notify': false,
          },
          // Only Punjabi title -> English falls back to Punjabi
          {
            'id': 'evt-pa-only',
            'date': '2027-01-06',
            'title': {'pa': 'ਸਿਰਫ਼ ਪੰਜਾਬੀ'},
            'type': 'shaheedi',
            'notify': false,
          },
          // Non-map row -> skip
          'garbage',
        ],
      });

      expect(cal, isNotNull);
      expect(cal!.samvat, 558);
      expect(cal.validTo, DateTime(2027, 3, 14));
      // Sorted chronologically: Jan 5, Jan 6, Jan 20
      expect(cal.events.map((e) => e.id).toList(), [
        'evt-en-only',
        'evt-pa-only',
        'evt-unknown-type',
      ]);

      expect(cal.events[0].titleFor('en'), 'Only English');
      expect(cal.events[0].titleFor('pa'), 'Only English');
      expect(cal.events[1].titleFor('en'), 'ਸਿਰਫ਼ ਪੰਜਾਬੀ');
      expect(cal.events[1].titleFor('pa'), 'ਸਿਰਫ਼ ਪੰਜਾਬੀ');
      expect(cal.events[2].type, CalendarEventType.generic);
      expect(cal.events[2].notify, isTrue);
    });

    test('treats schema other than 1 or invalid document as unavailable', () {
      expect(
        SikhCalendar.tryFromMap({'schema': 2, 'events': []}),
        isNull,
      );
      expect(
        SikhCalendar.tryFromMap({'schema': 0, 'events': []}),
        isNull,
      );
      expect(
        SikhCalendar.tryFromMap({'schema': '1', 'events': []}),
        isNull,
      );
      expect(
        SikhCalendar.tryFromMap({'events': []}),
        isNull,
      );
      expect(
        SikhCalendar.tryFromMap({'schema': 1, 'events': 'not-a-list'}),
        isNull,
      );
      expect(
        SikhCalendar.tryFromMap({
          'schema': 1,
          'validTo': '2027-02-30',
          'events': [],
        }),
        isNull,
      );
    });

    test('validTo is inclusive: expired starts the day after validTo', () {
      final cal = SikhCalendar.tryFromMap({
        'schema': 1,
        'samvat': 558,
        'validTo': '2027-03-14',
        'events': [],
      })!;

      expect(cal.isExpiredOn(DateTime(2027, 3, 13, 23, 59)), isFalse);
      expect(cal.isExpiredOn(DateTime(2027, 3, 14, 23, 59)), isFalse);
      expect(cal.isExpiredOn(DateTime(2027, 3, 15, 0, 0)), isTrue);
    });

    test('parses shared/calendar/sgpc-558.json cleanly', () {
      final file = File('../shared/calendar/sgpc-558.json');
      if (!file.existsSync()) return;
      final data = jsonDecode(file.readAsStringSync());
      final cal = SikhCalendar.tryFromMap(data);
      expect(cal, isNotNull);
      expect(cal!.samvat, 558);
      expect(cal.events.length, (data['events'] as List).length);
    });
  });
}
