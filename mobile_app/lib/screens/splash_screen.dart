import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/app_info_controller.dart';
import 'package:nitnem/core/design_system/tokens/colors.dart';
import 'package:nitnem/core/design_system/tokens/typography.dart';
import 'package:nitnem/core/design_system/widgets/sacred_app_sheet.dart';
import 'package:nitnem/bindings/di.dart';
import 'package:nitnem/services/localization_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';

import 'home_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late AnimationController _fadeController;
  late Animation<double> _fadeAnimation;
  late AnimationController _loadingController;
  bool _isOperationalBlocked = false;
  bool _initCompleted = false;
  bool _hasNavigatedHome = false;
  Worker? _appConfigWorker;

  @override
  void initState() {
    super.initState();
    if (Get.isRegistered<AppInfoController>()) {
      _appConfigWorker = ever(
        Get.find<AppInfoController>().appConfig,
        (_) => _onAppConfigUpdated(),
      );
    }
    _initApp();

    _fadeController = AnimationController(
      duration: const Duration(milliseconds: 1500),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _fadeController, curve: Curves.easeOutCubic),
    );

    _loadingController = AnimationController(
      duration: const Duration(seconds: 2),
      vsync: this,
    )..repeat();

    _fadeController.forward();
  }

  Future<void> _initApp() async {
    final isConnected = await _checkConnectivity();

    if (!isConnected) {
      // First-ever launch with no cached content: prompt to connect.
      if (!SharedPrefsService.hasContentCached()) {
        await _showNoInternetFirstLaunchSheet();
      }
      // Wait 4 s with cached data; getAppInfo uses SharedPrefs cache.
      await Future.wait([
        getAppInfo(),
        DependencyInjection.audioBackgroundReady,
        Future.delayed(const Duration(seconds: 4)),
      ]);
    } else {
      // Connected: resolve as soon as tasks finish, min 0.5 s, max 4 s.
      await Future.any([
        Future.wait([
          getAppInfo(),
          DependencyInjection.audioBackgroundReady,
          Future.delayed(const Duration(milliseconds: 500)),
        ]),
        Future.delayed(const Duration(seconds: 4)),
      ]);
    }

    _initCompleted = true;
    if (Get.isRegistered<AppInfoController>()) {
      final controller = Get.find<AppInfoController>();
      if (controller.isUnderMaintenance || await controller.shouldForceUpdate()) {
        _isOperationalBlocked = true;
        return;
      }
    }

    if (_isOperationalBlocked) return;
    _navigateToHome();
  }

  void _onAppConfigUpdated() {
    if (!_initCompleted || _hasNavigatedHome || !mounted) return;
    if (!Get.isRegistered<AppInfoController>()) return;

    final controller = Get.find<AppInfoController>();
    final blocked =
        controller.isUnderMaintenance || controller.isForceUpdateRequired.value;
    if (_isOperationalBlocked && !blocked) {
      _isOperationalBlocked = false;
      _navigateToHome();
    }
  }

  void _navigateToHome() {
    if (_hasNavigatedHome || !mounted) return;
    _hasNavigatedHome = true;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) =>
            const HomeScreen(),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(opacity: animation, child: child);
        },
        transitionDuration: const Duration(milliseconds: 800),
      ),
    );
  }

  Future<bool> _checkConnectivity() async {
    try {
      final results = await Connectivity().checkConnectivity();
      return results.any((r) => r != ConnectivityResult.none);
    } catch (_) {
      return false;
    }
  }

  Future<void> _showNoInternetFirstLaunchSheet() async {
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      isDismissible: false,
      builder: (_) => SacredAppSheet(
        title: tr('splash.offline_title'),
        body: tr('splash.offline_body'),
        primaryButtonText: tr('splash.connected'),
        secondaryButtonText: tr('splash.continue_offline'),
        onPrimaryPressed: () => Navigator.pop(context),
        onSecondaryPressed: () => Navigator.pop(context),
      ),
    );
  }

  @override
  void dispose() {
    _appConfigWorker?.dispose();
    _fadeController.dispose();
    _loadingController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    return Scaffold(
      backgroundColor: c.backgroundPrimary,
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: Stack(
          children: [
            // Atmospheric Glow
            Center(
              child: Container(
                width: 400,
                height: 400,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      c.primaryAccent.withValues(alpha: 0.08),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),

            // Central Branding
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 100,
                    height: 100,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: c.surfaceContainerLow.withValues(alpha: 0.5),
                      border: Border.all(
                        color: c.primaryAccent.withValues(alpha: 0.2),
                        width: 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: c.primaryAccent.withValues(alpha: 0.1),
                          blurRadius: 30,
                          spreadRadius: 5,
                        ),
                      ],
                    ),
                    child: Center(
                      child: Builder(builder: (context) {
                        final isDark = Theme.of(context).brightness == Brightness.dark;
                        return Image.asset(
                          'assets/images/bani_sagar_logo.png',
                          width: 60,
                          height: 60,
                          color: isDark ? null : c.primaryAccent,
                          colorBlendMode: BlendMode.srcATop,
                          errorBuilder: (context, error, stackTrace) => Icon(
                            Icons.spa_rounded,
                            color: c.primaryAccent,
                            size: 48,
                          ),
                        );
                      }),
                    ),
                  ),
                  const SizedBox(height: 32),
                  Text(
                    tr('common.app_name'),
                    style: SacredTypography.displayLg.copyWith(
                      color: c.primaryAccent,
                      letterSpacing:
                          LocalizationService.languageCode == 'en' ? -0.5 : 0,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr('splash.tagline'),
                    textAlign: TextAlign.center,
                    style: SacredTypography.headlineMd.copyWith(
                      color: c.textSecondary.withValues(alpha: 0.7),
                      fontSize: 16,
                      fontWeight: FontWeight.w300,
                      letterSpacing:
                          LocalizationService.languageCode == 'en' ? 2.0 : 0,
                    ),
                  ),
                ],
              ),
            ),

            // Loading Section & Footer
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 32, left: 24, right: 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 180,
                        height: 2,
                        decoration: BoxDecoration(
                          color: c.surfaceContainerHighest.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(2),
                        ),
                        child: AnimatedBuilder(
                          animation: _loadingController,
                          builder: (context, child) {
                            return FractionallySizedBox(
                              alignment: Alignment(
                                -1.0 +
                                    (Curves.easeInOut
                                            .transform(_loadingController.value) *
                                        2),
                                0,
                              ),
                              widthFactor: 0.3,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: c.primaryAccent.withValues(alpha: 0.6),
                                  borderRadius: BorderRadius.circular(2),
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          c.primaryAccent.withValues(alpha: 0.4),
                                      blurRadius: 8,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        tr('splash.loading'),
                        textAlign: TextAlign.center,
                        style: SacredTypography.labelSm.copyWith(
                          color: c.textSecondary.withValues(alpha: 0.4),
                          letterSpacing:
                              LocalizationService.languageCode == 'en' ? 3.0 : 0,
                        ),
                      ),
                      const SizedBox(height: 28),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.auto_awesome_rounded,
                            size: 14,
                            color: c.textSecondary.withValues(alpha: 0.3),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              tr('splash.footer'),
                              style: SacredTypography.bodySm.copyWith(
                                fontSize: 11,
                                color: c.textSecondary.withValues(alpha: 0.3),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> getAppInfo() async {
    final controller = Get.find<AppInfoController>();
    await controller.loadAppInfo();

    if (!mounted) return;
    if (controller.isUnderMaintenance || await controller.shouldForceUpdate()) {
      _isOperationalBlocked = true;
    }
  }
}
