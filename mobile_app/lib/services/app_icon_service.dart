import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Asks Android to switch the launcher icon to match the chosen theme.
class AppIconService {
  static const _channel = MethodChannel('com.banisagar.app/app_icon');

  static Future<void> sync(String theme) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;

    final iconName = switch (theme) {
      'light' => 'light',
      'green' => 'green',
      'purple' => 'purple',
      _ => 'default',
    };

    try {
      await _channel.invokeMethod<void>('setIcon', iconName);
    } on MissingPluginException catch (e) {
      debugPrint('AppIconService.sync failed: $e');
    } on PlatformException catch (e) {
      debugPrint('AppIconService.sync failed: $e');
    }
  }
}
