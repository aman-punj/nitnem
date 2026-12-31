import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';

import '../../../controllers/calendar_controller.dart';
import '../../../controllers/home_controller.dart';
import '../../../controllers/hukamnama_controller.dart';
import '../../../controllers/language_controller.dart';
import '../../../controllers/streak_controller.dart';
import '../../../models/content_item.dart';
import '../../../models/hukamnama_model.dart';
import '../../../screens/calendar_screen.dart';
import '../../../screens/hukamnama_screen.dart';
import '../../../screens/notifications_settings_screen.dart';
import '../../../controllers/settings_controller.dart';
import '../../../screens/settings_screen.dart';
import '../../../screens/shabads_listing_screen.dart';
import '../../../screens/streak_screen.dart';
import '../../../services/localization_service.dart';
import '../tokens/colors.dart';
import '../tokens/radius.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';

/// Slide-out spiritual hub drawer for Bani Sagar (Streak, Today's Bani
/// completion, Hukamnama Sahib, and quick navigation to Reminders & Settings).
class SacredHomeDrawer extends StatelessWidget {
  const SacredHomeDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final now = DateTime.now();
    final drawerWidth =
        (MediaQuery.sizeOf(context).width * 0.80).clamp(276.0, 324.0);

    return Drawer(
      width: drawerWidth,
      backgroundColor: c.backgroundPrimary,
      surfaceTintColor: Colors.transparent,
      elevation: 16,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(
          right: Radius.circular(SacredRadius.xl),
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            right: BorderSide(
              color: c.borderGold.withValues(alpha: 0.16),
              width: 1,
            ),
          ),
        ),
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(context, c),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    SacredSpacing.gutter,
                    0,
                    SacredSpacing.gutter,
                    SacredSpacing.sm,
                  ),
                  children: [
                    if (Get.isRegistered<StreakController>()) ...[
                      _DrawerStreakCard(now: now),
                      const SizedBox(height: 10),
                    ],
                    if (Get.isRegistered<HukamnamaController>()) ...[
                      const _DrawerHukamnamaCard(),
                      const SizedBox(height: 10),
                    ],
                    if (Get.isRegistered<HomeController>()) ...[
                      const _DrawerShabadCard(),
                      const SizedBox(height: 10),
                    ],
                    if (Get.isRegistered<CalendarController>())
                      const _DrawerCalendarCard(),
                  ],
                ),
              ),
              _buildFooterLinks(context, c),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, SacredColors c) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        SacredSpacing.gutter,
        SacredSpacing.base,
        SacredSpacing.gutter,
        SacredSpacing.sm,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 34,
            height: 34,
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(SacredRadius.sm),
              color: c.surfaceContainerLow,
              border: Border.all(
                color: c.borderGold.withValues(alpha: 0.25),
              ),
            ),
            child: Image.asset(
              'assets/images/bani_sagar_logo.png',
              fit: BoxFit.contain,
              color: isDark ? null : c.primaryAccent,
              colorBlendMode: isDark ? null : BlendMode.srcATop,
              errorBuilder: (context, error, stackTrace) => Icon(
                Icons.spa_rounded,
                color: c.primaryAccent,
                size: 18,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              tr('common.app_name'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: SacredTypography.headlineLgMobile.copyWith(
                color: c.primary,
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: SacredSpacing.base),
          InkWell(
            borderRadius: BorderRadius.circular(SacredRadius.full),
            onTap: () => Navigator.of(context).pop(),
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.surfaceContainerLow,
              ),
              child: Icon(
                Icons.close_rounded,
                color: c.textSecondary,
                size: 17,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFooterLinks(BuildContext context, SacredColors c) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        SacredSpacing.gutter,
        SacredSpacing.xs,
        SacredSpacing.gutter,
        SacredSpacing.base,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: 1,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Colors.transparent,
                  c.borderGold.withValues(alpha: 0.22),
                  Colors.transparent,
                ],
              ),
            ),
          ),
          const SizedBox(height: SacredSpacing.xs),
          _DrawerNavItem(
            iconAsset: 'assets/icons/ic_bell.svg',
            label: tr('drawer.reminders'),
            onTap: () {
              Navigator.of(context).pop();
              Get.to(() => const NotificationsSettingsScreen());
            },
          ),
          _DrawerNavItem(
            iconAsset: 'assets/icons/ic_settings_sacred.svg',
            label: tr('drawer.settings'),
            onTap: () {
              Navigator.of(context).pop();
              if (Get.isRegistered<SettingsController>()) {
                Get.find<SettingsController>().refreshStorageUsage();
              }
              Get.to(() => const SettingsScreen());
            },
          ),
        ],
      ),
    );
  }
}

class _DrawerNavItem extends StatelessWidget {
  const _DrawerNavItem({
    required this.iconAsset,
    required this.label,
    required this.onTap,
  });

  final String iconAsset;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(SacredRadius.md),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: SacredSpacing.base,
            vertical: 8,
          ),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: c.primaryAccent.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(SacredRadius.sm),
                ),
                child: SvgPicture.asset(
                  iconAsset,
                  colorFilter:
                      ColorFilter.mode(c.primaryAccent, BlendMode.srcIn),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: SacredTypography.bodyMd.copyWith(
                    color: c.textPrimary,
                    fontWeight: FontWeight.w500,
                    fontSize: 14,
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: c.textSecondary,
                size: 18,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DrawerStreakCard extends StatelessWidget {
  const _DrawerStreakCard({required this.now});

  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final streakCtrl = Get.find<StreakController>();

    return Obx(() {
      final streak = streakCtrl.currentStreak.value;
      final todayIds = streakCtrl.todayCompletedPrayerIds;

      int totalPrayers = 0;
      int completedTodayCount = todayIds.length;
      if (Get.isRegistered<HomeController>()) {
        final prayers = Get.find<HomeController>()
            .contentItems
            .where((item) => item.enabled && item.type == ContentType.prayer)
            .toList();
        if (prayers.isNotEmpty) {
          totalPrayers = prayers.length;
          completedTodayCount =
              prayers.where((p) => todayIds.contains(p.id)).length;
        }
      }

      final completionLabel = totalPrayers > 0
          ? tr('drawer.today_progress', {
              'done': completedTodayCount,
              'total': totalPrayers,
            })
          : trCount('drawer.today_banis', completedTodayCount);

      final progress = totalPrayers > 0
          ? (completedTodayCount / totalPrayers).clamp(0.0, 1.0)
          : (completedTodayCount > 0 ? 1.0 : 0.0);

      final monday = DateTime(now.year, now.month, now.day - (now.weekday - 1));

      return Material(
        color: c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(SacredRadius.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(SacredRadius.lg),
          onTap: () {
            Navigator.of(context).pop();
            Get.to(() => const StreakScreen());
          },
          child: Container(
            padding: const EdgeInsets.all(SacredSpacing.sm),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(SacredRadius.md),
              border: Border.all(
                color: c.borderGold.withValues(alpha: 0.28),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: c.primaryAccent.withValues(alpha: 0.14),
                      ),
                      child: Icon(
                        Icons.spa_rounded,
                        size: 16,
                        color: c.primaryAccent,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            streak > 0
                                ? trCount('drawer.streak_days', streak)
                                : tr('drawer.start_streak'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SacredTypography.bodySm.copyWith(
                              color: c.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            completionLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SacredTypography.meta.copyWith(
                              color: c.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: c.primaryAccent,
                      size: 18,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(SacredRadius.full),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 3,
                    backgroundColor: c.surfaceContainerHigh,
                    valueColor: AlwaysStoppedAnimation<Color>(c.primaryAccent),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: List.generate(7, (index) {
                    final day = DateTime(
                      monday.year,
                      monday.month,
                      monday.day + index,
                    );
                    final isDone = streakCtrl.isDateCompleted(day);
                    final isToday = day.year == now.year &&
                        day.month == now.month &&
                        day.day == now.day;
                    final isFuture = day.isAfter(now);

                    return Column(
                      children: [
                        Container(
                          width: 26,
                          height: 26,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color:
                                isDone ? c.primaryAccent : Colors.transparent,
                            border: isToday && !isDone
                                ? Border.all(
                                    color: c.primaryAccent,
                                    width: 1.3,
                                  )
                                : null,
                          ),
                          child: isDone
                              ? Icon(
                                  Icons.check_rounded,
                                  size: 15,
                                  color: c.onPrimary,
                                )
                              : Text(
                                  '${day.day}',
                                  textScaler: TextScaler.noScaling,
                                  style: SacredTypography.labelSm.copyWith(
                                    fontSize: 12,
                                    height: 1,
                                    letterSpacing: 0,
                                    fontWeight: isToday
                                        ? FontWeight.w700
                                        : FontWeight.w400,
                                    color: isToday
                                        ? c.primaryAccent
                                        : isFuture
                                            ? c.textSecondary
                                                .withValues(alpha: 0.45)
                                            : c.textSecondary,
                                  ),
                                ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          tr('date.weekday_letter.${index + 1}'),
                          style: SacredTypography.labelSm.copyWith(
                            fontSize: 10,
                            letterSpacing:
                                LocalizationService.languageCode == 'en' ? 0.6 : 0,
                            fontWeight:
                                isToday ? FontWeight.w700 : FontWeight.w500,
                            color: isToday ? c.primary : c.textSecondary,
                          ),
                        ),
                      ],
                    );
                  }),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }
}

class _DrawerHukamnamaCard extends StatelessWidget {
  const _DrawerHukamnamaCard();

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final ctrl = Get.find<HukamnamaController>();

    return Obx(() {
      if (!ctrl.isEnabled.value) return const SizedBox.shrink();
      final HukamnamaModel? data = ctrl.hukamnama.value;

      final previewLines = data?.gurmukhi
          .split('\n')
          .where((l) => l.trim().isNotEmpty)
          .take(2)
          .join('\n');

      return Material(
        color: c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(SacredRadius.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(SacredRadius.lg),
          onTap: data != null
              ? () {
                  Navigator.of(context).pop();
                  Get.to(() => HukamnamaScreen(data: data));
                }
              : null,
          child: Container(
            padding: const EdgeInsets.all(SacredSpacing.sm),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(SacredRadius.md),
              border: Border.all(
                color: c.borderGold.withValues(alpha: 0.22),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SvgPicture.asset(
                      'assets/icons/ic_hukamnama.svg',
                      width: 14,
                      height: 14,
                      colorFilter:
                          ColorFilter.mode(c.primary, BlendMode.srcIn),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        tr('common.hukamnama_sahib').toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SacredTypography.labelSm.copyWith(
                          color: c.primary,
                          fontSize: 10.5,
                          letterSpacing:
                              LocalizationService.languageCode == 'en' ? 1.0 : 0,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (data != null)
                      Text(
                        trIsoDate(data.date),
                        style: SacredTypography.labelSm.copyWith(
                          color: c.textSecondary,
                          fontWeight: FontWeight.w400,
                          fontSize: 10.5,
                        ),
                      )
                    else
                      SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.5,
                          color: c.primaryAccent,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  previewLines ?? tr('home.loading_hukamnama'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.55,
                    color:
                        previewLines != null ? c.textPrimary : c.textSecondary,
                  ),
                ),
                if (data != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Flexible(
                        child: Text(
                          tr('drawer.read_hukamnama'),
                          style: SacredTypography.meta.copyWith(
                            color: c.primaryAccent,
                            fontSize: 12,
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 13,
                        color: c.primaryAccent,
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    });
  }
}

class _DrawerCalendarCard extends StatelessWidget {
  const _DrawerCalendarCard();

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final calCtrl = Get.find<CalendarController>();

    return Obx(() {
      final lang = Get.isRegistered<LanguageController>()
          ? Get.find<LanguageController>().currentLang.value
          : LocalizationService.languageCode;
      final nextEvent = calCtrl.nextEvent.value;
      final today = calCtrl.today.value;
      final isExpired = calCtrl.expired.value;

      final subtitle = nextEvent != null
          ? nextEvent.titleFor(lang)
          : isExpired
              ? tr('calendar.coming_soon')
              : tr('calendar.view_subtitle');
      final dateLabel = nextEvent != null
          ? formatCalendarRelativeDate(nextEvent.date, today)
          : null;

      return Material(
        color: c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(SacredRadius.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(SacredRadius.lg),
          onTap: () {
            Navigator.of(context).pop();
            openCalendarScreen();
          },
          child: Container(
            padding: const EdgeInsets.all(SacredSpacing.base),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(SacredRadius.lg),
              border: Border.all(
                color: c.borderGold.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: c.primaryAccent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(SacredRadius.sm),
                  ),
                  child: Icon(
                    Icons.event_rounded,
                    color: c.primaryAccent,
                    size: 18,
                  ),
                ),
                const SizedBox(width: SacredSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('calendar.title'),
                        style: SacredTypography.bodyMd.copyWith(
                          color: c.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: SacredTypography.meta.copyWith(
                          color: c.textSecondary,
                        ),
                      ),
                      if (dateLabel != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          dateLabel,
                          style: SacredTypography.labelSm.copyWith(
                            color: c.primaryAccent,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: c.primaryAccent,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      );
    });
  }
}

class _DrawerShabadCard extends StatelessWidget {
  const _DrawerShabadCard();

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final homeCtrl = Get.find<HomeController>();

    return Obx(() {
      final shabadCount = homeCtrl.shabadItems.length;
      final liveCount = homeCtrl.liveAudioItems.length;
      final subtitle = shabadCount > 0 || liveCount > 0
          ? tr('drawer.shabad_summary', {
              'shabads': shabadCount,
              'live': liveCount,
            })
          : tr('drawer.shabad_empty');

      return Material(
        color: c.surfaceContainerLow,
        borderRadius: BorderRadius.circular(SacredRadius.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(SacredRadius.lg),
          onTap: () {
            Navigator.of(context).pop();
            Get.to(() => const ShabadsListingScreen());
          },
          child: Container(
            padding: const EdgeInsets.all(SacredSpacing.base),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(SacredRadius.lg),
              border: Border.all(
                color: c.borderGold.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: c.primaryAccent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(SacredRadius.sm),
                  ),
                  child: SvgPicture.asset(
                    'assets/icons/ic_bani.svg',
                    colorFilter:
                        ColorFilter.mode(c.primaryAccent, BlendMode.srcIn),
                  ),
                ),
                const SizedBox(width: SacredSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('common.shabad_kirtan'),
                        style: SacredTypography.bodyMd.copyWith(
                          color: c.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: SacredTypography.meta.copyWith(
                          color: c.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: c.primaryAccent,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      );
    });
  }
}
