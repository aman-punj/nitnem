import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/calendar_controller.dart';
import '../controllers/language_controller.dart';
import '../controllers/mini_player_controller.dart';
import '../core/design_system/theme/sacred_art.dart';
import '../core/design_system/tokens/colors.dart';
import '../core/design_system/tokens/radius.dart';
import '../core/design_system/tokens/spacing.dart';
import '../core/design_system/tokens/typography.dart';
import '../core/design_system/widgets/sacred_app_bar.dart';
import '../core/design_system/widgets/sacred_loader.dart';
import '../models/calendar_event.dart';
import '../services/localization_service.dart';

bool _calendarPushInFlight = false;
Future<void>? _activeCalendarRouteFuture;

/// Opens [CalendarScreen], bringing an existing instance to the front if it is
/// beneath another route, and collapsing the expanded player without stopping
/// audio. Never stacks a duplicate calendar screen.
Future<void> openCalendarScreen() {
  // The app can stay in memory for days, so look for new dates on every open.
  if (Get.isRegistered<CalendarController>()) {
    unawaited(Get.find<CalendarController>().load());
  }
  if (Get.isRegistered<MiniPlayerController>()) {
    final player = Get.find<MiniPlayerController>();
    if (player.isExpanded.value) {
      player.collapse();
    }
  }
  // The real route, not Get.currentRoute: that keeps saying "/calendar" after
  // going back from the calendar to an open sheet.
  final open = CalendarScreen._route;
  if (open != null && open.isActive) {
    if (!open.isCurrent) {
      Get.until((route) => route == open || route.isFirst);
    }
    return Future<void>.value();
  }
  if (_calendarPushInFlight) {
    return _activeCalendarRouteFuture ?? Future<void>.value();
  }
  _calendarPushInFlight = true;
  final nav = Get.to<void>(
    () => const CalendarScreen(),
    routeName: CalendarScreen.routeName,
    // Checked above; GetX would compare with the same outdated currentRoute.
    preventDuplicates: false,
  );
  if (nav == null) {
    _calendarPushInFlight = false;
    return Future<void>.value();
  }
  final future = nav.whenComplete(() {
    _calendarPushInFlight = false;
    _activeCalendarRouteFuture = null;
  });
  _activeCalendarRouteFuture = future;
  return future;
}

/// Returns `"Today"`, `"Tomorrow"`, or the localized full date.
String formatCalendarRelativeDate(DateTime date, DateTime today) {
  final diff = calendarDaysBetween(today, date);
  if (diff == 0) return tr('date.today');
  if (diff == 1) return tr('date.tomorrow');
  return trDate(date);
}

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  static const String routeName = '/calendar';

  /// The route showing the calendar, if any.
  static ModalRoute<Object?>? _route;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  ModalRoute<Object?>? _ownRoute;
  late final CalendarController _ctrl;
  late final Worker _todayWorker;
  late final Worker _calendarWorker;
  late DateTime _displayedMonth;
  late DateTime _lastCurrentMonth;

  @override
  void initState() {
    super.initState();
    _ctrl = Get.find<CalendarController>();
    _lastCurrentMonth = _monthOf(_ctrl.today.value);
    _displayedMonth = _clampedMonth(_lastCurrentMonth, _ctrl.calendar.value, _ctrl.today.value);
    _todayWorker = ever<DateTime>(_ctrl.today, _onTodayChanged);
    _calendarWorker = ever<SikhCalendar?>(_ctrl.calendar, (_) => _clampDisplayedMonth());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != _ownRoute) {
      _ownRoute = route;
      CalendarScreen._route = route;
    }
  }

  @override
  void dispose() {
    _todayWorker.dispose();
    _calendarWorker.dispose();
    // A calendar opened again while this one was closing keeps its own route.
    if (CalendarScreen._route == _ownRoute) CalendarScreen._route = null;
    super.dispose();
  }

  static DateTime _monthOf(DateTime date) => DateTime(date.year, date.month);

  static (DateTime, DateTime) _monthRange(SikhCalendar? cal, DateTime today) {
    final currentMonth = _monthOf(today);
    if (cal == null) return (currentMonth, currentMonth);

    final firstEventMonth = cal.events.isNotEmpty
        ? _monthOf(cal.events.first.date)
        : currentMonth;
    final firstMonth = firstEventMonth.isBefore(currentMonth)
        ? firstEventMonth
        : currentMonth;

    final lastDate = cal.validTo ??
        (cal.events.isNotEmpty ? cal.events.last.date : today);
    final lastEventMonth = _monthOf(lastDate);
    final lastMonth = lastEventMonth.isAfter(currentMonth)
        ? lastEventMonth
        : currentMonth;

    return (firstMonth, lastMonth);
  }

  static DateTime _clampedMonth(
    DateTime month,
    SikhCalendar? cal,
    DateTime today,
  ) {
    final (firstMonth, lastMonth) = _monthRange(cal, today);
    if (month.isBefore(firstMonth)) return firstMonth;
    if (month.isAfter(lastMonth)) return lastMonth;
    return month;
  }

  void _onTodayChanged(DateTime newToday) {
    if (!mounted) return;
    final newCurrentMonth = _monthOf(newToday);
    final oldCurrentMonth = _lastCurrentMonth;
    _lastCurrentMonth = newCurrentMonth;

    var next = _displayedMonth;
    if (newCurrentMonth != oldCurrentMonth && next == oldCurrentMonth) {
      next = newCurrentMonth;
    }
    next = _clampedMonth(next, _ctrl.calendar.value, newToday);
    if (next != _displayedMonth) {
      setState(() => _displayedMonth = next);
    }
  }

  void _clampDisplayedMonth() {
    if (!mounted) return;
    final next = _clampedMonth(_displayedMonth, _ctrl.calendar.value, _ctrl.today.value);
    if (next != _displayedMonth) {
      setState(() => _displayedMonth = next);
    }
  }

  void _changeMonth(int delta) {
    final cal = _ctrl.calendar.value;
    final today = _ctrl.today.value;
    final shown = _clampedMonth(_displayedMonth, cal, today);
    final candidate = DateTime(shown.year, shown.month + delta);
    final clamped = _clampedMonth(candidate, cal, today);
    if (clamped != _displayedMonth) {
      setState(() => _displayedMonth = clamped);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final ctrl = _ctrl;

    return Scaffold(
      backgroundColor: c.backgroundPrimary,
      appBar: SacredDsAppBar(
        title: tr('calendar.title'),
        appBarStyle: SacredTypography.headlineMd.copyWith(
          color: c.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
      body: Obx(() {
        final lang = Get.isRegistered<LanguageController>()
            ? Get.find<LanguageController>().currentLang.value
            : LocalizationService.languageCode;
        final isLoading = ctrl.loading.value;
        final hasError = ctrl.error.value;
        final cal = ctrl.calendar.value;
        final isExpired = ctrl.expired.value;
        final today = ctrl.today.value;

        if (isLoading && cal == null) {
          return SacredLoader(text: tr('calendar.loading'));
        }

        if (hasError && cal == null) {
          return RefreshIndicator(
            color: c.primaryAccent,
            onRefresh: ctrl.refreshCalendar,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(SacredSpacing.marginMobile),
              children: [
                const SizedBox(height: SacredSpacing.lg),
                _StatusMessage(
                  icon: Icons.cloud_off_rounded,
                  message: tr('calendar.error_body'),
                  actionLabel: tr('common.retry'),
                  onAction: ctrl.refreshCalendar,
                ),
              ],
            ),
          );
        }

        if (cal == null || isExpired || cal.events.isEmpty) {
          return RefreshIndicator(
            color: c.primaryAccent,
            onRefresh: ctrl.refreshCalendar,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(SacredSpacing.marginMobile),
              children: [
                const SizedBox(height: SacredSpacing.lg),
                _StatusMessage(
                  icon: Icons.event_note_rounded,
                  message: tr('calendar.coming_soon'),
                ),
                if (cal != null) ...[
                  const SizedBox(height: SacredSpacing.md),
                  _SourceLine(samvat: cal.samvat),
                ],
              ],
            ),
          );
        }

        final (firstMonth, lastMonth) = _monthRange(cal, today);
        final shownMonth = _clampedMonth(_displayedMonth, cal, today);
        final canGoPrevious = shownMonth.isAfter(firstMonth);
        final canGoNext = shownMonth.isBefore(lastMonth);

        final monthEvents = cal.events
            .where(
              (event) =>
                  event.date.year == shownMonth.year &&
                  event.date.month == shownMonth.month,
            )
            .toList(growable: false);

        return RefreshIndicator(
          color: c.primaryAccent,
          onRefresh: ctrl.refreshCalendar,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(
              SacredSpacing.marginMobile,
              SacredSpacing.md,
              SacredSpacing.marginMobile,
              SacredSpacing.xl,
            ),
            children: [
              _MonthCalendarPanel(
                month: shownMonth,
                today: today,
                events: monthEvents,
                languageCode: lang,
                canGoPrevious: canGoPrevious,
                canGoNext: canGoNext,
                onPrevious: () => _changeMonth(-1),
                onNext: () => _changeMonth(1),
              ),
              const SizedBox(height: SacredSpacing.gutter),
              if (monthEvents.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: SacredSpacing.md),
                  child: Text(
                    tr('calendar.no_events_month'),
                    textAlign: TextAlign.center,
                    style: SacredTypography.bodyMd.copyWith(
                      color: c.textSecondary,
                    ),
                  ),
                )
              else
                for (final event in monthEvents) ...[
                  _CalendarEventCard(
                    event: event,
                    today: today,
                    languageCode: lang,
                  ),
                  const SizedBox(height: SacredSpacing.sm),
                ],
              _SourceLine(samvat: cal.samvat),
            ],
          ),
        );
      }),
    );
  }
}

class _MonthCalendarPanel extends StatelessWidget {
  const _MonthCalendarPanel({
    required this.month,
    required this.today,
    required this.events,
    required this.languageCode,
    required this.canGoPrevious,
    required this.canGoNext,
    required this.onPrevious,
    required this.onNext,
  });

  final DateTime month;
  final DateTime today;
  final List<CalendarEvent> events;
  final String languageCode;
  final bool canGoPrevious;
  final bool canGoNext;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final art = SacredArt.maybeOf(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final accentText = art != null && isLight ? art.highlight : c.primaryAccent;

    final eventsByDay = <int, List<CalendarEvent>>{};
    for (final event in events) {
      eventsByDay.putIfAbsent(event.date.day, () => []).add(event);
    }

    final firstDay = DateTime(month.year, month.month, 1);
    final leadingBlanks = firstDay.weekday - 1;
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final todayDate = DateTime(today.year, today.month, today.day);
    final rowCount = ((leadingBlanks + daysInMonth) / 7).ceil();

    return Container(
      padding: const EdgeInsets.all(SacredSpacing.gutter),
      decoration: BoxDecoration(
        color: art == null ? c.surfaceContainerLow : null,
        gradient: art?.panelGradient,
        borderRadius: BorderRadius.circular(SacredRadius.lg),
        border: Border.all(
          color: art != null ? art.cardBorder : c.borderGold,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                onPressed: canGoPrevious ? onPrevious : null,
                tooltip: tr('calendar.previous_month'),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: Icon(
                  Icons.chevron_left_rounded,
                  color: canGoPrevious
                      ? c.textSecondary
                      : c.textSecondary.withValues(alpha: 0.25),
                ),
              ),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    '${tr('date.month.${month.month}')} ${month.year}',
                    textAlign: TextAlign.center,
                    style: SacredTypography.bodyMd.copyWith(
                      color: accentText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              IconButton(
                onPressed: canGoNext ? onNext : null,
                tooltip: tr('calendar.next_month'),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: Icon(
                  Icons.chevron_right_rounded,
                  color: canGoNext
                      ? c.textSecondary
                      : c.textSecondary.withValues(alpha: 0.25),
                ),
              ),
            ],
          ),
          const SizedBox(height: SacredSpacing.sm),
          Row(
            children: List.generate(
              7,
              (index) => Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        tr('date.weekday_letter.${index + 1}'),
                        style: SacredTypography.labelSm.copyWith(
                          color: c.textSecondary,
                          letterSpacing: languageCode == 'en' ? null : 0,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: SacredSpacing.xs),
          for (var row = 0; row < rowCount; row++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: List.generate(7, (col) {
                  final dayNum = row * 7 + col - leadingBlanks + 1;
                  if (dayNum < 1 || dayNum > daysInMonth) {
                    return const Expanded(child: SizedBox(height: 34));
                  }
                  final date = DateTime(month.year, month.month, dayNum);
                  return Expanded(
                    child: Center(
                      child: _DayCell(
                        date: date,
                        isToday: date == todayDate,
                        events: eventsByDay[dayNum] ?? const [],
                        languageCode: languageCode,
                        accentText: accentText,
                      ),
                    ),
                  );
                }),
              ),
            ),
        ],
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.isToday,
    required this.events,
    required this.languageCode,
    required this.accentText,
  });

  final DateTime date;
  final bool isToday;
  final List<CalendarEvent> events;
  final String languageCode;
  final Color accentText;

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final art = SacredArt.maybeOf(context);
    final hasEvent = events.isNotEmpty;
    final hasReminder = events.any((event) => event.notify);

    final Color textColor = hasReminder
        ? (art?.onAccent ?? c.onPrimary)
        : hasEvent
            ? c.textPrimary
            : isToday
                ? accentText
                : c.textPrimary;

    final semanticParts = <String>[
      if (isToday) tr('date.today'),
      trDate(date),
      for (final event in events) event.titleFor(languageCode),
    ];

    final number = Padding(
      padding: const EdgeInsets.all(2),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '${date.day}',
          style: SacredTypography.bodySm.copyWith(
            color: textColor,
            fontWeight: hasEvent || isToday ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    );

    BoxDecoration? fillDecoration;
    if (hasReminder) {
      fillDecoration = BoxDecoration(
        color: art == null ? c.primaryAccent : null,
        gradient: art?.accentGradient,
        shape: BoxShape.circle,
      );
    } else if (hasEvent) {
      fillDecoration = BoxDecoration(
        color: c.primaryAccent.withValues(alpha: 0.16),
        shape: BoxShape.circle,
        border: isToday
            ? null
            : Border.all(
                color: c.primaryAccent.withValues(alpha: 0.55),
                width: 1,
              ),
      );
    }

    final Widget cell;
    if (isToday && hasEvent) {
      // Gap keeps the ring legible against strong gold fills in every theme.
      cell = Container(
        width: 34,
        height: 34,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: accentText, width: 1.5),
        ),
        child: Container(
          decoration: fillDecoration,
          alignment: Alignment.center,
          child: number,
        ),
      );
    } else {
      cell = Container(
        width: 34,
        height: 34,
        decoration: fillDecoration ??
            BoxDecoration(
              shape: BoxShape.circle,
              border: isToday
                  ? Border.all(color: accentText, width: 1.5)
                  : null,
            ),
        alignment: Alignment.center,
        child: number,
      );
    }

    return Semantics(
      container: true,
      label: semanticParts.join(', '),
      excludeSemantics: true,
      child: cell,
    );
  }
}

class _CalendarEventCard extends StatelessWidget {
  const _CalendarEventCard({
    required this.event,
    required this.today,
    required this.languageCode,
  });

  final CalendarEvent event;
  final DateTime today;
  final String languageCode;

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final isToday = calendarDaysBetween(today, event.date) == 0;
    final title = event.titleFor(languageCode);
    final weekday = tr('date.weekday_short.${event.date.weekday}');
    final dateText = '$weekday, ${trDate(event.date)}';
    final typeLabel = tr('calendar.type.${event.type.name}');

    final borderColor = isToday
        ? c.primaryAccent
        : event.notify
            ? c.primaryAccent.withValues(alpha: 0.55)
            : c.borderGold.withValues(alpha: 0.2);

    final semanticParts = <String>[
      if (isToday) tr('date.today'),
      dateText,
      typeLabel,
      if (event.notify) tr('calendar.reminder_day'),
      title,
    ];

    return Semantics(
      container: true,
      label: semanticParts.join(', '),
      // The label already says it all; without this it is read twice.
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.all(SacredSpacing.gutter),
        decoration: BoxDecoration(
          color: isToday
              ? c.primaryAccent.withValues(alpha: 0.08)
              : c.surfaceContainerLow,
          borderRadius: BorderRadius.circular(SacredRadius.md),
          border: Border.all(
            color: borderColor,
            width: isToday ? 1.5 : event.notify ? 1.2 : 0.8,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: SacredSpacing.base,
              runSpacing: SacredSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (isToday)
                  _Badge(
                    icon: Icons.today_rounded,
                    label: tr('date.today'),
                    backgroundColor: c.primaryContainer,
                    foregroundColor: c.onPrimaryContainer,
                    borderColor: c.primaryAccent,
                  ),
                Text(
                  dateText,
                  style: SacredTypography.meta.copyWith(
                    color: isToday ? c.textPrimary : c.textSecondary,
                    fontWeight: isToday ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
                _Badge(
                  icon: _iconForType(event.type),
                  label: typeLabel,
                  backgroundColor: c.surfaceContainerHigh,
                  foregroundColor: c.textPrimary,
                ),
                if (event.notify)
                  _Badge(
                    icon: Icons.notifications_active_rounded,
                    label: tr('calendar.reminder_day'),
                    backgroundColor: c.primaryAccent.withValues(alpha: 0.16),
                    foregroundColor: c.textPrimary,
                    borderColor: c.primaryAccent.withValues(alpha: 0.45),
                  ),
              ],
            ),
            const SizedBox(height: SacredSpacing.base),
            Text(
              title,
              style: SacredTypography.bodyMd.copyWith(
                color: c.textPrimary,
                fontWeight: (isToday || event.notify)
                    ? FontWeight.w600
                    : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  IconData _iconForType(CalendarEventType type) {
    switch (type) {
      case CalendarEventType.gurpurab:
        return Icons.auto_awesome_rounded;
      case CalendarEventType.shaheedi:
        return Icons.local_fire_department_rounded;
      case CalendarEventType.sangrand:
        return Icons.calendar_today_rounded;
      case CalendarEventType.puranmashi:
        return Icons.brightness_5_rounded;
      case CalendarEventType.masya:
        return Icons.dark_mode_rounded;
      case CalendarEventType.bhagat:
        return Icons.menu_book_rounded;
      case CalendarEventType.historic:
        return Icons.history_edu_rounded;
      case CalendarEventType.generic:
        return Icons.event_rounded;
    }
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    this.borderColor,
  });

  final IconData icon;
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: SacredSpacing.base,
        vertical: SacredSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(SacredRadius.full),
        border: borderColor != null ? Border.all(color: borderColor!) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: foregroundColor),
          const SizedBox(width: SacredSpacing.xs),
          Flexible(
            child: Text(
              label,
              style: SacredTypography.labelSm.copyWith(
                color: foregroundColor,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SourceLine extends StatelessWidget {
  const _SourceLine({required this.samvat});

  final int? samvat;

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final text = samvat != null
        ? tr('calendar.source_samvat', {'samvat': samvat!})
        : tr('calendar.source');

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: SacredSpacing.sm),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: SacredTypography.meta.copyWith(
          color: c.textSecondary,
        ),
      ),
    );
  }
}

class _StatusMessage extends StatelessWidget {
  const _StatusMessage({
    required this.icon,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 40, color: c.primaryAccent),
        const SizedBox(height: SacredSpacing.sm),
        Text(
          message,
          textAlign: TextAlign.center,
          style: SacredTypography.bodyMd.copyWith(
            color: c.textSecondary,
          ),
        ),
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(height: SacredSpacing.md),
          FilledButton(
            onPressed: onAction,
            style: FilledButton.styleFrom(
              backgroundColor: c.primaryAccent,
              foregroundColor: c.onPrimary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(SacredRadius.md),
              ),
            ),
            child: Text(actionLabel!),
          ),
        ],
      ],
    );
  }
}
