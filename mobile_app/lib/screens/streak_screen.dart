import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/home_controller.dart';
import '../controllers/streak_controller.dart';
import '../core/design_system/theme/sacred_art.dart';
import '../core/design_system/tokens/colors.dart';
import '../core/design_system/tokens/radius.dart';
import '../core/design_system/tokens/spacing.dart';
import '../core/design_system/tokens/typography.dart';
import '../core/design_system/widgets/sacred_app_bar.dart';
import '../core/design_system/widgets/sacred_arches.dart';
import '../services/localization_service.dart';

class StreakScreen extends StatefulWidget {
  const StreakScreen({super.key});

  @override
  State<StreakScreen> createState() => _StreakScreenState();
}

class _StreakScreenState extends State<StreakScreen> {
  late DateTime _displayedMonth;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _displayedMonth = DateTime(now.year, now.month);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && Get.isRegistered<StreakController>()) {
        Get.find<StreakController>().refreshForToday();
      }
    });
  }

  void _previousMonth() {
    setState(() {
      _displayedMonth = DateTime(_displayedMonth.year, _displayedMonth.month - 1);
    });
  }

  void _nextMonth() {
    final now = DateTime.now();
    final currentMonth = DateTime(now.year, now.month);
    if (_displayedMonth.isBefore(currentMonth)) {
      setState(() {
        _displayedMonth = DateTime(_displayedMonth.year, _displayedMonth.month + 1);
      });
    }
  }

  String _resolvePrayerTitle(String id) {
    if (Get.isRegistered<HomeController>()) {
      final items = Get.find<HomeController>().contentItems;
      final lang = LocalizationService.languageCode;
      for (final item in items) {
        if (item.id == id) {
          final localized = item.titles.getForLanguage(lang);
          return localized.isNotEmpty ? localized : item.titles.en;
        }
      }
    }
    return id
        .split(RegExp(r'[-_]'))
        .where((part) => part.isNotEmpty)
        .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
        .join(' ');
  }

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final art = SacredArt.maybeOf(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final accentText = art != null && isLight ? art.highlight : c.primaryAccent;
    final streakCtrl = Get.find<StreakController>();

    final scaffold = Scaffold(
      backgroundColor: art != null ? Colors.transparent : c.backgroundPrimary,
      appBar: SacredDsAppBar(
        title: tr('streak.title'),
        transparent: art != null,
        appBarStyle: SacredTypography.headlineMd.copyWith(
          color: art != null ? c.textPrimary : c.primary,
          fontWeight: FontWeight.w600,
        ),
      ),
      body: Obx(() {
        final streak = streakCtrl.currentStreak.value;
        final best = streakCtrl.bestStreak.value;
        final total = streakCtrl.totalCompletions.value;
        final isDoneToday = streakCtrl.isCompletedToday.value;
        final todayIds = streakCtrl.todayCompletedPrayerIds;

        final now = DateTime.now();
        final canGoNext = _displayedMonth.isBefore(DateTime(now.year, now.month));
        final activeInMonth = streakCtrl.completedDaysInMonth(
          _displayedMonth.year,
          _displayedMonth.month,
        );

        final hero = art != null
            ? StreakArches(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$streak',
                      textAlign: TextAlign.center,
                      style: SacredTypography.displayLg.copyWith(
                        color: art.onGlow,
                        fontSize: 48,
                        fontWeight: FontWeight.w600,
                        height: 1.05,
                        letterSpacing: 0,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tr(streak == 1
                          ? 'streak.day_streak'
                          : 'streak.days_streak'),
                      textAlign: TextAlign.center,
                      style: SacredTypography.bodyMd.copyWith(
                        color: art.onGlow,
                        fontWeight: FontWeight.w600,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      isDoneToday
                          ? tr('streak.done_today')
                          : tr('streak.pending_today'),
                      textAlign: TextAlign.center,
                      style: SacredTypography.bodySm.copyWith(
                        color: art.onGlow,
                        fontWeight: FontWeight.w600,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              )
            : Column(
                children: [
                  Container(
                    width: 80,
                    height: 80,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isDoneToday
                          ? c.primaryAccent.withValues(alpha: 0.14)
                          : c.surfaceContainerLow,
                      border: Border.all(
                        color: isDoneToday ? c.primaryAccent : c.borderGold,
                        width: 1.5,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$streak',
                      style: SacredTypography.headlineLg.copyWith(
                        color: c.primaryAccent,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: SacredSpacing.sm),
                  Text(
                    tr(streak == 1 ? 'streak.day_streak' : 'streak.days_streak'),
                    style: SacredTypography.headlineMd.copyWith(
                      color: c.textPrimary,
                    ),
                  ),
                  const SizedBox(height: SacredSpacing.xs),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (isDoneToday) ...[
                        Icon(
                          Icons.check_rounded,
                          size: 15,
                          color: c.primaryAccent,
                        ),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        isDoneToday
                            ? tr('streak.done_today')
                            : tr('streak.pending_today'),
                        style: SacredTypography.bodySm.copyWith(
                          color:
                              isDoneToday ? c.primaryAccent : c.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ],
              );

        final contentPadding = EdgeInsets.symmetric(
          horizontal: SacredSpacing.marginMobile,
          vertical: art != null ? SacredSpacing.sm : SacredSpacing.md,
        );

        final bodyCards = [
          // Quiet stats row
          Row(
            children: [
              Expanded(
                child: _StatCard(
                  label: tr('streak.best'),
                  value: trCount('streak.days', best),
                  c: c,
                  art: art,
                ),
              ),
              const SizedBox(width: SacredSpacing.sm),
              Expanded(
                child: _StatCard(
                  label: tr('streak.total_banis'),
                  value: '$total',
                  c: c,
                  art: art,
                ),
              ),
            ],
          ),

          const SizedBox(height: SacredSpacing.gutter),

          // Month calendar
          Container(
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
                      onPressed: _previousMonth,
                      icon: Icon(
                        Icons.chevron_left_rounded,
                        color: c.textSecondary,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                    Expanded(
                      child: Text(
                        '${tr('date.month.${_displayedMonth.month}')} ${_displayedMonth.year}',
                        textAlign: TextAlign.center,
                        style: SacredTypography.bodyMd.copyWith(
                          color: accentText,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: canGoNext ? _nextMonth : null,
                      icon: Icon(
                        Icons.chevron_right_rounded,
                        color: canGoNext
                            ? c.textSecondary
                            : c.textSecondary.withValues(alpha: 0.25),
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                const SizedBox(height: SacredSpacing.xs),
                Text(
                  trCount('streak.days_this_month', activeInMonth),
                  style: SacredTypography.meta.copyWith(color: c.textSecondary),
                ),
                const SizedBox(height: SacredSpacing.sm),
                Row(
                  children: List.generate(
                        7,
                        (index) => Expanded(
                          child: Center(
                            child: Text(
                              tr('date.weekday_letter.${index + 1}'),
                              style: SacredTypography.labelSm.copyWith(
                                color: c.textSecondary,
                                letterSpacing:
                                    LocalizationService.languageCode == 'en'
                                        ? null
                                        : 0,
                              ),
                            ),
                          ),
                        ),
                      ),
                ),
                const SizedBox(height: SacredSpacing.xs),
                _buildMonthGrid(context, c, art, accentText, streakCtrl, now),
              ],
            ),
          ),

          const SizedBox(height: SacredSpacing.gutter),

          // Completed today card
          Container(
            padding: const EdgeInsets.all(SacredSpacing.gutter),
            decoration: BoxDecoration(
              color: art == null ? c.surfaceContainerLow : null,
              gradient: art?.panelGradient,
              borderRadius: BorderRadius.circular(SacredRadius.md),
              border: Border.all(
                color: art != null ? art.cardBorder : c.borderSoft,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tr('streak.completed_today_heading'),
                  style: SacredTypography.meta.copyWith(
                    color: c.textSecondary,
                  ),
                ),
                const SizedBox(height: SacredSpacing.xs),
                if (todayIds.isEmpty)
                  Text(
                    tr('streak.none_yet'),
                    style: SacredTypography.bodyMd.copyWith(
                      color: c.textSecondary,
                    ),
                  )
                else
                  ...todayIds.map(
                    (id) => Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(
                        children: [
                          Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: accentText,
                          ),
                          const SizedBox(width: SacredSpacing.xs),
                          Expanded(
                            child: Text(
                              _resolvePrayerTitle(id),
                              style: SacredTypography.bodyMd.copyWith(
                                color: c.textPrimary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ];

        if (art != null) {
          return ListView(
            padding: EdgeInsets.zero,
            children: [
              hero,
              Padding(
                padding: contentPadding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: bodyCards,
                ),
              ),
            ],
          );
        }

        return ListView(
          padding: contentPadding,
          children: [
            hero,
            const SizedBox(height: SacredSpacing.md),
            ...bodyCards,
          ],
        );
      }),
    );

    if (art != null) {
      return DecoratedBox(
        decoration: BoxDecoration(gradient: art.pageGradient),
        child: scaffold,
      );
    }
    return scaffold;
  }

  Widget _buildMonthGrid(
    BuildContext context,
    SacredColors c,
    SacredArt? art,
    Color accentText,
    StreakController streakCtrl,
    DateTime now,
  ) {
    final year = _displayedMonth.year;
    final month = _displayedMonth.month;
    final firstDay = DateTime(year, month, 1);
    final leadingBlanks = firstDay.weekday - 1;
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final todayDate = DateTime(now.year, now.month, now.day);

    final totalCells = leadingBlanks + daysInMonth;
    final rowCount = (totalCells / 7).ceil();

    return Column(
      children: List.generate(rowCount, (row) {
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: List.generate(7, (col) {
              final cellIndex = row * 7 + col;
              final dayNum = cellIndex - leadingBlanks + 1;
              if (dayNum < 1 || dayNum > daysInMonth) {
                return const Expanded(child: SizedBox(height: 34));
              }

              final date = DateTime(year, month, dayNum);
              final isCompleted = streakCtrl.isDateCompleted(date);
              final isToday = date == todayDate;
              final isFuture = date.isAfter(todayDate);

              final Color bgColor = isCompleted ? c.primaryAccent : Colors.transparent;
              final Color textColor = isCompleted
                  ? (art?.onAccent ?? c.onPrimary)
                  : isToday
                      ? accentText
                      : isFuture
                          ? c.textSecondary.withValues(alpha: 0.35)
                          : c.textSecondary;

              return Expanded(
                child: Center(
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: isCompleted && art != null ? null : bgColor,
                      gradient: isCompleted && art != null
                          ? art.accentGradient
                          : null,
                      shape: BoxShape.circle,
                      border: isToday && !isCompleted
                          ? Border.all(color: accentText, width: 1)
                          : null,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$dayNum',
                      style: SacredTypography.bodySm.copyWith(
                        color: textColor,
                        fontWeight: isCompleted || isToday
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
        );
      }),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.c,
    this.art,
  });

  final String label;
  final String value;
  final SacredColors c;
  final SacredArt? art;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: SacredSpacing.gutter,
        vertical: SacredSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: art == null ? c.surfaceContainerLow : null,
        gradient: art?.panelGradient,
        borderRadius: BorderRadius.circular(SacredRadius.md),
        border: Border.all(
          color: art?.cardBorder ?? c.borderSoft,
        ),
      ),
      child: Column(
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            style: SacredTypography.meta.copyWith(color: c.textSecondary),
          ),
          const SizedBox(height: SacredSpacing.xs),
          Text(
            value,
            style: SacredTypography.bodyLg.copyWith(
              color: c.textPrimary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
