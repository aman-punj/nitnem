import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:nitnem/services/notification_service.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/services.dart'
    show DeviceOrientation, SystemChrome, SystemUiMode;
import 'package:get/get.dart';
import 'package:nitnem/controllers/font_size_controller.dart';
import 'package:nitnem/controllers/language_controller.dart';
import 'package:nitnem/controllers/theme_controller.dart';
import 'package:nitnem/core/design_system/theme/sacred_dark_theme.dart';
import 'package:nitnem/screens/splash_screen.dart';
import 'package:nitnem/services/localization_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:nitnem/core/design_system/models/theme_config.dart';
import 'package:nitnem/core/design_system/theme/app_theme.dart';
import 'package:nitnem/core/design_system/widgets/operational_status_overlay.dart';
import 'package:nitnem/core/utils/app_route_observer.dart';
import 'package:nitnem/bindings/di.dart';
import 'package:nitnem/core/utils/mock_config.dart';
import 'package:nitnem/firebase_options.dart';

Future<void> main() async {
  runZonedGuarded<Future<void>>(
    () async {
      WidgetsFlutterBinding.ensureInitialized();

      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );

      if (!useMockData) {
        await FirebaseCrashlytics.instance
            .setCrashlyticsCollectionEnabled(!kDebugMode);
        FlutterError.onError =
            FirebaseCrashlytics.instance.recordFlutterFatalError;
        PlatformDispatcher.instance.onError = (error, stack) {
          FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
          return true;
        };

        FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      } else {
        debugPrint('[Main] \u{1F9EA} Mock mode — Crashlytics and FCM disabled');
      }

      await SharedPrefsService.init();
      await LocalizationService.init();
      await DependencyInjection.init();

      runApp(const MyApp());

      await Future.wait([
        DependencyInjection.initAudioBackground(),
        DependencyInjection.initNotificationSettings(),
      ]);
    },
    (error, stack) {
        if (useMockData) {
          debugPrint('[MockMode] Uncaught error: $error\n$stack');
        } else {
          FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
        }
      },
  );
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeController = Get.find<ThemeController>();
    final fontSizeController = Get.find<FontSizeController>();
    final languageController = Get.find<LanguageController>();

    return Obx(() {
      fontSizeController.fontSizeScale; // Observe scale changes
      return GetMaterialApp(
        debugShowCheckedModeBanner: false,
        themeMode: themeController.themeMode,
        theme: AppTheme.resolve(const ThemeConfig(themeId: 'sacred_radiance_light', amoled: false)),
        darkTheme: AppTheme.resolve(ThemeConfig(themeId: themeController.darkThemeId, amoled: true)),
        // Flutter's own text, such as the time picker.
        locale: Locale(languageController.currentLang.value),
        supportedLocales: LanguageController.appLanguages.keys.map(Locale.new),
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        navigatorObservers: [appRouteObserver],
        builder: (context, child) {
          return AnnotatedRegion(
            value: sacredSystemOverlayStyle(Theme.of(context).brightness),
            child: Stack(
              children: [
                if (child != null) child,
                const OperationalStatusOverlay(),
              ],
            ),
          );
        },
        home: const SplashScreen(),
      );
    });
  }
}
