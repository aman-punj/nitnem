import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/font_size_controller.dart';
import 'package:nitnem/controllers/streak_controller.dart';
import 'package:nitnem/core/design_system/models/theme_config.dart';
import 'package:nitnem/core/design_system/theme/app_theme.dart';
import 'package:nitnem/screens/streak_screen.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    Get.testMode = true;
    Get.reset();
    SharedPreferences.setMockInitialValues({});
    await SharedPrefsService.resetForTest();
    Get.put<FontSizeController>(FontSizeController(), permanent: true);
  });

  tearDown(() {
    Get.reset();
  });

  testWidgets('StreakScreen renders streak count, stats, calendar, and completed today prayer', (tester) async {
    final now = DateTime.now();
    final streakCtrl = Get.put(
      StreakController(
        prefs: SharedPrefsService.instance,
        nowProvider: () => now,
      ),
      permanent: true,
    );

    await streakCtrl.recordPrayerCompletion('japji-sahib');

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.resolve(
          const ThemeConfig(themeId: 'sacred_radiance_dark', amoled: true),
        ),
        home: const StreakScreen(),
      ),
    );
    await tester.pump();

    expect(find.text('Nitnem Journey'), findsOneWidget);
    expect(find.text('Day Streak'), findsOneWidget);
    expect(find.text('Completed today'), findsOneWidget);
    expect(find.text('Best Streak'), findsOneWidget);
    expect(find.text('Total Banis'), findsOneWidget);
    expect(find.text('1 day'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Japji Sahib'),
      200,
      scrollable: find.byType(Scrollable),
    );
    expect(find.text('Japji Sahib'), findsOneWidget);
  });
}
