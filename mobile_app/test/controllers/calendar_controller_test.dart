import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nitnem/controllers/calendar_controller.dart';
import 'package:nitnem/models/calendar_event.dart';
import 'package:nitnem/screens/calendar_screen.dart';
import 'package:nitnem/services/calendar_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeCalendarService extends CalendarService {
  _FakeCalendarService(this.handler);

  final Future<CalendarLoadResult?> Function() handler;

  @override
  Future<CalendarLoadResult?> fetchCalendar() => handler();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SharedPrefsService.resetForTest();
  });

  SikhCalendar buildSampleCalendar() => SikhCalendar(
        schema: 1,
        samvat: 558,
        validTo: DateTime(2027, 1, 15),
        events: [
          CalendarEvent(
            id: 'e-past',
            date: DateTime(2027, 1, 13),
            titleEn: 'Past Day',
            titlePa: 'ਬੀਤਿਆ ਦਿਨ',
            type: CalendarEventType.historic,
            notify: false,
          ),
          CalendarEvent(
            id: 'e-14',
            date: DateTime(2027, 1, 14),
            titleEn: 'Sangrand',
            titlePa: 'ਸੰਗਰਾਂਦ',
            type: CalendarEventType.sangrand,
            notify: true,
          ),
          CalendarEvent(
            id: 'e-15',
            date: DateTime(2027, 1, 15),
            titleEn: 'Gurpurab',
            titlePa: 'ਗੁਰਪੁਰਬ',
            type: CalendarEventType.gurpurab,
            notify: true,
          ),
        ],
      );

  test('distinguishes never-loaded failure from loaded calendar on refresh failure', () async {
    var shouldFail = true;
    final ctrl = CalendarController(
      service: _FakeCalendarService(() async {
        if (shouldFail) return null;
        return CalendarLoadResult(
          calendar: buildSampleCalendar(),
          source: CalendarSource.remote,
        );
      }),
      nowProvider: () => DateTime(2027, 1, 14, 10, 0),
      autoLoad: false,
    );
    ctrl.onInit();

    await ctrl.load();
    expect(ctrl.error.value, isTrue);
    expect(ctrl.hasLoaded, isFalse);

    shouldFail = false;
    await ctrl.refreshCalendar();
    expect(ctrl.error.value, isFalse);
    expect(ctrl.hasLoaded, isTrue);

    shouldFail = true;
    await ctrl.refreshCalendar();
    expect(ctrl.error.value, isFalse);
    expect(ctrl.hasLoaded, isTrue);
    expect(ctrl.events.length, 2);

    ctrl.onClose();
  });

  test('updates today/tomorrow, filters past events, and marks expired after validTo on resume and midnight', () async {
    var now = DateTime(2027, 1, 14, 23, 59);
    final ctrl = CalendarController(
      service: _FakeCalendarService(() async => CalendarLoadResult(
            calendar: buildSampleCalendar(),
            source: CalendarSource.remote,
          )),
      nowProvider: () => now,
      autoLoad: false,
    );
    ctrl.onInit();
    await ctrl.load();

    expect(ctrl.today.value, DateTime(2027, 1, 14));
    expect(ctrl.expired.value, isFalse);
    expect(ctrl.events.map((e) => e.id).toList(), ['e-14', 'e-15']);
    expect(ctrl.nextEvent.value!.id, 'e-14');
    expect(formatCalendarRelativeDate(ctrl.events[0].date, ctrl.today.value), 'Today');
    expect(formatCalendarRelativeDate(ctrl.events[1].date, ctrl.today.value), 'Tomorrow');

    // Cross midnight to validTo (inclusive) -> still NOT expired, e-14 dropped, e-15 is Today.
    now = DateTime(2027, 1, 15, 0, 1);
    ctrl.didChangeAppLifecycleState(AppLifecycleState.resumed);

    expect(ctrl.today.value, DateTime(2027, 1, 15));
    expect(ctrl.expired.value, isFalse);
    expect(ctrl.events.map((e) => e.id).toList(), ['e-15']);
    expect(ctrl.nextEvent.value!.id, 'e-15');
    expect(formatCalendarRelativeDate(ctrl.nextEvent.value!.date, ctrl.today.value), 'Today');

    // Day after validTo -> expired, no upcoming events or nextEvent.
    now = DateTime(2027, 1, 16, 0, 1);
    ctrl.refreshDay();

    expect(ctrl.expired.value, isTrue);
    expect(ctrl.events, isEmpty);
    expect(ctrl.nextEvent.value, isNull);

    ctrl.onClose();
  });
}
