import 'dart:async';
import 'dart:io';

import 'package:nitnem/services/localization_service.dart';

/// Runs before every test file. Tests look for English text, while the app's
/// own default is Punjabi.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  LocalizationService.loadForTest(
    File(LocalizationService.assetPath).readAsStringSync(),
  );
  LocalizationService.debugLanguage = 'en';
  await testMain();
}
