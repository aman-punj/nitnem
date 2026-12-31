import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/font_size_controller.dart';
import 'package:nitnem/controllers/support_form_controller.dart';
import 'package:nitnem/core/design_system/models/theme_config.dart';
import 'package:nitnem/core/design_system/theme/app_theme.dart';
import 'package:nitnem/services/localization_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:nitnem/services/support_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _UnusedSupportService implements SupportService {
  @override
  dynamic noSuchMethod(Invocation invocation) => fail('Must not submit');
}

void main() {
  testWidgets('an empty form shows the app snack bar', (tester) async {
    Get.testMode = true;
    Get.reset();
    SharedPreferences.setMockInitialValues({});
    await SharedPrefsService.resetForTest();
    Get.put(FontSizeController());
    await tester.pumpWidget(GetMaterialApp(
      theme: AppTheme.resolve(
        const ThemeConfig(themeId: 'sacred_radiance_dark', amoled: true),
      ),
      home: const Scaffold(),
    ));
    final controller = SupportFormController(
      type: SupportRequestType.feedback,
      supportService: _UnusedSupportService(),
    );
    addTearDown(controller.onClose);

    expect(await controller.submit(), isFalse);
    await tester.pumpAndSettle();

    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text(tr('support.required_body')), findsOneWidget);
    expect(Get.isSnackbarOpen, isFalse);
  });
}
