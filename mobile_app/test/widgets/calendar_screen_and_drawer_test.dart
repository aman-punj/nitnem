import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/calendar_controller.dart';
import 'package:nitnem/controllers/font_size_controller.dart';
import 'package:nitnem/controllers/language_controller.dart';
import 'package:nitnem/controllers/mini_player_controller.dart';
import 'package:nitnem/core/design_system/models/app_tokens.dart';
import 'package:nitnem/core/design_system/models/theme_config.dart';
import 'package:nitnem/core/design_system/theme/app_theme.dart';
import 'package:nitnem/core/design_system/widgets/sacred_home_drawer.dart';
import 'package:nitnem/models/calendar_event.dart';
import 'package:nitnem/screens/calendar_screen.dart';
import 'package:nitnem/services/calendar_service.dart';
import 'package:nitnem/services/localization_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _StubCalendarService extends CalendarService {
  _StubCalendarService(this.result);

  CalendarLoadResult? result;

  @override
  Future<CalendarLoadResult?> fetchCalendar() async => result;
}

class _FakeMiniPlayerController extends GetxController
    implements MiniPlayerController {
  @override
  final RxBool isExpanded = true.obs;
  bool collapseCalled = false;
  bool audioStopped = false;

  @override
  void collapse() {
    collapseCalled = true;
    isExpanded.value = false;
  }

  @override
  void dismiss() {
    audioStopped = true;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

double _contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final lighter = la > lb ? la : lb;
  final darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}

ThemeData _lightTheme() => AppTheme.resolve(
      const ThemeConfig(themeId: 'sacred_radiance_light', amoled: false),
    );

ThemeData _darkTheme() => AppTheme.resolve(
      const ThemeConfig(themeId: 'sacred_radiance_dark', amoled: false),
    );

SikhCalendar _sampleCalendar() => SikhCalendar(
      schema: 1,
      samvat: 558,
      validTo: DateTime(2027, 3, 14),
      events: [
        CalendarEvent(
          id: 'past',
          date: DateTime(2027, 1, 10),
          titleEn: 'Past Event Hidden',
          titlePa: 'ਪੁਰਾਣਾ ਦਿਹਾੜਾ',
          type: CalendarEventType.historic,
          notify: false,
        ),
        CalendarEvent(
          id: 'today',
          date: DateTime(2027, 1, 14),
          titleEn: 'Sangrand (Magh)',
          titlePa: 'ਸੰਗਰਾਂਦ (ਮਾਘ)',
          type: CalendarEventType.sangrand,
          notify: true,
        ),
        CalendarEvent(
          id: 'tomorrow',
          date: DateTime(2027, 1, 15),
          titleEn: 'Parkash Gurpurab Sri Guru Gobind Singh Ji',
          titlePa: 'ਪ੍ਰਕਾਸ਼ ਗੁਰਪੁਰਬ ਸ੍ਰੀ ਗੁਰੂ ਗੋਬਿੰਦ ਸਿੰਘ ਸਾਹਿਬ ਜੀ',
          type: CalendarEventType.gurpurab,
          notify: true,
        ),
        CalendarEvent(
          id: 'next-month',
          date: DateTime(2027, 2, 20),
          titleEn: 'Birth Anniversary of Bhagat Ravidas Ji',
          titlePa: 'ਜਨਮ ਦਿਹਾੜਾ ਭਗਤ ਰਵਿਦਾਸ ਜੀ',
          type: CalendarEventType.bhagat,
          notify: false,
        ),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    Get.testMode = true;
    Get.reset();
    SharedPreferences.setMockInitialValues({});
    await SharedPrefsService.resetForTest();
    LocalizationService.debugLanguage = 'en';
    Get.put<FontSizeController>(FontSizeController(), permanent: true);
    final langCtrl = Get.put<LanguageController>(LanguageController(), permanent: true);
    langCtrl.currentLang.value = 'en';
  });

  tearDown(() {
    LocalizationService.debugLanguage = 'en';
    Get.reset();
  });

  testWidgets('CalendarScreen renders EN without overflow at 320px and 2x text', (tester) async {
    final svc = _StubCalendarService(
      CalendarLoadResult(calendar: _sampleCalendar(), source: CalendarSource.remote),
    );
    final ctrl = Get.put(CalendarController(
      service: svc,
      nowProvider: () => DateTime(2027, 1, 14, 9, 0),
    ));
    await ctrl.load();

    await tester.pumpWidget(
      GetMaterialApp(
        theme: _lightTheme(),
        home: const MediaQuery(
          data: MediaQueryData(
            size: Size(320, 800),
            textScaler: TextScaler.linear(2.0),
          ),
          child: CalendarScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Sikh Calendar'), findsOneWidget);
    expect(find.text('January 2027'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Past Event Hidden'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Past Event Hidden'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Sangrand (Magh)'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Sangrand (Magh)'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.byIcon(Icons.notifications_active_rounded), findsWidgets);
    expect(find.text('Birth Anniversary of Bhagat Ravidas Ji'), findsNothing);

    // Source line sits below the month's event cards.
    await tester.scrollUntilVisible(
      find.text('SGPC Nanakshahi calendar · Samvat 558'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('February 2027'), findsNothing);
    expect(find.text('SGPC Nanakshahi calendar · Samvat 558'), findsOneWidget);
    expect(tester.takeException(), isNull);
    Get.delete<CalendarController>(force: true);
  });

  testWidgets('CalendarScreen renders PA in dark theme without overflow at 320px and 2x text', (tester) async {
    LocalizationService.debugLanguage = 'pa';
    Get.find<LanguageController>().currentLang.value = 'pa';

    final svc = _StubCalendarService(
      CalendarLoadResult(calendar: _sampleCalendar(), source: CalendarSource.remote),
    );
    final ctrl = Get.put(CalendarController(
      service: svc,
      nowProvider: () => DateTime(2027, 1, 14, 9, 0),
    ));
    await ctrl.load();

    await tester.pumpWidget(
      GetMaterialApp(
        theme: _darkTheme(),
        home: const MediaQuery(
          data: MediaQueryData(
            size: Size(320, 800),
            textScaler: TextScaler.linear(2.0),
          ),
          child: CalendarScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('ਸਿੱਖ ਕੈਲੰਡਰ'), findsOneWidget);
    expect(find.text('ਜਨਵਰੀ 2027'), findsOneWidget);
    expect(find.text('ਪੁਰਾਣਾ ਦਿਹਾੜਾ'), findsOneWidget);
    expect(find.text('ਸੰਗਰਾਂਦ (ਮਾਘ)'), findsOneWidget);
    expect(find.byTooltip('ਪਿਛਲਾ ਮਹੀਨਾ'), findsOneWidget);
    expect(find.byTooltip('ਅਗਲਾ ਮਹੀਨਾ'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('SGPC ਨਾਨਕਸ਼ਾਹੀ ਕੈਲੰਡਰ · ਸੰਮਤ 558'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('SGPC ਨਾਨਕਸ਼ਾਹੀ ਕੈਲੰਡਰ · ਸੰਮਤ 558'), findsOneWidget);
    expect(tester.takeException(), isNull);
    Get.delete<CalendarController>(force: true);
  });

  testWidgets('CalendarScreen shows error with Retry and recovers on tap', (tester) async {
    final svc = _StubCalendarService(null);
    final ctrl = Get.put(CalendarController(
      service: svc,
      nowProvider: () => DateTime(2027, 1, 14, 9, 0),
    ));
    await ctrl.load();

    await tester.pumpWidget(
      GetMaterialApp(
        theme: _lightTheme(),
        home: const CalendarScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Retry'), findsOneWidget);

    svc.result = CalendarLoadResult(
      calendar: _sampleCalendar(),
      source: CalendarSource.remote,
    );
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('Sangrand (Magh)'), findsOneWidget);
    Get.delete<CalendarController>(force: true);
  });

  testWidgets('shows coming soon while no calendar is published, and the dates on the next open', (tester) async {
    Map<String, dynamic>? published;
    Get.put(CalendarController(
      service: CalendarService(remoteLoader: () async => published),
      nowProvider: () => DateTime(2027, 1, 14, 9, 0),
    ));

    await tester.pumpWidget(
      GetMaterialApp(theme: _lightTheme(), home: const SizedBox.shrink()),
    );
    openCalendarScreen();
    await tester.pumpAndSettle();
    expect(find.text('New calendar coming soon'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);

    Get.back<void>();
    await tester.pumpAndSettle();
    published = _sampleCalendar().toMap();
    openCalendarScreen();
    await tester.pumpAndSettle();
    expect(find.text('Sangrand (Magh)'), findsOneWidget);
    Get.back<void>();
    await tester.pumpAndSettle();
    Get.delete<CalendarController>(force: true);
  });

  testWidgets('CalendarScreen shows coming soon when expired', (tester) async {
    final svc = _StubCalendarService(
      CalendarLoadResult(calendar: _sampleCalendar(), source: CalendarSource.remote),
    );
    final ctrl = Get.put(CalendarController(
      service: svc,
      nowProvider: () => DateTime(2027, 3, 15, 9, 0),
    ));
    await ctrl.load();

    await tester.pumpWidget(
      GetMaterialApp(
        theme: _lightTheme(),
        home: const CalendarScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('New calendar coming soon'), findsOneWidget);
    Get.delete<CalendarController>(force: true);
  });

  testWidgets('Drawer card shows next event date (Today/Tomorrow) and opens screen even without data', (tester) async {
    final svc = _StubCalendarService(null);
    final ctrl = Get.put(CalendarController(
      service: svc,
      nowProvider: () => DateTime(2027, 1, 14, 9, 0),
    ));
    await ctrl.load();

    final scaffoldKey = GlobalKey<ScaffoldState>();
    await tester.pumpWidget(
      GetMaterialApp(
        theme: _darkTheme(),
        home: Scaffold(
          key: scaffoldKey,
          drawer: const SacredHomeDrawer(),
          body: const SizedBox.shrink(),
        ),
      ),
    );
    scaffoldKey.currentState!.openDrawer();
    await tester.pumpAndSettle();

    // No data: card still renders and opens CalendarScreen.
    expect(find.text('Sikh Calendar'), findsOneWidget);
    await tester.tap(find.text('Sikh Calendar'));
    await tester.pumpAndSettle();
    expect(find.byType(CalendarScreen), findsOneWidget);

    // Calling openCalendarScreen again does not stack a duplicate route.
    openCalendarScreen();
    await tester.pumpAndSettle();
    expect(find.byType(CalendarScreen), findsOneWidget);

    // Go back — should return directly to home since duplicate was prevented.
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(find.byType(CalendarScreen), findsNothing);

    // Open drawer and load data with an event today -> shows "Today".
    scaffoldKey.currentState!.openDrawer();
    await tester.pumpAndSettle();
    svc.result = CalendarLoadResult(
      calendar: _sampleCalendar(),
      source: CalendarSource.remote,
    );
    await ctrl.load();
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);

    // Move to tomorrow scenario (only Jan 15 remains) -> shows "Tomorrow".
    svc.result = CalendarLoadResult(
      calendar: SikhCalendar(
        schema: 1,
        samvat: 558,
        validTo: DateTime(2027, 3, 14),
        events: [_sampleCalendar().events[2]],
      ),
      source: CalendarSource.remote,
    );
    await ctrl.load();
    await tester.pumpAndSettle();
    expect(find.text('Tomorrow'), findsOneWidget);
    Get.delete<CalendarController>(force: true);
  });

  testWidgets('openCalendarScreen brings buried calendar to front and collapses expanded player without stopping audio', (tester) async {
    final svc = _StubCalendarService(
      CalendarLoadResult(calendar: _sampleCalendar(), source: CalendarSource.remote),
    );
    Get.put(CalendarController(
      service: svc,
      nowProvider: () => DateTime(2027, 1, 14, 9, 0),
    ));
    final player = Get.put<MiniPlayerController>(_FakeMiniPlayerController())
        as _FakeMiniPlayerController;

    await tester.pumpWidget(
      GetMaterialApp(
        theme: _darkTheme(),
        home: const Scaffold(body: Text('Home')),
      ),
    );
    await tester.pumpAndSettle();

    // Opening calendar collapses expanded player without stopping audio.
    openCalendarScreen();
    await tester.pumpAndSettle();
    expect(player.collapseCalled, isTrue);
    expect(player.isExpanded.value, isFalse);
    expect(player.audioStopped, isFalse);
    expect(find.byType(CalendarScreen), findsOneWidget);

    // Push another screen on top of CalendarScreen.
    Get.to<void>(() => const Scaffold(body: Text('Other Page')));
    await tester.pumpAndSettle();
    expect(find.text('Other Page'), findsOneWidget);

    // Re-expand player and trigger openCalendarScreen again:
    // pops back to the existing CalendarScreen and collapses the player.
    player.isExpanded.value = true;
    player.collapseCalled = false;
    openCalendarScreen();
    await tester.pumpAndSettle();
    expect(player.collapseCalled, isTrue);
    expect(find.text('Other Page'), findsNothing);
    expect(find.byType(CalendarScreen), findsOneWidget);

    // One back press returns straight to Home (never two calendar screens).
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(find.byType(CalendarScreen), findsNothing);

    Get.delete<CalendarController>(force: true);
  });

  testWidgets('openCalendarScreen works again after going back to an open sheet or dialog', (tester) async {
    Get.put(CalendarController(
      service: _StubCalendarService(
        CalendarLoadResult(calendar: _sampleCalendar(), source: CalendarSource.remote),
      ),
      nowProvider: () => DateTime(2027, 1, 14, 9, 0),
    ));
    await tester.pumpWidget(
      GetMaterialApp(
        theme: _darkTheme(),
        home: const Scaffold(body: Text('Splash')),
      ),
    );
    await tester.pumpAndSettle();
    // Home replaces the splash screen by an unnamed route, as in the app.
    unawaited(Navigator.of(tester.element(find.text('Splash'))).pushReplacement(
      PageRouteBuilder<void>(
        pageBuilder: (context, animation, secondaryAnimation) => const Scaffold(body: Text('Home')),
      ),
    ));
    await tester.pumpAndSettle();

    final openers = <void Function(BuildContext)>[
      (context) => showModalBottomSheet<void>(
            context: context,
            builder: (_) => const SizedBox(height: 200, child: Text('Popup')),
          ),
      (context) => showDialog<void>(
            context: context,
            builder: (_) => const AlertDialog(content: Text('Popup')),
          ),
    ];
    for (final open in openers) {
      open(tester.element(find.text('Home')));
      await tester.pumpAndSettle();
      for (var i = 0; i < 3; i++) {
        openCalendarScreen();
        await tester.pumpAndSettle();
        expect(find.byType(CalendarScreen), findsOneWidget);
        Get.back<void>();
        await tester.pumpAndSettle();
        expect(find.byType(CalendarScreen), findsNothing);
        expect(find.text('Popup'), findsOneWidget);
      }
      Get.back<void>();
      await tester.pumpAndSettle();
    }

    // A tap while the calendar is still sliding away opens it again.
    openCalendarScreen();
    await tester.pumpAndSettle();
    Get.back<void>();
    await tester.pump(const Duration(milliseconds: 50));
    openCalendarScreen();
    await tester.pumpAndSettle();
    expect(find.byType(CalendarScreen), findsOneWidget);
    openCalendarScreen();
    await tester.pumpAndSettle();
    expect(find.byType(CalendarScreen), findsOneWidget);
    Get.back<void>();
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(find.byType(CalendarScreen), findsNothing);

    Get.delete<CalendarController>(force: true);
  });

  test('Calendar badge tokens meet WCAG AA 4.5:1 in light and dark modes', () {
    for (final entry in <String, AppTokens>{
      'light': AppTokens.sacredRadianceLight(),
      'dark': AppTokens.sacredRadianceDark(),
    }.entries) {
      final t = entry.value;
      final todayCard = Color.alphaBlend(t.primary.withValues(alpha: 0.08), t.surface);
      final reminderBgReg =
          Color.alphaBlend(t.primary.withValues(alpha: 0.16), t.surfaceContainerLow);
      final reminderBgToday =
          Color.alphaBlend(t.primary.withValues(alpha: 0.16), todayCard);

      expect(
        _contrastRatio(t.onPrimaryContainer, t.primaryContainer),
        greaterThanOrEqualTo(4.5),
        reason: '${entry.key} Today badge',
      );
      expect(
        _contrastRatio(t.onSurface, t.surfaceContainerHigh),
        greaterThanOrEqualTo(4.5),
        reason: '${entry.key} Type badge',
      );
      expect(
        _contrastRatio(t.onSurface, reminderBgReg),
        greaterThanOrEqualTo(4.5),
        reason: '${entry.key} Reminder badge (regular card)',
      );
      expect(
        _contrastRatio(t.onSurface, reminderBgToday),
        greaterThanOrEqualTo(4.5),
        reason: '${entry.key} Reminder badge (today card)',
      );
    }
  });

  testWidgets('opens on current month, navigates prev/next, disables buttons at ends, shows past and empty months', (tester) async {
    final svc = _StubCalendarService(
      CalendarLoadResult(calendar: _sampleCalendar(), source: CalendarSource.remote),
    );
    final ctrl = Get.put(CalendarController(
      service: svc,
      nowProvider: () => DateTime(2027, 2, 5, 9, 0),
    ));
    await ctrl.load();

    await tester.pumpWidget(
      GetMaterialApp(
        theme: _lightTheme(),
        home: const CalendarScreen(),
      ),
    );
    await tester.pumpAndSettle();

    // Opens on ctrl.today month (February 2027), not first event month or DateTime.now().
    expect(find.text('February 2027'), findsOneWidget);
    expect(find.text('Birth Anniversary of Bhagat Ravidas Ji'), findsOneWidget);
    expect(find.text('Sangrand (Magh)'), findsNothing);

    final prevFinder = find.widgetWithIcon(IconButton, Icons.chevron_left_rounded);
    final nextFinder = find.widgetWithIcon(IconButton, Icons.chevron_right_rounded);
    expect(find.byTooltip('Previous month'), findsOneWidget);
    expect(find.byTooltip('Next month'), findsOneWidget);
    expect(tester.getSize(prevFinder).width, greaterThanOrEqualTo(48));
    expect(tester.getSize(prevFinder).height, greaterThanOrEqualTo(48));
    expect(tester.getSize(nextFinder).width, greaterThanOrEqualTo(48));
    expect(tester.getSize(nextFinder).height, greaterThanOrEqualTo(48));
    expect(tester.widget<IconButton>(prevFinder).onPressed, isNotNull);
    expect(tester.widget<IconButton>(nextFinder).onPressed, isNotNull);

    // Go back to January 2027 (first month in range) -> Previous disabled.
    await tester.tap(prevFinder);
    await tester.pumpAndSettle();
    expect(find.text('January 2027'), findsOneWidget);
    expect(find.text('Past Event Hidden'), findsOneWidget);
    expect(find.text('Sangrand (Magh)'), findsOneWidget);
    expect(find.text('Birth Anniversary of Bhagat Ravidas Ji'), findsNothing);
    expect(tester.widget<IconButton>(prevFinder).onPressed, isNull);
    expect(tester.widget<IconButton>(nextFinder).onPressed, isNotNull);

    // Go forward to February then March 2027 (empty month, last month = validTo).
    await tester.tap(nextFinder);
    await tester.pumpAndSettle();
    expect(find.text('February 2027'), findsOneWidget);

    await tester.tap(nextFinder);
    await tester.pumpAndSettle();
    expect(find.text('March 2027'), findsOneWidget);
    expect(find.text('No special days this month'), findsOneWidget);
    expect(find.text('Birth Anniversary of Bhagat Ravidas Ji'), findsNothing);
    expect(tester.widget<IconButton>(prevFinder).onPressed, isNotNull);
    expect(tester.widget<IconButton>(nextFinder).onPressed, isNull);

    Get.delete<CalendarController>(force: true);
  });

  testWidgets('coming soon shows for empty events list but not when only upcoming events are empty', (tester) async {
    final emptyCal = SikhCalendar(
      schema: 1,
      samvat: 558,
      validTo: DateTime(2027, 3, 14),
      events: const [],
    );
    final svc = _StubCalendarService(
      CalendarLoadResult(calendar: emptyCal, source: CalendarSource.remote),
    );
    final ctrl = Get.put(CalendarController(
      service: svc,
      nowProvider: () => DateTime(2027, 1, 14, 9, 0),
    ));
    await ctrl.load();

    await tester.pumpWidget(
      GetMaterialApp(
        theme: _lightTheme(),
        home: const CalendarScreen(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('New calendar coming soon'), findsOneWidget);

    // Reload with only a past event (upcoming is empty, not expired).
    svc.result = CalendarLoadResult(
      calendar: SikhCalendar(
        schema: 1,
        samvat: 558,
        validTo: DateTime(2027, 3, 14),
        events: [_sampleCalendar().events.first],
      ),
      source: CalendarSource.remote,
    );
    await ctrl.refreshCalendar();
    await tester.pumpAndSettle();
    expect(find.text('New calendar coming soon'), findsNothing);
    expect(find.text('January 2027'), findsOneWidget);
    expect(find.text('Past Event Hidden'), findsOneWidget);

    Get.delete<CalendarController>(force: true);
  });

  testWidgets('highlights notify vs non-notify vs plain days, keeps today ring, and exposes semantics', (tester) async {
    final cal = SikhCalendar(
      schema: 1,
      samvat: 558,
      validTo: DateTime(2027, 2, 28),
      events: [
        CalendarEvent(
          id: 'soft',
          date: DateTime(2027, 1, 10),
          titleEn: 'Soft Event',
          titlePa: 'ਸਾਦਾ ਦਿਹਾੜਾ',
          type: CalendarEventType.historic,
          notify: false,
        ),
        CalendarEvent(
          id: 'today-1',
          date: DateTime(2027, 1, 14),
          titleEn: 'Sangrand (Magh)',
          titlePa: 'ਸੰਗਰਾਂਦ (ਮਾਘ)',
          type: CalendarEventType.sangrand,
          notify: true,
        ),
        CalendarEvent(
          id: 'today-2',
          date: DateTime(2027, 1, 14),
          titleEn: 'Second Event',
          titlePa: 'ਦੂਜਾ ਦਿਹਾੜਾ',
          type: CalendarEventType.generic,
          notify: false,
        ),
      ],
    );
    final svc = _StubCalendarService(
      CalendarLoadResult(calendar: cal, source: CalendarSource.remote),
    );
    final ctrl = Get.put(CalendarController(
      service: svc,
      nowProvider: () => DateTime(2027, 1, 14, 9, 0),
    ));
    await ctrl.load();

    await tester.pumpWidget(
      GetMaterialApp(
        theme: _darkTheme(),
        home: const CalendarScreen(),
      ),
    );
    await tester.pumpAndSettle();

    // Non-notify event day (10): soft fill with thin border, no gradient.
    final softContainer = tester.widget<Container>(
      find.ancestor(of: find.text('10'), matching: find.byType(Container)).first,
    );
    final softDec = softContainer.decoration! as BoxDecoration;
    expect(softDec.gradient, isNull);
    expect(softDec.color, isNotNull);
    expect(softDec.border, isNotNull);

    // Notify + today (14): inner strong gold gradient inside outer ring border.
    final todayContainers = tester.widgetList<Container>(
      find.ancestor(of: find.text('14'), matching: find.byType(Container)),
    ).toList();
    final innerDec = todayContainers[0].decoration! as BoxDecoration;
    final outerDec = todayContainers[1].decoration! as BoxDecoration;
    expect(innerDec.gradient, isNotNull);
    expect(outerDec.border, isNotNull);

    // Plain future day (20): no fill, no border, full primary text color (not dimmed).
    final plainContainer = tester.widget<Container>(
      find.ancestor(of: find.text('20'), matching: find.byType(Container)).first,
    );
    final plainDec = plainContainer.decoration! as BoxDecoration;
    expect(plainDec.gradient, isNull);
    expect(plainDec.color, isNull);
    expect(plainDec.border, isNull);
    final plainText = tester.widget<Text>(find.text('20'));
    expect(plainText.style?.color, _darkTheme().colorScheme.onSurface);

    // Combined semantics for multiple events on today + plain day.
    final handle = tester.ensureSemantics();
    await tester.pump();
    expect(
      find.bySemanticsLabel('Today, 14 January 2027, Sangrand (Magh), Second Event'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('20 January 2027'), findsOneWidget);
    expect(find.bySemanticsLabel('10 January 2027, Soft Event'), findsOneWidget);
    handle.dispose();

    Get.delete<CalendarController>(force: true);
  });

  testWidgets('follows month change when viewing current month, stays when browsing another', (tester) async {
    var now = DateTime(2027, 1, 31, 23, 59);
    final svc = _StubCalendarService(
      CalendarLoadResult(calendar: _sampleCalendar(), source: CalendarSource.remote),
    );
    final ctrl = Get.put(CalendarController(
      service: svc,
      nowProvider: () => now,
    ));
    await ctrl.load();

    await tester.pumpWidget(
      GetMaterialApp(
        theme: _lightTheme(),
        home: const CalendarScreen(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('January 2027'), findsOneWidget);

    // Viewing current month (Jan 2027) -> midnight moves to Feb 2027 -> follows.
    now = DateTime(2027, 2, 1, 0, 1);
    ctrl.refreshDay();
    await tester.pumpAndSettle();
    expect(find.text('February 2027'), findsOneWidget);

    // Browse to March 2027 -> today moves to March? First browse back to Jan 2027.
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(find.text('January 2027'), findsOneWidget);

    // Today moves to March 2027 while user is browsing January 2027 -> stays on January.
    now = DateTime(2027, 3, 1, 0, 1);
    ctrl.refreshDay();
    await tester.pumpAndSettle();
    expect(find.text('January 2027'), findsOneWidget);

    Get.delete<CalendarController>(force: true);
  });

  testWidgets('refresh keeps browsed month when valid and clamps when range shrinks', (tester) async {
    final svc = _StubCalendarService(
      CalendarLoadResult(calendar: _sampleCalendar(), source: CalendarSource.remote),
    );
    final ctrl = Get.put(CalendarController(
      service: svc,
      nowProvider: () => DateTime(2027, 1, 14, 9, 0),
    ));
    await ctrl.load();

    await tester.pumpWidget(
      GetMaterialApp(
        theme: _lightTheme(),
        home: const CalendarScreen(),
      ),
    );
    await tester.pumpAndSettle();

    // Browse to March 2027.
    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    expect(find.text('March 2027'), findsOneWidget);

    // Refresh with same range -> stays on March 2027.
    await ctrl.refreshCalendar();
    await tester.pumpAndSettle();
    expect(find.text('March 2027'), findsOneWidget);

    // Refresh with shorter validTo (Feb 28) -> clamps to February 2027.
    svc.result = CalendarLoadResult(
      calendar: SikhCalendar(
        schema: 1,
        samvat: 558,
        validTo: DateTime(2027, 2, 28),
        events: _sampleCalendar().events,
      ),
      source: CalendarSource.remote,
    );
    await ctrl.refreshCalendar();
    await tester.pumpAndSettle();
    expect(find.text('February 2027'), findsOneWidget);

    Get.delete<CalendarController>(force: true);
  });
}
