import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:home_widget/home_widget.dart';
import 'package:nitnem/controllers/app_info_controller.dart';
import 'package:nitnem/controllers/hukamnama_controller.dart';
import 'package:nitnem/controllers/language_controller.dart';
import 'package:nitnem/controllers/streak_controller.dart';
import 'package:nitnem/core/design_system/theme/sacred_art.dart';
import 'package:nitnem/core/design_system/tokens/colors.dart';
import 'package:nitnem/core/design_system/tokens/radius.dart';
import 'package:nitnem/core/design_system/tokens/spacing.dart';
import 'package:nitnem/core/design_system/tokens/typography.dart';
import 'package:nitnem/core/design_system/widgets/language_choice_sheet.dart';
import 'package:nitnem/core/design_system/widgets/sacred_app_sheet.dart';
import 'package:nitnem/core/design_system/widgets/sacred_home_hero.dart';
import 'package:nitnem/core/design_system/widgets/sacred_update_sheet.dart';
import 'package:nitnem/core/utils/app_route_observer.dart';
import 'package:nitnem/models/hukamnama_model.dart';
import 'package:nitnem/screens/calendar_screen.dart';
import 'package:nitnem/screens/hukamnama_screen.dart';
import 'package:nitnem/screens/listing_screen.dart';
import 'package:nitnem/screens/streak_screen.dart';
import 'package:nitnem/core/design_system/widgets/expandable_player_overlay.dart';
import 'package:nitnem/core/design_system/widgets/sacred_app_bar.dart';
import 'package:nitnem/core/design_system/widgets/sacred_home_drawer.dart';
import 'package:nitnem/controllers/notification_settings_controller.dart';
import 'package:nitnem/services/localization_service.dart';
import 'package:nitnem/services/notification_service.dart';
import 'package:nitnem/services/share_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';

/// Cold-start routing action derived from the initial FCM message (if any).
enum ColdStartAction { openCalendarFirst, normal }

/// Decides cold-start ordering from [initialMessage].
/// Only a calendar tap jumps ahead of daily Hukamnama and startup sheets.
@visibleForTesting
ColdStartAction resolveColdStartAction(RemoteMessage? initialMessage) {
  if (initialMessage == null) return ColdStartAction.normal;
  return resolveNotificationTapTarget(data: initialMessage.data) ==
          NotificationTapTarget.calendar
      ? ColdStartAction.openCalendarFirst
      : ColdStartAction.normal;
}

/// Awaits [future] with a short [timeout] so startup is never blocked, while
/// forwarding any message that arrives after the timeout to [onLateMessage].
@visibleForTesting
Future<RemoteMessage?> awaitInitialMessageOnce(
  Future<RemoteMessage?> future, {
  Duration timeout = const Duration(seconds: 2),
  void Function(RemoteMessage message)? onLateMessage,
}) {
  final completer = Completer<RemoteMessage?>();
  var timedOut = false;

  final timer = Timer(timeout, () {
    timedOut = true;
    if (!completer.isCompleted) completer.complete(null);
  });

  future.then(
    (message) {
      timer.cancel();
      if (!timedOut) {
        if (!completer.isCompleted) completer.complete(message);
      } else if (message != null) {
        onLateMessage?.call(message);
      }
    },
    onError: (Object error) {
      timer.cancel();
      debugPrint('getInitialMessage failed: $error');
      if (!completer.isCompleted) completer.complete(null);
    },
  );

  return completer.future;
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with WidgetsBindingObserver, RouteAware {
  static const _kPermAccepted = 'notif_perm_accepted';
  static const _kPermNextOpen = 'notif_perm_next_open';
  static const _kAppOpenCount = 'app_open_count';

  StreamSubscription<Uri?>? _widgetClickSub;
  StreamSubscription<RemoteMessage>? _fcmOpenedSub;
  Worker? _appConfigWorker;
  ModalRoute<void>? _subscribedRoute;
  Timer? _bandTimer;
  late DayBand _dayBand;
  bool _rescheduleOnResume = false;
  bool _startupSequenceDone = false;
  bool _isMinorUpdateSheetOpen = false;
  int? _shownMinorUpdateBuild;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _dayBand = dayBandForTime(DateTime.now());
    _scheduleBandTimer();

    if (Get.isRegistered<AppInfoController>()) {
      _appConfigWorker = ever(
        Get.find<AppInfoController>().appConfig,
        (_) {
          if (_startupSequenceDone) {
            _maybeShowMinorUpdateSheet();
          }
        },
      );
    }

    // Route notification taps (local notifications with hukamnama/calendar payload)
    final notifSvc = Get.find<NotificationService>();
    notifSvc.onHukamnamaTap = _openHukamnamaDetail;
    notifSvc.onCalendarTap = openCalendarScreen;

    // Read getInitialMessage() once before the startup sequence starts.
    // Future.sync: without Firebase, `instance` throws, which must not break
    // this screen.
    final initialMsgFuture = awaitInitialMessageOnce(
      Future.sync(() => FirebaseMessaging.instance.getInitialMessage()),
      onLateMessage: (lateMsg) {
        if (mounted) _handleFcmTap(lateMsg);
      },
    );

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      // Wait for the splash screen's 800ms fade transition to complete
      final results = await Future.wait([
        Future<void>.delayed(const Duration(milliseconds: 1000)),
        initialMsgFuture,
      ]);
      final initialMsg = results[1] as RemoteMessage?;
      final coldStartAction = resolveColdStartAction(initialMsg);

      await _runStartupSequence(
        openCalendarFirst: coldStartAction == ColdStartAction.openCalendarFirst,
      );

      // Widget cold-start (app launched by tapping the home widget)
      final widgetUri = await HomeWidget.initiallyLaunchedFromHomeWidget();
      if (widgetUri != null) _openHukamnamaDetail();

      // Non-calendar FCM terminated-start keeps the exact existing order.
      if (coldStartAction == ColdStartAction.normal && initialMsg != null) {
        _handleFcmTap(initialMsg);
      }
    });

    // Widget warm-start (widget tapped while app is running)
    _widgetClickSub = HomeWidget.widgetClicked.listen((uri) {
      if (uri != null) _openHukamnamaDetail();
    });

    // FCM background-start (notification tapped while app is in background)
    _fcmOpenedSub = FirebaseMessaging.onMessageOpenedApp.listen(_handleFcmTap);
  }

  void _scheduleBandTimer() {
    _bandTimer?.cancel();
    _bandTimer = Timer(durationUntilNextBand(DateTime.now()), () {
      if (!mounted) return;
      _refreshDayBand();
    });
  }

  void _refreshDayBand() {
    final next = dayBandForTime(DateTime.now());
    if (next != _dayBand && mounted) {
      setState(() => _dayBand = next);
    }
    _scheduleBandTimer();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshDayBand();
      if (_rescheduleOnResume) {
        _rescheduleOnResume = false;
        if (Get.isRegistered<NotificationSettingsController>()) {
          Get.find<NotificationSettingsController>().rescheduleAll();
        }
      }
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null && route != _subscribedRoute) {
      if (_subscribedRoute != null) {
        appRouteObserver.unsubscribe(this);
      }
      _subscribedRoute = route;
      appRouteObserver.subscribe(this, route);
    }
  }

  @override
  void didPopNext() {
    if (_startupSequenceDone) {
      _maybeShowMinorUpdateSheet();
    }
  }

  @override
  void dispose() {
    _bandTimer?.cancel();
    if (_subscribedRoute != null) {
      appRouteObserver.unsubscribe(this);
    }
    _appConfigWorker?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _widgetClickSub?.cancel();
    _fcmOpenedSub?.cancel();
    final notifSvc = Get.find<NotificationService>();
    notifSvc.onHukamnamaTap = null;
    notifSvc.onCalendarTap = null;
    super.dispose();
  }

  void _handleFcmTap(RemoteMessage message) {
    final target = resolveNotificationTapTarget(data: message.data);
    if (target == NotificationTapTarget.calendar) {
      openCalendarScreen();
    } else if (target == NotificationTapTarget.hukamnama) {
      _openHukamnamaDetail();
    }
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

  Future<void> _runStartupSequence({bool openCalendarFirst = false}) async {
    if (!mounted) return;
    if (!Get.find<LanguageController>().hasChosenLanguage) {
      await showLanguageChoiceSheet(context);
    }
    if (!mounted) return;
    if (openCalendarFirst) {
      await openCalendarScreen();
    } else {
      await _maybeOpenHukamnamaScreen();
    }
    if (!mounted) return;
    await _maybeShowPermissionSheet();
    if (!mounted) return;
    _startupSequenceDone = true;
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
        title: tr('home.permission_title'),
        body: tr('home.permission_body'),
        primaryButtonText: tr('home.permission_allow'),
        secondaryButtonText: tr('home.permission_later'),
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
    if (!mounted || !_startupSequenceDone || _isMinorUpdateSheetOpen) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    if (!Get.isRegistered<AppInfoController>()) return;

    final controller = Get.find<AppInfoController>();
    if (controller.isUnderMaintenance || await controller.shouldForceUpdate()) {
      return;
    }
    if (!await controller.shouldRecommendUpdate()) return;
    if (!mounted || _isMinorUpdateSheetOpen) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;

    final config = controller.appConfig.value;
    final targetBuild = config?.versions.minorUpdate;
    if (targetBuild == null || _shownMinorUpdateBuild == targetBuild) return;

    final message = config?.messages.minorUpdate;
    final title = (message?.title.trim().isNotEmpty == true)
        ? message!.title.trim()
        : tr('update.available_title');
    final body = (message?.body.trim().isNotEmpty == true)
        ? message!.body.trim()
        : tr('update.available_body');
    final primaryButton = (message?.primaryButton.trim().isNotEmpty == true)
        ? message!.primaryButton.trim()
        : tr('update.button');
    final secondaryButton =
        (message?.secondaryButton?.trim().isNotEmpty == true)
            ? message!.secondaryButton!.trim()
            : tr('update.skip');
    final storeUrl = Platform.isIOS
        ? config?.storeUrl.ios ?? ''
        : config?.storeUrl.android ?? '';

    _isMinorUpdateSheetOpen = true;
    _shownMinorUpdateBuild = targetBuild;
    try {
      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (_) => SacredUpdateSheet(
          title: title,
          body: body,
          primaryButtonText: primaryButton,
          secondaryButtonText: secondaryButton,
          storeUrl: storeUrl,
          dismissOnPrimary: true,
        ),
      );
    } finally {
      _isMinorUpdateSheetOpen = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final art = SacredArt.maybeOf(context);

    final appBar = SacredDsAppBar(
      title: tr('common.app_name'),
      transparent: art != null,
      appBarStyle: TextStyle(
        fontSize: 24,
        color: art != null ? c.textPrimary : c.primary,
      ),
      leading: Builder(
        builder: (ctx) => IconButton(
          icon: Icon(
            Icons.menu_rounded,
            color: art != null ? c.textPrimary : c.primary,
          ),
          tooltip: tr('home.open_menu'),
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
    );

    final scaffold = Scaffold(
      backgroundColor: art != null ? Colors.transparent : c.backgroundPrimary,
      drawer: const SacredHomeDrawer(),
      appBar: appBar,
      body: ListingScreen(
        dayBand: art != null ? _dayBand : null,
      ),
    );

    return ExpandablePlayerOverlay(
      child: art != null
          ? DecoratedBox(
              decoration: BoxDecoration(
                gradient: art.pageGradientForBand(_dayBand),
              ),
              child: scaffold,
            )
          : scaffold,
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
    final art = SacredArt.maybeOf(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final streakCtrl = Get.find<StreakController>();

    return Obx(() {
      final streak = streakCtrl.currentStreak.value;
      final isDone = streakCtrl.isCompletedToday.value;
      final accent = isDone
          ? (art != null && isLight ? art.highlight : c.primaryAccent)
          : c.textSecondary;

      return Semantics(
        button: true,
        label: tr('home.streak_semantics', {'count': streak}),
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
