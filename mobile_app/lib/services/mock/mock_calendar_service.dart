import '../../models/calendar_event.dart';
import '../calendar_service.dart';

/// Local calendar fixtures covering every [CalendarEventType], anchored to
/// today so the data never expires and never touches Firebase.
class MockCalendarService extends CalendarService {
  MockCalendarService({DateTime Function()? nowProvider})
      : _now = nowProvider ?? DateTime.now,
        super();

  final DateTime Function() _now;

  @override
  Future<CalendarLoadResult?> fetchCalendar() async {
    final base = calendarDayOf(_now());
    DateTime atOffset(int days) => DateTime(base.year, base.month, base.day + days);

    final events = <CalendarEvent>[
      CalendarEvent(
        id: 'mock-past-event',
        date: atOffset(-2),
        titleEn: 'Past Historic Observance',
        titlePa: 'ਪਿਛਲਾ ਇਤਿਹਾਸਕ ਦਿਹਾੜਾ',
        type: CalendarEventType.historic,
        notify: false,
      ),
      CalendarEvent(
        id: 'mock-sangrand-today',
        date: atOffset(0),
        titleEn: 'Sangrand (Today)',
        titlePa: 'ਸੰਗਰਾਂਦ (ਅੱਜ)',
        type: CalendarEventType.sangrand,
        notify: true,
      ),
      CalendarEvent(
        id: 'mock-gurpurab-tomorrow',
        date: atOffset(1),
        titleEn: 'Parkash Gurpurab Sri Guru Har Rai Sahib Ji',
        titlePa: 'ਪ੍ਰਕਾਸ਼ ਗੁਰਪੁਰਬ ਸ੍ਰੀ ਗੁਰੂ ਹਰਿਰਾਇ ਸਾਹਿਬ ਜੀ',
        type: CalendarEventType.gurpurab,
        notify: true,
      ),
      CalendarEvent(
        id: 'mock-puranmashi',
        date: atOffset(5),
        titleEn: 'Puranmashi (Full Moon)',
        titlePa: 'ਪੂਰਨਮਾਸੀ',
        type: CalendarEventType.puranmashi,
        notify: false,
      ),
      CalendarEvent(
        id: 'mock-shaheedi',
        date: atOffset(12),
        titleEn: 'Shaheedi Diwas Observance',
        titlePa: 'ਸ਼ਹੀਦੀ ਦਿਹਾੜਾ',
        type: CalendarEventType.shaheedi,
        notify: true,
      ),
      CalendarEvent(
        id: 'mock-masya',
        date: atOffset(19),
        titleEn: 'Masya (New Moon)',
        titlePa: 'ਮੱਸਿਆ',
        type: CalendarEventType.masya,
        notify: false,
      ),
      CalendarEvent(
        id: 'mock-bhagat',
        date: atOffset(28),
        titleEn: 'Birth Anniversary of Bhagat Ravidas Ji',
        titlePa: 'ਜਨਮ ਦਿਹਾੜਾ ਭਗਤ ਰਵਿਦਾਸ ਜੀ',
        type: CalendarEventType.bhagat,
        notify: false,
      ),
      CalendarEvent(
        id: 'mock-historic',
        date: atOffset(40),
        titleEn: 'Saka Nankana Sahib',
        titlePa: 'ਸਾਕਾ ਨਨਕਾਣਾ ਸਾਹਿਬ',
        type: CalendarEventType.historic,
        notify: false,
      ),
    ];

    final calendar = SikhCalendar(
      schema: SikhCalendar.supportedSchema,
      samvat: 558,
      validTo: atOffset(120),
      events: events,
    );

    return CalendarLoadResult(
      calendar: calendar,
      source: CalendarSource.remote,
    );
  }
}
