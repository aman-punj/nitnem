import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nitnem/services/app_icon_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.banisagar.app/app_icon');
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  test('maps themes to icon names on Android', () async {
    const expected = {
      'auto': 'default',
      'dark': 'default',
      'light': 'light',
      'green': 'green',
      'purple': 'purple',
    };

    for (final entry in expected.entries) {
      calls.clear();
      await AppIconService.sync(entry.key);
      expect(calls, hasLength(1));
      expect(calls.single.method, 'setIcon');
      expect(calls.single.arguments, entry.value);
    }
  });

  test('does nothing on iOS', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    await AppIconService.sync('green');
    expect(calls, isEmpty);
  });

  test('swallows MissingPluginException and PlatformException', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    await expectLater(AppIconService.sync('light'), completes);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(code: 'ERR', message: 'boom');
    });
    await expectLater(AppIconService.sync('purple'), completes);
  });
}
