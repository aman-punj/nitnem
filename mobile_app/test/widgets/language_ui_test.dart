import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/font_size_controller.dart';
import 'package:nitnem/controllers/language_controller.dart';
import 'package:nitnem/core/design_system/models/theme_config.dart';
import 'package:nitnem/core/design_system/theme/app_theme.dart';
import 'package:nitnem/core/design_system/widgets/language_choice_sheet.dart';
import 'package:nitnem/core/design_system/widgets/reminder_time_picker.dart';
import 'package:nitnem/services/localization_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('time picker stays on a 12-hour clock in Punjabi',
      (tester) async {
    LocalizationService.debugLanguage = 'pa';
    addTearDown(() => LocalizationService.debugLanguage = 'en');
    TimeOfDay? picked;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('pa'),
      supportedLocales: const [Locale('pa'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => picked = await showReminderTimePicker(
            context,
            const TimeOfDay(hour: 18, minute: 30),
          ),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final words = MaterialLocalizations.of(
      tester.element(find.text('open')),
    );
    expect(words.okButtonLabel, isNot('OK'));
    expect(find.text('AM'), findsNothing);
    expect(find.text(tr('date.am')), findsOneWidget);
    expect(find.text(tr('date.pm')), findsOneWidget);

    await tester.tap(find.text(words.okButtonLabel));
    await tester.pumpAndSettle();
    expect(picked, const TimeOfDay(hour: 18, minute: 30));
  });

  testWidgets('language question saves the choice', (tester) async {
    Get.testMode = true;
    LanguageController.applyLocale = (_) async {};
    addTearDown(() => LanguageController.applyLocale = Get.updateLocale);
    Get.reset();
    SharedPreferences.setMockInitialValues({});
    await SharedPrefsService.resetForTest();
    Get.put(FontSizeController());
    final languages = Get.put(LanguageController());
    expect(languages.hasChosenLanguage, isFalse);

    await tester.pumpWidget(GetMaterialApp(
      theme: AppTheme.resolve(
        const ThemeConfig(themeId: 'sacred_radiance_dark', amoled: true),
      ),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => showLanguageChoiceSheet(context),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();

    expect(languages.currentLang.value, 'en');
    expect(languages.prayerScript.value, 'pa');
    expect(languages.hasChosenLanguage, isTrue);
    expect(find.byType(LanguageChoiceSheet), findsNothing);
  });
}
