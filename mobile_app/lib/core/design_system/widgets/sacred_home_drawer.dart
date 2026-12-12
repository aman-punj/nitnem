import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';

import '../../../controllers/home_controller.dart';
import '../../../controllers/hukamnama_controller.dart';
import '../../../controllers/streak_controller.dart';
import '../../../models/content_item.dart';
import '../../../models/hukamnama_model.dart';
import '../../../screens/hukamnama_screen.dart';
import '../../../screens/notifications_settings_screen.dart';
import '../../../screens/settings_screen.dart';
import '../../../screens/streak_screen.dart';
import '../tokens/colors.dart';
import '../tokens/radius.dart';
import '../tokens/spacing.dart';
import '../tokens/typography.dart';

/// Slide-out spiritual hub drawer for Bani Sagar (Streak, Today's Bani
/// completion, Hukamnama Sahib, and quick navigation to Reminders & Settings).
class SacredHomeDrawer extends StatelessWidget {
  const SacredHomeDrawer({super.key});

  static const _weekdayNames = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static const _monthNames = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final now = DateTime.now();
    final drawerWidth =
        (MediaQuery.sizeOf(context).width * 0.84).clamp(280.0, 336.0);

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
              _buildHeader(context, c, now),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                    SacredSpacing.gutter,
                    SacredSpacing.xs,
                    SacredSpacing.gutter,
                    SacredSpacing.gutter,
                  ),
                  children: [
                    if (Get.isRegistered<StreakController>()) ...[
                      _DrawerStreakCard(now: now),
                      const SizedBox(height: SacredSpacing.sm),
                    ],
                    if (Get.isRegistered<HukamnamaController>())
                      const _DrawerHukamnamaCard(),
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

  Widget _buildHeader(BuildContext context, SacredColors c, DateTime now) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dateText =
        '${_weekdayNames[now.weekday - 1]}, ${now.day} ${_monthNames[now.month - 1]}';
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        SacredSpacing.gutter,
        SacredSpacing.sm,
        SacredSpacing.gutter,
        SacredSpacing.gutter,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 42,
            height: 42,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(SacredRadius.md),
              color: c.surfaceContainerLow,
              border: Border.all(
                color: c.borderGold.withValues(alpha: 0.28),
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
                size: 22,
              ),
            ),
          ),
          const SizedBox(width: SacredSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Bani Sagar',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SacredTypography.headlineLgMobile.copyWith(
                    color: c.primary,
                    fontWeight: FontWeight.w600,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  dateText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: SacredTypography.meta.copyWith(
                    color: c.textSecondary,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: SacredSpacing.base),
          InkWell(
            borderRadius: BorderRadius.circular(SacredRadius.full),
            onTap: () => Navigator.of(context).pop(),
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.surfaceContainerLow,
              ),
              child: Icon(
                Icons.close_rounded,
                color: c.textSecondary,
                size: 18,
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
        SacredSpacing.sm,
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
          const SizedBox(height: SacredSpacing.base),
          _DrawerNavItem(
            iconAsset: 'assets/icons/ic_bell.svg',
            label: 'Reminders',
            onTap: () {
              Navigator.of(context).pop();
              Get.to(() => const NotificationsSettingsScreen());
            },
          ),
          _DrawerNavItem(
            iconAsset: 'assets/icons/ic_settings_sacred.svg',
            label: 'Settings',
            onTap: () {
              Navigator.of(context).pop();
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
            vertical: 10,
          ),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                padding: const EdgeInsets.all(8),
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
              const SizedBox(width: SacredSpacing.sm),
              Expanded(
                child: Text(
                  label,
                  style: SacredTypography.bodyMd.copyWith(
                    color: c.textPrimary,
                    fontWeight: FontWeight.w500,
                    fontSize: 15,
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: c.textSecondary,
                size: 20,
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

  static const _dayLetters = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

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
          ? 'Today · $completedTodayCount/$totalPrayers Banis'
          : 'Today · $completedTodayCount ${completedTodayCount == 1 ? 'Bani' : 'Banis'}';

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
            padding: const EdgeInsets.all(SacredSpacing.gutter),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(SacredRadius.lg),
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
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: c.primaryAccent.withValues(alpha: 0.14),
                      ),
                      child: Icon(
                        Icons.spa_rounded,
                        size: 18,
                        color: c.primaryAccent,
                      ),
                    ),
                    const SizedBox(width: SacredSpacing.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            streak > 0
                                ? '$streak Day Streak'
                                : 'Start Your Streak',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SacredTypography.bodyMd.copyWith(
                              color: c.textPrimary,
                              fontWeight: FontWeight.w600,
                              fontSize: 15,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            completionLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: SacredTypography.meta.copyWith(
                              color: c.textSecondary,
                              fontSize: 12.5,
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
                const SizedBox(height: SacredSpacing.sm),
                ClipRRect(
                  borderRadius: BorderRadius.circular(SacredRadius.full),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 4,
                    backgroundColor: c.surfaceContainerHigh,
                    valueColor: AlwaysStoppedAnimation<Color>(c.primaryAccent),
                  ),
                ),
                const SizedBox(height: SacredSpacing.sm),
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

                    return Column(
                      children: [
                        Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isDone
                                ? c.primaryAccent
                                : c.surfaceContainerHigh,
                            border: isToday && !isDone
                                ? Border.all(
                                    color: c.primaryAccent,
                                    width: 1.4,
                                  )
                                : null,
                          ),
                          child: isDone
                              ? Icon(
                                  Icons.check_rounded,
                                  size: 14,
                                  color: c.onPrimary,
                                )
                              : null,
                        ),
                        const SizedBox(height: 5),
                        Text(
                          _dayLetters[index],
                          style: SacredTypography.labelSm.copyWith(
                            fontSize: 10.5,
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
            padding: const EdgeInsets.all(SacredSpacing.gutter),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(SacredRadius.lg),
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
                      width: 15,
                      height: 15,
                      colorFilter:
                          ColorFilter.mode(c.primary, BlendMode.srcIn),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        'HUKAMNAMA SAHIB',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: SacredTypography.labelSm.copyWith(
                          color: c.primary,
                          fontSize: 11,
                          letterSpacing: 1.1,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (data != null)
                      Text(
                        data.date,
                        style: SacredTypography.labelSm.copyWith(
                          color: c.textSecondary,
                          fontWeight: FontWeight.w400,
                          fontSize: 11,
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
                const SizedBox(height: SacredSpacing.sm),
                Text(
                  previewLines ?? 'Loading today\'s Hukamnama...',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.65,
                    color:
                        previewLines != null ? c.textPrimary : c.textSecondary,
                  ),
                ),
                if (data != null) ...[
                  const SizedBox(height: SacredSpacing.sm),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        'Read full Hukamnama',
                        style: SacredTypography.meta.copyWith(
                          color: c.primaryAccent,
                          fontSize: 12.5,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.arrow_forward_rounded,
                        size: 14,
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
