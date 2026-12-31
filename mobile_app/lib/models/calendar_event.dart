/// Categories of Sikh calendar observances. Unknown values map to [generic].
enum CalendarEventType {
  gurpurab,
  shaheedi,
  sangrand,
  puranmashi,
  masya,
  bhagat,
  historic,
  generic;

  static CalendarEventType parse(Object? raw) {
    if (raw is! String) return CalendarEventType.generic;
    switch (raw.trim().toLowerCase()) {
      case 'gurpurab':
        return CalendarEventType.gurpurab;
      case 'shaheedi':
        return CalendarEventType.shaheedi;
      case 'sangrand':
        return CalendarEventType.sangrand;
      case 'puranmashi':
        return CalendarEventType.puranmashi;
      case 'masya':
        return CalendarEventType.masya;
      case 'bhagat':
        return CalendarEventType.bhagat;
      case 'historic':
        return CalendarEventType.historic;
      default:
        return CalendarEventType.generic;
    }
  }
}

final RegExp _isoDatePattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

/// Parses a `"YYYY-MM-DD"` string as a local calendar day without shifting by
/// time zone. Returns `null` for malformed or impossible dates (e.g.
/// `"2027-02-30"`).
DateTime? parseCalendarDate(Object? raw) {
  if (raw is! String) return null;
  final match = _isoDatePattern.firstMatch(raw.trim());
  if (match == null) return null;

  final year = int.tryParse(match.group(1)!);
  final month = int.tryParse(match.group(2)!);
  final day = int.tryParse(match.group(3)!);
  if (year == null || month == null || day == null) return null;
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;

  final date = DateTime(year, month, day);
  if (date.year != year || date.month != month || date.day != day) {
    return null;
  }
  return date;
}

/// Drops the time-of-day component, keeping the local calendar day.
DateTime calendarDayOf(DateTime dateTime) =>
    DateTime(dateTime.year, dateTime.month, dateTime.day);

/// Formats a calendar day as `"YYYY-MM-DD"`.
String formatCalendarDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

/// Whole-day difference (`to - from`) immune to DST hour shifts.
int calendarDaysBetween(DateTime from, DateTime to) {
  final a = DateTime.utc(from.year, from.month, from.day);
  final b = DateTime.utc(to.year, to.month, to.day);
  return b.difference(a).inDays;
}

/// A single Sikh calendar observance.
class CalendarEvent {
  const CalendarEvent({
    required this.id,
    required this.date,
    required this.titleEn,
    required this.titlePa,
    required this.type,
    required this.notify,
  });

  final String id;

  /// Always a local calendar day (`hour == 0, minute == 0`).
  final DateTime date;
  final String titleEn;
  final String titlePa;
  final CalendarEventType type;
  final bool notify;

  String get dateKey => formatCalendarDate(date);

  /// Localized title; falls back to the other language if one is missing.
  String titleFor(String languageCode) {
    if (languageCode == 'pa') {
      return titlePa.isNotEmpty ? titlePa : titleEn;
    }
    return titleEn.isNotEmpty ? titleEn : titlePa;
  }

  /// Parses one event row defensively. Returns `null` when required fields are
  /// invalid (empty id, impossible date, or both titles missing).
  static CalendarEvent? tryFromMap(Object? raw) {
    if (raw is! Map) return null;

    final rawId = raw['id'];
    if (rawId is! String || rawId.trim().isEmpty) return null;

    final date = parseCalendarDate(raw['date']);
    if (date == null) return null;

    final rawTitle = raw['title'];
    if (rawTitle is! Map) return null;

    final rawEn = rawTitle['en'];
    final rawPa = rawTitle['pa'];
    var titleEn = rawEn is String ? rawEn.trim() : '';
    var titlePa = rawPa is String ? rawPa.trim() : '';

    if (titleEn.isEmpty && titlePa.isEmpty) return null;
    if (titleEn.isEmpty) titleEn = titlePa;
    if (titlePa.isEmpty) titlePa = titleEn;

    return CalendarEvent(
      id: rawId.trim(),
      date: date,
      titleEn: titleEn,
      titlePa: titlePa,
      type: CalendarEventType.parse(raw['type']),
      notify: raw['notify'] == true,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'date': dateKey,
        'title': {
          'en': titleEn,
          'pa': titlePa,
        },
        'type': type.name,
        'notify': notify,
      };
}

/// Parsed `app_config/calendar` document.
class SikhCalendar {
  const SikhCalendar({
    required this.schema,
    required this.samvat,
    required this.validTo,
    required this.events,
  });

  static const int supportedSchema = 1;

  final int schema;
  final int? samvat;

  /// Inclusive last valid calendar day. Expired starts the day after [validTo].
  final DateTime? validTo;
  final List<CalendarEvent> events;

  /// Returns `null` when the document is malformed or uses an unsupported
  /// schema. Invalid individual event rows are skipped while valid rows stay.
  static SikhCalendar? tryFromMap(Object? raw) {
    if (raw is! Map) return null;

    final schema = raw['schema'];
    if (schema is! int || schema != supportedSchema) return null;

    final rawEvents = raw['events'];
    if (rawEvents is! List) return null;

    DateTime? validTo;
    if (raw['validTo'] != null) {
      validTo = parseCalendarDate(raw['validTo']);
      if (validTo == null) return null;
    }

    int? samvat;
    final rawSamvat = raw['samvat'];
    if (rawSamvat is int) {
      samvat = rawSamvat;
    } else if (rawSamvat is String) {
      samvat = int.tryParse(rawSamvat.trim());
    }

    final indexed = <(int, CalendarEvent)>[];
    for (var i = 0; i < rawEvents.length; i++) {
      final event = CalendarEvent.tryFromMap(rawEvents[i]);
      if (event != null) {
        indexed.add((i, event));
      }
    }

    indexed.sort((a, b) {
      final cmp = calendarDaysBetween(b.$2.date, a.$2.date);
      if (cmp != 0) return cmp;
      return a.$1.compareTo(b.$1);
    });

    return SikhCalendar(
      schema: schema,
      samvat: samvat,
      validTo: validTo,
      events: indexed.map((entry) => entry.$2).toList(growable: false),
    );
  }

  /// True strictly after [validTo] (inclusive).
  bool isExpiredOn(DateTime today) {
    final end = validTo;
    if (end == null) return false;
    return calendarDaysBetween(end, today) > 0;
  }

  /// Upcoming events including [today], sorted chronologically.
  List<CalendarEvent> upcomingFrom(DateTime today) {
    return events
        .where((event) => calendarDaysBetween(today, event.date) >= 0)
        .toList(growable: false);
  }

  Map<String, dynamic> toMap() => {
        'schema': schema,
        if (samvat != null) 'samvat': samvat,
        if (validTo != null) 'validTo': formatCalendarDate(validTo!),
        'events': events.map((e) => e.toMap()).toList(growable: false),
      };
}
