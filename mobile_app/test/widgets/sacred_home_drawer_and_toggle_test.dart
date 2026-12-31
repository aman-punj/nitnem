import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/font_size_controller.dart';
import 'package:nitnem/controllers/home_controller.dart';
import 'package:nitnem/controllers/hukamnama_controller.dart';
import 'package:nitnem/controllers/language_controller.dart';
import 'package:nitnem/controllers/quote_controller.dart';
import 'package:nitnem/controllers/settings_controller.dart';
import 'package:nitnem/controllers/streak_controller.dart';
import 'package:nitnem/core/design_system/models/theme_config.dart';
import 'package:nitnem/core/design_system/theme/app_theme.dart';
import 'package:nitnem/core/design_system/widgets/sacred_home_drawer.dart';
import 'package:nitnem/models/content_category.dart';
import 'package:nitnem/models/content_item.dart';
import 'package:nitnem/models/hukamnama_model.dart';
import 'package:nitnem/models/quote_model.dart';
import 'package:nitnem/screens/listing_screen.dart';
import 'package:nitnem/screens/shabads_listing_screen.dart';
import 'package:nitnem/screens/streak_screen.dart';
import 'package:nitnem/services/cache_service.dart';
import 'package:nitnem/services/shared_prefs_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeCacheService extends CacheService {
  @override
  Future<String> getStorageUsage() async => '0.0 MB';
}

class _FakeHukamnamaController extends GetxController
    implements HukamnamaController {
  @override
  final Rx<HukamnamaModel?> hukamnama = Rx<HukamnamaModel?>(
    const HukamnamaModel(
      date: '2026-12-12',
      gurmukhi: 'ਤਿਲੰਗ ਘਰੁ ੨ ਮਹਲਾ ੫ ॥\nਤੁਧੁ ਬਿਨੁ ਦੂਜਾ ਨਾਹੀ ਕੋਇ ॥',
      translationEnglish: 'Tilang, Fifth Mehl',
      translationPunjabi: '',
      source: 'SGPC',
    ),
  );

  @override
  final RxBool isEnabled = true.obs;

  @override
  void markSheetShown() {}

  @override
  Future<void> refreshHukamnama() async {}

  @override
  bool shouldShowTodaySheet() => false;
}

class _FakeQuoteController extends GetxController implements QuoteController {
  final _homeQuote = const QuoteModel(text: '').obs;
  final _settingsQuote = const QuoteModel(text: '').obs;

  @override
  QuoteModel get homeQuote => _homeQuote.value;

  @override
  QuoteModel get quote => _settingsQuote.value;

  @override
  Future<void> refreshQuotes() async {}
}

class _FakeHomeController extends GetxController implements HomeController {
  @override
  final RxList<ContentCategory> categories = <ContentCategory>[
    const ContentCategory(
      id: 'nitnem',
      title: 'Nitnem',
      displayOrder: 1,
    ),
  ].obs;

  @override
  final RxList<ContentItem> contentItems = <ContentItem>[
    const ContentItem(
      id: 'japji-sahib',
      type: ContentType.prayer,
      titles: LocalizedTitles(en: 'Japji Sahib', pa: 'ਜਪਜੀ ਸਾਹਿਬ', hi: ''),
      enabled: true,
      categoryId: 'nitnem',
      displayOrder: 1,
      iconKey: 'japji',
    ),
    const ContentItem(
      id: 'jaap-sahib',
      type: ContentType.prayer,
      titles: LocalizedTitles(en: 'Jaap Sahib', pa: 'ਜਾਪੁ ਸਾਹਿਬ', hi: ''),
      enabled: true,
      categoryId: 'nitnem',
      displayOrder: 2,
      iconKey: 'jaap',
    ),
  ].obs;

  @override
  final RxBool isLoading = false.obs;

  @override
  final RxString searchQuery = ''.obs;

  @override
  List<ContentItem> get shabadItems => contentItems
      .where((item) => item.enabled && item.type == ContentType.shabad)
      .toList();

  @override
  List<ContentItem> get liveAudioItems => contentItems
      .where((item) => item.enabled && item.type == ContentType.audio_stream)
      .toList();

  @override
  Map<String, List<ContentItem>> get groupedContent => {'nitnem': contentItems};

  @override
  void onContentTap(ContentItem item, {List<ContentItem>? queue}) {}

  @override
  Future<void> refreshContent() async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SettingsController settingsCtrl;
  late StreakController streakCtrl;

  setUp(() async {
    Get.testMode = true;
    Get.reset();
    SharedPreferences.setMockInitialValues({});
    await SharedPrefsService.resetForTest();

    Get.put<FontSizeController>(FontSizeController(), permanent: true);
    Get.put<LanguageController>(LanguageController(), permanent: true);
    Get.put<CacheService>(_FakeCacheService(), permanent: true);
    settingsCtrl = Get.put<SettingsController>(SettingsController(), permanent: true);
    streakCtrl = Get.put<StreakController>(
      StreakController(prefs: SharedPrefsService.instance),
      permanent: true,
    );
    Get.put<HukamnamaController>(_FakeHukamnamaController(), permanent: true);
    Get.put<QuoteController>(_FakeQuoteController(), permanent: true);
    Get.put<HomeController>(_FakeHomeController(), permanent: true);

    await streakCtrl.recordPrayerCompletion('japji-sahib');
  });

  tearDown(() {
    Get.reset();
  });

  ThemeData testTheme() => AppTheme.resolve(
        const ThemeConfig(themeId: 'sacred_radiance_dark', amoled: true),
      );

  test('SettingsController persists showHukamnamaOnHome preference', () {
    expect(settingsCtrl.showHukamnamaOnHome.value, isFalse);

    settingsCtrl.toggleShowHukamnamaOnHome(true);
    expect(settingsCtrl.showHukamnamaOnHome.value, isTrue);
    expect(SharedPrefsService.getBool('show_hukamnama_on_home'), isTrue);

    settingsCtrl.toggleShowHukamnamaOnHome(false);
    expect(settingsCtrl.showHukamnamaOnHome.value, isFalse);
    expect(SharedPrefsService.getBool('show_hukamnama_on_home'), isFalse);
  });

  testWidgets('SacredHomeDrawer renders streak, today Bani completion, Hukamnama, and Settings', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: testTheme(),
        home: const Scaffold(
          body: SacredHomeDrawer(),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Bani Sagar'), findsOneWidget);
    expect(find.text('1 Day Streak'), findsOneWidget);
    expect(find.text('Today · 1/2 Banis'), findsOneWidget);
    expect(find.text('HUKAMNAMA SAHIB'), findsOneWidget);
    expect(find.text('Reminders'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
  });

  testWidgets('Navigating to StreakScreen from ListingScreen does not trigger Obx setState during build', (tester) async {
    await tester.pumpWidget(
      GetMaterialApp(
        theme: testTheme(),
        home: const Scaffold(
          body: ListingScreen(),
        ),
      ),
    );
    await tester.pump();

    Get.to(() => const StreakScreen());
    await tester.pumpAndSettle();

    expect(find.text('Nitnem Journey'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('ListingScreen minimal Hukamnama bar responds to Settings toggle and shows today count', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: testTheme(),
        home: const Scaffold(
          body: ListingScreen(),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Hukamnama Sahib'), findsNothing);
    expect(find.text('Today · 1/2'), findsOneWidget);

    settingsCtrl.toggleShowHukamnamaOnHome(true);
    await tester.pump();

    expect(find.text('Hukamnama Sahib'), findsOneWidget);
    expect(find.text('Today · 1/2'), findsOneWidget);

    settingsCtrl.toggleShowHukamnamaOnHome(false);
    await tester.pump();

    expect(find.text('Hukamnama Sahib'), findsNothing);
    expect(find.text('Today · 1/2'), findsOneWidget);
  });

  testWidgets('SacredHomeDrawer Shabad & Kirtan card navigates to ShabadsListingScreen', (tester) async {
    await tester.pumpWidget(
      GetMaterialApp(
        theme: testTheme(),
        home: const Scaffold(
          body: SacredHomeDrawer(),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Shabad & Kirtan'));
    await tester.pumpAndSettle();

    expect(find.byType(ShabadsListingScreen), findsOneWidget);
  });
}
