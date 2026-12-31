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
import 'package:nitnem/core/design_system/widgets/bani_tiles.dart';
import 'package:nitnem/models/content_category.dart';
import 'package:nitnem/models/content_item.dart';
import 'package:nitnem/models/hukamnama_model.dart';
import 'package:nitnem/models/quote_model.dart';
import 'package:nitnem/screens/listing_screen.dart';
import 'package:nitnem/screens/shabads_listing_screen.dart';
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
  final Rx<HukamnamaModel?> hukamnama = Rx<HukamnamaModel?>(null);

  @override
  final RxBool isEnabled = false.obs;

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
  _FakeHomeController(List<ContentItem> items) : contentItems = items.obs;

  @override
  final RxList<ContentCategory> categories = <ContentCategory>[
    const ContentCategory(id: 'nitnem', title: 'Nitnem', displayOrder: 1),
    const ContentCategory(id: 'live', title: 'Live', displayOrder: 2),
    const ContentCategory(
      id: 'shabads',
      title: 'Shabad & Kirtan',
      displayOrder: 3,
    ),
  ].obs;

  @override
  final RxList<ContentItem> contentItems;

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
  Map<String, List<ContentItem>> get groupedContent => {};

  ContentItem? lastTapped;
  List<ContentItem>? lastQueue;

  @override
  void onContentTap(ContentItem item, {List<ContentItem>? queue}) {
    lastTapped = item;
    lastQueue = queue;
  }

  @override
  Future<void> refreshContent() async {}
}

List<ContentItem> _buildSampleCatalog() {
  final items = <ContentItem>[
    const ContentItem(
      id: 'japji-sahib',
      type: ContentType.prayer,
      titles: LocalizedTitles(en: 'Japji Sahib', pa: 'ਜਪੁਜੀ ਸਾਹਿਬ', hi: ''),
      enabled: true,
      categoryId: 'nitnem',
      displayOrder: 1,
      iconKey: 'japji',
    ),
    const ContentItem(
      id: 'harmandir-sahib-live-audio',
      type: ContentType.audio_stream,
      titles: LocalizedTitles(
        en: 'Sri Harmandir Sahib Live Audio',
        pa: 'ਸ੍ਰੀ ਹਰਿਮੰਦਰ ਸਾਹਿਬ ਲਾਈਵ ਕੀਰਤਨ',
        hi: '',
      ),
      enabled: true,
      artist: 'SGPC Sri Amritsar',
      categoryId: 'live',
      displayOrder: 1,
    ),
    const ContentItem(
      id: 'golden-temple-live',
      type: ContentType.youtube_live,
      titles: LocalizedTitles(
        en: 'Golden Temple Live',
        pa: 'ਹਰਿਮੰਦਰ ਸਾਹਿਬ ਲਾਈਵ',
        hi: '',
      ),
      enabled: true,
      categoryId: 'live',
      displayOrder: 2,
    ),
  ];

  for (var i = 1; i <= 7; i++) {
    items.add(
      ContentItem(
        id: 'shabad-$i',
        type: ContentType.shabad,
        titles: LocalizedTitles(
          en: 'Shabad Track $i',
          pa: 'ਸ਼ਬਦ $i',
          hi: '',
        ),
        enabled: true,
        artist: i.isEven ? 'Bhai Nirmal Singh Ji' : 'Bhai Harjinder Singh Ji',
        durationSeconds: 300 + i * 30,
        categoryId: 'shabads',
        displayOrder: i,
      ),
    );
  }
  return items;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    Get.testMode = true;
    Get.reset();
    SharedPreferences.setMockInitialValues({'language': 'en'});
    await SharedPrefsService.resetForTest();

    Get.put<FontSizeController>(FontSizeController(), permanent: true);
    Get.put<LanguageController>(LanguageController(), permanent: true);
    Get.put<CacheService>(_FakeCacheService(), permanent: true);
    Get.put<SettingsController>(SettingsController(), permanent: true);
    Get.put<StreakController>(
      StreakController(prefs: SharedPrefsService.instance),
      permanent: true,
    );
    Get.put<HukamnamaController>(_FakeHukamnamaController(), permanent: true);
    Get.put<QuoteController>(_FakeQuoteController(), permanent: true);
    Get.put<HomeController>(
      _FakeHomeController(_buildSampleCatalog()),
      permanent: true,
    );
  });

  tearDown(() {
    Get.reset();
  });

  ThemeData testTheme() => AppTheme.resolve(
        const ThemeConfig(themeId: 'sacred_radiance_dark', amoled: true),
      );

  testWidgets('ListingScreen caps Home Shabad at 5, shows See all, and filters via chips', (tester) async {
    await tester.pumpWidget(
      GetMaterialApp(
        theme: testTheme(),
        home: const Scaffold(
          body: ListingScreen(),
        ),
      ),
    );
    await tester.pump();

    // Filter chips rendered
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Nitnem'), findsNWidgets(2)); // chip + section heading
    expect(find.text('Shabad'), findsOneWidget);
    expect(find.text('Live'), findsNWidgets(2)); // chip + section heading

    // Live badges (scroll into view now that the sacred hero sits above the list)
    await tester.scrollUntilVisible(
      find.text('VIDEO'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('LIVE'), findsOneWidget);
    expect(find.text('VIDEO'), findsOneWidget);

    // Scroll to Shabad section and verify 5-item cap + See all button
    await tester.scrollUntilVisible(
      find.text('See all (7)'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('See all (7)'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Shabad Track 1'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Shabad Track 1'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('See all 7 Shabad & Kirtan'),
      250,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Shabad Track 5'), findsOneWidget);
    expect(find.text('Shabad Track 6'), findsNothing);
    expect(find.text('Shabad Track 7'), findsNothing);

    // Filter to Live chip only (header stays visible with Japji Sahib, list filters to live)
    tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .jumpTo(0);
    await tester.pump();
    await tester.tap(find.text('Live').first);
    await tester.pump();

    expect(find.byType(BaniListTile), findsNothing);
    expect(find.text('Sri Harmandir Sahib Live Audio'), findsOneWidget);
    expect(find.text('Shabad Track 1'), findsNothing);
  });

  testWidgets('ShabadsListingScreen displays all Shabad and supports search & Ragi filter', (tester) async {
    await tester.pumpWidget(
      GetMaterialApp(
        theme: testTheme(),
        home: const ShabadsListingScreen(),
      ),
    );
    await tester.pump();

    expect(find.text('Shabad Track 1'), findsOneWidget);
    expect(find.text('All Ragis'), findsOneWidget);
    expect(find.text('Bhai Harjinder Singh Ji'), findsWidgets);

    // Filter by artist chip
    await tester.tap(find.text('Bhai Nirmal Singh Ji').first);
    await tester.pump();
    expect(find.text('Shabad Track 1'), findsNothing);
    expect(find.text('Shabad Track 4'), findsOneWidget);

    // Search within filtered artist
    await tester.enterText(find.byType(TextField), 'Track 4');
    await tester.pump();
    expect(find.text('Shabad Track 4'), findsOneWidget);
    expect(find.text('Shabad Track 5'), findsNothing);
    expect(find.text('Shabad Track 6'), findsNothing);

    // Tapping a search result passes the full selected-ragi queue (ignoring search text).
    await tester.tap(find.text('Shabad Track 4'));
    await tester.pump();
    final fakeHome = Get.find<HomeController>() as _FakeHomeController;
    expect(fakeHome.lastTapped?.id, 'shabad-4');
    expect(
      fakeHome.lastQueue?.map((e) => e.id).toList(),
      ['shabad-2', 'shabad-4', 'shabad-6'],
    );
  });
}
