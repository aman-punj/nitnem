import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:home_widget/home_widget.dart';
import 'package:nitnem/controllers/app_info_controller.dart';
import 'package:nitnem/controllers/hukamnama_controller.dart';
import 'package:nitnem/controllers/streak_controller.dart';
import 'package:nitnem/core/design_system/tokens/colors.dart';
import 'package:nitnem/core/design_system/tokens/radius.dart';
import 'package:nitnem/core/design_system/tokens/spacing.dart';
import 'package:nitnem/core/design_system/tokens/typography.dart';
import 'package:nitnem/core/design_system/widgets/sacred_app_sheet.dart';
import 'package:nitnem/core/design_system/widgets/sacred_update_sheet.dart';
import 'package:nitnem/models/hukamnama_model.dart';
import 'package:nitnem/screens/hukamnama_screen.dart';
import 'package:nitnem/screens/listing_screen.dart';
import 'package:nitnem/screens/streak_screen.dart';
import 'package:nitnem/core/design_system/widgets/expandable_player_overlay.dart';
import 'package:nitnem/core/design_system/widgets/sacred_app_bar.dart';
import 'package:nitnem/core/design_system/widgets/sacred_home_drawer.dart';
import 'package:nitnem/controllers/notification_settings_controller.dart';
import 'package:nitnem/services/notification_service.dart';
import 'package:nitnem/services/share_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  static const _kPermAccepted = 'notif_perm_accepted';
  static const _kPermNextOpen = 'notif_perm_next_open';
  static const _kAppOpenCount = 'app_open_count';

  StreamSubscription<Uri?>? _widgetClickSub;
  StreamSubscription<RemoteMessage>? _fcmOpenedSub;
  bool _rescheduleOnResume = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // Route notification taps (local notifications with hukamnama payload)
    Get.find<NotificationService>().onHukamnamaTap = _openHukamnamaDetail;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // Wait for the splash screen's 800ms fade transition to complete
      await Future.delayed(const Duration(milliseconds: 1000));
      await _runStartupSequence();

      // Widget cold-start (app launched by tapping the home widget)
      final widgetUri = await HomeWidget.initiallyLaunchedFromHomeWidget();
      if (widgetUri != null) _openHukamnamaDetail();

      // FCM terminated-start (app opened by tapping a push notification)
      final initialMsg =
          await FirebaseMessaging.instance.getInitialMessage();
      if (initialMsg != null) _openHukamnamaDetail();
    });

    // Widget warm-start (widget tapped while app is running)
    _widgetClickSub = HomeWidget.widgetClicked.listen((uri) {
      if (uri != null) _openHukamnamaDetail();
    });

    // FCM background-start (notification tapped while app is in background)
    _fcmOpenedSub = FirebaseMessaging.onMessageOpenedApp.listen((_) {
      _openHukamnamaDetail();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _rescheduleOnResume) {
      _rescheduleOnResume = false;
      if (Get.isRegistered<NotificationSettingsController>()) {
        Get.find<NotificationSettingsController>().rescheduleAll();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _widgetClickSub?.cancel();
    _fcmOpenedSub?.cancel();
    Get.find<NotificationService>().onHukamnamaTap = null;
    super.dispose();
  }

  void _openHukamnamaDetail() {
    final ctrl = Get.find<HukamnamaController>();
    final data = ctrl.hukamnama.value;
    if (data != null) {
      Get.to(() => HukamnamaScreen(data: data));
    } else {
      once(ctrl.hukamnama, (HukamnamaModel? d) {
        if (d != null) Get.to(() => HukamnamaScreen(data: d));
      });
    }
  }

  Future<void> _runStartupSequence() async {
    if (!mounted) return;
    await _maybeOpenHukamnamaScreen();
    if (!mounted) return;
    await _maybeShowPermissionSheet();
    if (!mounted) return;
    await _maybeShowMinorUpdateSheet();
  }

  /// Opens Hukamnama screen directly on the first daily launch (no sheet).
  Future<void> _maybeOpenHukamnamaScreen() async {
    final ctrl = Get.find<HukamnamaController>();
    if (!ctrl.isEnabled.value) return;
    
    // Wait for the data to be fetched first
    if (ctrl.hukamnama.value == null) {
      try {
        await Future.any([
          ctrl.hukamnama.stream.firstWhere((data) => data != null),
          Future.delayed(const Duration(seconds: 3)),
        ]);
      } catch (_) {}
    }

    if (!ctrl.shouldShowTodaySheet()) return;
    if (ctrl.hukamnama.value == null) return;

    ctrl.markSheetShown();
    await Get.to(() => HukamnamaScreen(data: ctrl.hukamnama.value!));
  }

  Future<void> _maybeShowPermissionSheet() async {
    final prefs = SharedPrefsService.instance;

    if (prefs.getBool(_kPermAccepted) ?? false) return;

    final openCount = (prefs.getInt(_kAppOpenCount) ?? 0) + 1;
    prefs.setInt(_kAppOpenCount, openCount);

    final nextOpen = prefs.getInt(_kPermNextOpen);
    if (nextOpen != null && openCount < nextOpen) return;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => SacredAppSheet(
        title: 'Stay in Rhythm',
        body: 'Nitnem reminds you of morning and evening prayers at just the right time. '
            'Allow notifications so your reminders always arrive — even when the app is closed.',
        primaryButtonText: 'Allow',
        secondaryButtonText: 'Maybe Later',
        onPrimaryPressed: () {
          prefs.setBool(_kPermAccepted, true);
          _rescheduleOnResume = true;
          Navigator.pop(context);
          Get.find<NotificationService>().requestBasicPermissions().then((_) {
            if (Get.isRegistered<NotificationSettingsController>()) {
              Get.find<NotificationSettingsController>().rescheduleAll();
            }
          });
        },
        onSecondaryPressed: () {
          final next = openCount + 10 + Random().nextInt(11);
          prefs.setInt(_kPermNextOpen, next);
          Navigator.pop(context);
        },
      ),
    );
  }

  Future<void> _maybeShowMinorUpdateSheet() async {
    final controller = Get.find<AppInfoController>();
    if (await controller.shouldRecommendUpdate()) {
      final config = controller.appConfig.value;
      final message = config?.messages.minorUpdate;
      if (message != null && mounted) {
        final storeUrl = Platform.isIOS
            ? config?.storeUrl.ios ?? ''
            : config?.storeUrl.android ?? '';
        await showModalBottomSheet<void>(
          context: context,
          backgroundColor: Colors.transparent,
          isScrollControlled: true,
          builder: (_) => SacredUpdateSheet(
            title: message.title,
            body: message.body,
            primaryButtonText: message.primaryButton,
            secondaryButtonText: message.secondaryButton,
            storeUrl: storeUrl,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    return ExpandablePlayerOverlay(
      child: Scaffold(
        backgroundColor: c.backgroundPrimary,
        drawer: const SacredHomeDrawer(),
        appBar: SacredDsAppBar(
          title: 'Bani Sagar',
          appBarStyle: TextStyle(
            fontSize: 24,
            color: c.primary,
          ),
          leading: Builder(
            builder: (ctx) => IconButton(
              icon: Icon(Icons.menu_rounded, color: c.primary),
              tooltip: 'Open menu',
              onPressed: () => Scaffold.of(ctx).openDrawer(),
            ),
          ),
          actions: [
            if (Get.isRegistered<StreakController>())
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(right: SacredSpacing.base),
                  child: _StreakAppBarPill(
                    onTap: () => Get.to(() => const StreakScreen()),
                  ),
                ),
              ),
          ],
        ),
        body: const ListingScreen(),
      ),
    );
  }

  void onShareApp() {
    Get.find<ShareService>().shareApp(context);
  }
}

class _StreakAppBarPill extends StatelessWidget {
  const _StreakAppBarPill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final streakCtrl = Get.find<StreakController>();

    return Obx(() {
      final streak = streakCtrl.currentStreak.value;
      final isDone = streakCtrl.isCompletedToday.value;
      final accent = isDone ? c.primaryAccent : c.textSecondary;

      return Semantics(
        button: true,
        label: 'Nitnem streak: $streak days',
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: SacredSpacing.sm,
              vertical: 6,
            ),
            decoration: BoxDecoration(
              color: isDone
                  ? c.primaryAccent.withValues(alpha: 0.14)
                  : c.surfaceContainerLow,
              borderRadius: BorderRadius.circular(SacredRadius.full),
              border: Border.all(
                color: isDone ? c.primaryAccent : c.borderGold,
                width: 0.5,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.spa_rounded, size: 15, color: accent),
                const SizedBox(width: 4),
                Text(
                  '$streak',
                  style: SacredTypography.labelSm.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }
}
