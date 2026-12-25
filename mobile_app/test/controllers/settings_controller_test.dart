import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:just_audio/just_audio.dart';
import 'package:nitnem/controllers/mini_player_controller.dart';
import 'package:nitnem/controllers/settings_controller.dart';
import 'package:nitnem/services/cache_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
// ignore: depend_on_referenced_packages
import 'package:wakelock_plus_platform_interface/wakelock_plus_platform_interface.dart';

class _FakeWakelock extends WakelockPlusPlatformInterface {
  final List<bool> calls = [];
  bool hasActivity = true;

  @override
  Future<void> toggle({required bool enable}) async {
    calls.add(enable);
    if (!hasActivity) throw PlatformException(code: 'NoActivityException');
  }
}

class _FakeAudioPlayer extends Fake implements AudioPlayer {
  @override
  bool get playing => false;
  @override
  Stream<bool> get playingStream => const Stream.empty();
  @override
  Stream<Duration> get positionStream => const Stream.empty();
  @override
  Stream<Duration?> get durationStream => const Stream.empty();
  @override
  Future<void> stop() async {}
}

class _FakeCacheService extends CacheService {
  @override
  Future<String> getStorageUsage() async => '0 B';
}

void main() {
  late _FakeWakelock wakelock;

  Future<void> start(WidgetTester tester, {bool? savedKeepAwake}) async {
    SharedPreferences.setMockInitialValues({
      if (savedKeepAwake != null) 'keep_awake': savedKeepAwake,
    });
    await SharedPrefsService.resetForTest();
    final original = wakelockPlusPlatformInstance;
    wakelock = _FakeWakelock();
    wakelockPlusPlatformInstance = wakelock;
    addTearDown(() async {
      // Get.reset() alone skips onClose, which would leak the observers.
      await Get.delete<MiniPlayerController>(force: true);
      await Get.delete<SettingsController>(force: true);
      Get.reset();
      wakelockPlusPlatformInstance = original;
    });
    Get.put<CacheService>(_FakeCacheService());
    Get.put<AudioPlayer>(_FakeAudioPlayer());
    Get.put(SettingsController());
    Get.put(MiniPlayerController());
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  }

  Future<void> open(WidgetTester tester, {bool online = false}) async {
    final player = Get.find<MiniPlayerController>();
    player.setCurrentPrayer(
      title: 'Japji Sahib',
      hasAudio: true,
      navArgs: PrayerNavArgs(
        title: 'Japji Sahib',
        audioPath: 'a.mp3',
        transcriptPath: 'a.json',
        isOnlineAudio: online,
      ),
    );
    player.expand();
    await tester.pump();
  }

  void reopenApp(WidgetTester tester) {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
  }

  testWidgets('is on by default, but only while a prayer page is open',
      (tester) async {
    await start(tester);
    expect(Get.find<SettingsController>().isKeepAwakeEnabled.value, isTrue);
    expect(wakelock.calls, isEmpty);

    await open(tester);
    expect(wakelock.calls, [true]);

    Get.find<MiniPlayerController>().collapse();
    await tester.pump();
    expect(wakelock.calls, [true, false]);
  });

  testWidgets('releases the screen when the prayer is dismissed',
      (tester) async {
    await start(tester);
    await open(tester);
    Get.find<MiniPlayerController>().dismiss();
    await tester.pump();
    expect(wakelock.calls, [true, false]);
  });

  testWidgets('ignores the online stream player', (tester) async {
    await start(tester);
    await open(tester, online: true);
    expect(wakelock.calls, isEmpty);
  });

  testWidgets('respects a saved off choice', (tester) async {
    await start(tester, savedKeepAwake: false);
    await open(tester);
    reopenApp(tester);
    await tester.pump();
    expect(wakelock.calls, isNot(contains(true)));
  });

  testWidgets('reapplies on reopen only with a prayer page open',
      (tester) async {
    await start(tester);
    reopenApp(tester);
    await tester.pump();
    expect(wakelock.calls, isEmpty);

    await open(tester);
    reopenApp(tester);
    await tester.pump();
    expect(wakelock.calls, [true, true]);
  });

  testWidgets('survives a missing activity and retries on reopen',
      (tester) async {
    await start(tester);
    wakelock.hasActivity = false;
    await open(tester);
    expect(tester.takeException(), isNull);

    wakelock.hasActivity = true;
    wakelock.calls.clear();
    reopenApp(tester);
    await tester.pump();
    expect(wakelock.calls, [true]);
  });
}
