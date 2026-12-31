import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/calendar_controller.dart';
import '../controllers/language_controller.dart';
import '../controllers/mini_player_controller.dart';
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
    // A calendar opened again while this one was closing keeps its own route.
    if (CalendarScreen._route == _ownRoute) CalendarScreen._route = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final ctrl = Get.find<CalendarController>();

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
        final upcoming = ctrl.events.toList(growable: false);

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

        if (cal == null || isExpired || upcoming.isEmpty) {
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

        final grouped = _groupByMonth(upcoming);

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
              for (final group in grouped) ...[
                _MonthHeader(year: group.year, month: group.month),
                const SizedBox(height: SacredSpacing.base),
                for (final event in group.events) ...[
                  _CalendarEventCard(
                    event: event,
                    today: today,
                    languageCode: lang,
                  ),
                  const SizedBox(height: SacredSpacing.sm),
                ],
                const SizedBox(height: SacredSpacing.sm),
              ],
              _SourceLine(samvat: cal.samvat),
            ],
          ),
        );
      }),
    );
  }

  List<_MonthGroup> _groupByMonth(List<CalendarEvent> events) {
    final groups = <_MonthGroup>[];
    for (final event in events) {
      if (groups.isEmpty ||
          groups.last.year != event.date.year ||
          groups.last.month != event.date.month) {
        groups.add(_MonthGroup(
          year: event.date.year,
          month: event.date.month,
          events: [event],
        ));
      } else {
        groups.last.events.add(event);
      }
    }
    return groups;
  }
}

class _MonthGroup {
  _MonthGroup({
    required this.year,
    required this.month,
    required this.events,
  });

  final int year;
  final int month;
  final List<CalendarEvent> events;
}

class _MonthHeader extends StatelessWidget {
  const _MonthHeader({
    required this.year,
    required this.month,
  });

  final int year;
  final int month;

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final label = '${tr('date.month.$month')} $year';
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.only(top: SacredSpacing.xs),
        child: Text(
          label,
          style: SacredTypography.headlineLgMobile.copyWith(
            color: c.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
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
