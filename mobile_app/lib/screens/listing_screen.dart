import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/home_controller.dart';
import 'package:nitnem/controllers/hukamnama_controller.dart';
import 'package:nitnem/controllers/language_controller.dart';
import 'package:nitnem/controllers/mini_player_controller.dart';
import 'package:nitnem/controllers/settings_controller.dart';
import 'package:nitnem/controllers/streak_controller.dart';
import 'package:nitnem/core/design_system/theme/sacred_art.dart';
import 'package:nitnem/core/design_system/tokens/colors.dart';
import 'package:nitnem/core/design_system/tokens/typography.dart';
import 'package:nitnem/core/design_system/widgets/bani_tiles.dart';
import 'package:nitnem/core/design_system/widgets/offline_notice.dart';
import 'package:nitnem/core/design_system/widgets/sacred_home_hero.dart';
import 'package:nitnem/services/connectivity_service.dart';
import 'package:nitnem/core/design_system/widgets/shabad_and_live_tiles.dart';
import 'package:nitnem/models/content_category.dart';
import 'package:nitnem/screens/hukamnama_screen.dart';
import 'package:nitnem/screens/shabads_listing_screen.dart';
import 'package:nitnem/models/content_item.dart';
import 'package:nitnem/models/hukamnama_model.dart';
import 'package:nitnem/controllers/quote_controller.dart';
import 'package:nitnem/core/design_system/tokens/radius.dart';
import 'package:nitnem/core/design_system/tokens/spacing.dart';
import 'package:nitnem/services/content_grouping_service.dart';
import 'package:nitnem/services/localization_service.dart';

enum _HomeFilter { all, nitnem, shabads, live }

class ListingScreen extends StatefulWidget {
  const ListingScreen({super.key, this.dayBand});

  final DayBand? dayBand;

  @override
  State<ListingScreen> createState() => _ListingScreenState();
}

class _ListingScreenState extends State<ListingScreen> {
  static const int _homeShabadLimit = 5;

  _HomeFilter _selectedFilter = _HomeFilter.all;

  bool _matchesFilter(ContentItem item, _HomeFilter filter) {
    switch (filter) {
      case _HomeFilter.all:
        return true;
      case _HomeFilter.nitnem:
        return item.type == ContentType.prayer;
      case _HomeFilter.shabads:
        return item.type == ContentType.shabad;
      case _HomeFilter.live:
        return item.type == ContentType.audio_stream ||
            item.type == ContentType.youtube_live;
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<HomeController>();
    final c = SacredColors.of(context);
    final art = SacredArt.maybeOf(context);

    final langController = Get.find<LanguageController>();

    return Obx(() {
      if (controller.isLoading.value && controller.contentItems.isEmpty) {
        return Center(
          child: CircularProgressIndicator(
            color: c.primaryAccent,
            strokeWidth: 2,
          ),
        );
      }

      final currentLang = langController.currentLang.value;
      final searchQuery = controller.searchQuery.value;
      final groupedContent = ContentGroupingService.groupByCategory(
        controller.contentItems,
        searchQuery: searchQuery,
      );
      final categoryMap = {
        for (final category in controller.categories) category.id: category
      };

      final allItems = groupedContent.values.expand((list) => list).toList();
      final hasPrayers =
          allItems.any((item) => item.type == ContentType.prayer);
      final hasShabads =
          allItems.any((item) => item.type == ContentType.shabad);
      final hasLive = allItems.any((item) =>
          item.type == ContentType.audio_stream ||
          item.type == ContentType.youtube_live);
      final showFilterChips = hasShabads || hasLive;

      final availableFilters = <_HomeFilter>[
        _HomeFilter.all,
        if (hasPrayers) _HomeFilter.nitnem,
        if (hasShabads) _HomeFilter.shabads,
        if (hasLive) _HomeFilter.live,
      ];
      final effectiveFilter = availableFilters.contains(_selectedFilter)
          ? _selectedFilter
          : _HomeFilter.all;

      final allCategoryIds = groupedContent.keys.toList();
      final sortedCategoryIds = ContentGroupingService.getSortedCategoryIds(
          allCategoryIds, categoryMap);

      final isOfflineEmpty = controller.contentItems.isEmpty &&
          !controller.isLoading.value &&
          Get.isRegistered<ConnectivityService>() &&
          !Get.find<ConnectivityService>().isConnected;

      final List<ContentItem> countedPrayers = <ContentItem>[];
      final List<ContentItem> allPrayerItems = <ContentItem>[];
      for (final categoryId in sortedCategoryIds) {
        final rawItems = groupedContent[categoryId];
        if (rawItems == null || rawItems.isEmpty) continue;
        final catPrayers =
            rawItems.where((item) => item.type == ContentType.prayer).toList();
        if (catPrayers.isNotEmpty) {
          allPrayerItems.addAll(catPrayers);
          if (countedPrayers.isEmpty) {
            countedPrayers.addAll(catPrayers);
          }
        }
      }

      final showHero = art != null &&
          !isOfflineEmpty &&
          controller.contentItems.isNotEmpty &&
          countedPrayers.isNotEmpty;

      final bodySlivers = <Widget>[
        // ─── Minimal Hukamnama Strip (optional via Settings) ───────────
        const SliverToBoxAdapter(child: _MinimalHukamnamaBar()),

        // ─── Variant D Filter Chips ────────────────────────────────────
        if (showFilterChips)
          SliverToBoxAdapter(
            child: _buildFilterChips(
              c,
              art,
              availableFilters,
              effectiveFilter,
            ),
          ),

        // ─── Search Bar ───────────────────────────────────────────────
        // SliverToBoxAdapter(
        //   child: Padding(
        //     padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        //     child: Container(
        //       decoration: BoxDecoration(
        //         color: c.surfaceContainerLow.withValues(alpha: 0.5),
        //         borderRadius: BorderRadius.circular(25),
        //         border: Border.all(
        //           color: c.borderGold.withValues(alpha: 0.1),
        //         ),
        //         boxShadow: [
        //           BoxShadow(
        //             color: c.primaryAccent.withValues(alpha: 0.05),
        //             blurRadius: 20,
        //           ),
        //         ],
        //       ),
        //       child: TextField(
        //         style: TextStyle(color: c.textPrimary),
        //         decoration: InputDecoration(
        //           hintText: 'Search for a Bani or Shabad...',
        //           hintStyle: TextStyle(
        //             color: c.textSecondary.withValues(alpha: 0.4),
        //           ),
        //           prefixIcon: Icon(
        //             Icons.search,
        //             color: c.primaryAccent,
        //             size: 20,
        //           ),
        //           border: InputBorder.none,
        //           contentPadding: const EdgeInsets.symmetric(vertical: 16),
        //         ),
        //         onChanged: (val) {
        //           controller.searchQuery.value = val;
        //         },
        //       ),
        //     ),
        //   ),
        // ),

        // ─── Content Sections ─────────────────────────────────────────
        ..._buildCategorySections(
          sortedCategoryIds,
          categoryMap,
          groupedContent,
          controller,
          c,
          currentLang,
          effectiveFilter,
        ),

        SliverToBoxAdapter(child: _QuoteCard()),
        const SliverToBoxAdapter(child: SizedBox(height: 32)),
      ];

      final scrollView = CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        slivers: [
          if (showHero) ...[
            _buildSacredHeaderSliver(
              context: context,
              art: art,
              countedPrayers: countedPrayers,
              allPrayerItems: allPrayerItems,
              currentLang: currentLang,
              controller: controller,
            ),
            DecoratedSliver(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
              ),
              sliver: SliverMainAxisGroup(
                slivers: [
                  ...bodySlivers,
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ] else
            ...bodySlivers,
        ],
      );

      return GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        behavior: HitTestBehavior.translucent,
        child: RefreshIndicator(
          color: c.primaryAccent,
          backgroundColor: c.surfacePrimary,
          onRefresh: () async {
            final futures = <Future>[];
            futures.add(controller.refreshContent());
            if (Get.isRegistered<HukamnamaController>()) {
              futures.add(Get.find<HukamnamaController>().refreshHukamnama());
            }
            if (Get.isRegistered<QuoteController>()) {
              futures.add(Get.find<QuoteController>().refreshQuotes());
            }
            await Future.wait(futures);
          },
          child: art != null && !showHero
              ? ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (bounds) {
                    final stop = bounds.height > 0
                        ? (20.0 / bounds.height).clamp(0.0, 0.15)
                        : 0.0;
                    return LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0.0, stop, 1.0],
                      colors: const [
                        Colors.transparent,
                        Colors.white,
                        Colors.white,
                      ],
                    ).createShader(bounds);
                  },
                  child: scrollView,
                )
              : scrollView,
        ),
      );
    });
  }

  Widget _buildSacredHeaderSliver({
    required BuildContext context,
    required SacredArt art,
    required List<ContentItem> countedPrayers,
    required List<ContentItem> allPrayerItems,
    required String currentLang,
    required HomeController controller,
  }) {
    final media = MediaQuery.of(context);
    final cs = Theme.of(context).colorScheme;
    final textDirection = Directionality.of(context);
    final band = widget.dayBand ?? dayBandForTime(DateTime.now());
    // Scaffold removes the status bar padding from its body, so read it from
    // the view to line this gradient up with the one behind the app bar.
    final topInset =
        MediaQueryData.fromView(View.of(context)).viewPadding.top +
            kToolbarHeight;

    Widget buildHeader(Set<String> completedIds) {
      final litCount =
          countedPrayers.where((p) => completedIds.contains(p.id)).length;
      final nextPrayer = selectHeroPrayer(
        now: DateTime.now(),
        nitnem: countedPrayers,
        allPrayers: allPrayerItems,
        completedIds: completedIds,
      );
      // Home fills the screen width. A SliverLayoutBuilder would measure the
      // title again on every scroll frame.
      return SliverPersistentHeader(
        pinned: true,
        delegate: SacredHomeHeaderDelegate.measure(
          art: art,
          dayBand: band,
          screenHeight: media.size.height,
          topInset: topInset,
          width: media.size.width,
          devicePixelRatio: media.devicePixelRatio,
          textScaler: media.textScaler,
          textDirection: textDirection,
          totalPrayers: countedPrayers.length,
          litCount: litCount,
          nextPrayer: nextPrayer,
          currentLang: currentLang,
          onPlay: controller.onContentTap,
          onSurface: cs.onSurface,
          surface: cs.surface,
        ),
      );
    }

    if (!Get.isRegistered<StreakController>()) {
      return buildHeader(const {});
    }

    final streakCtrl = Get.find<StreakController>();
    return Obx(() => buildHeader(
          streakCtrl.todayCompletedPrayerIds.toSet(),
        ));
  }

  Widget _buildFilterChips(
    SacredColors c,
    SacredArt? art,
    List<_HomeFilter> filters,
    _HomeFilter active,
  ) {
    String labelFor(_HomeFilter filter) {
      switch (filter) {
        case _HomeFilter.all:
          return tr('listing.filter_all');
        case _HomeFilter.nitnem:
          return tr('common.nitnem');
        case _HomeFilter.shabads:
          return tr('listing.filter_shabad');
        case _HomeFilter.live:
          return tr('listing.filter_live');
      }
    }

    return Padding(
      padding: const EdgeInsets.only(top: SacredSpacing.sm),
      child: SizedBox(
        height: 36,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: SacredSpacing.marginMobile),
          itemCount: filters.length,
          separatorBuilder: (_, __) => const SizedBox(width: SacredSpacing.base),
          itemBuilder: (context, index) {
            final f = filters[index];
            final selected = f == active;
            return InkWell(
              borderRadius: BorderRadius.circular(SacredRadius.full),
              onTap: () => setState(() => _selectedFilter = f),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  color: selected
                      ? (art == null ? c.primaryAccent : null)
                      : c.surfaceContainerLow,
                  gradient: selected && art != null ? art.accentGradient : null,
                  borderRadius: BorderRadius.circular(SacredRadius.full),
                  border: Border.all(
                    color: selected
                        ? Colors.transparent
                        : c.borderGold.withValues(alpha: 0.2),
                  ),
                ),
                child: Text(
                  labelFor(f),
                  style: SacredTypography.labelSm.copyWith(
                    fontSize: 12,
                    letterSpacing:
                        LocalizationService.languageCode == 'en' ? 0.6 : 0,
                    color: selected
                        ? (art?.onAccent ?? c.onPrimary)
                        : c.textSecondary,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  List<Widget> _buildCategorySections(
    List<String> orderedCategoryIds,
    Map<String, ContentCategory> categoryMap,
    Map<String, List<ContentItem>> groupedContent,
    HomeController controller,
    SacredColors c,
    String currentLang,
    _HomeFilter activeFilter,
  ) {
    final sections = <Widget>[];

    if (controller.contentItems.isEmpty && !controller.isLoading.value) {
      final isOffline = Get.isRegistered<ConnectivityService>() &&
          !Get.find<ConnectivityService>().isConnected;
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: isOffline
              ? OfflineNotice(
                  message: tr('offline.turn_on_internet'),
                  isOffline: true,
                  onRetry: controller.refreshContent,
                )
              : Center(
                  child: Text(
                    tr('listing.empty'),
                    style: TextStyle(color: c.textSecondary),
                  ),
                ),
        ),
      ];
    }

    for (final categoryId in orderedCategoryIds) {
      final rawItems = groupedContent[categoryId];
      if (rawItems == null || rawItems.isEmpty) continue;

      final items = rawItems
          .where((item) => _matchesFilter(item, activeFilter))
          .toList();
      if (items.isEmpty) continue;

      final category = categoryMap[categoryId];
      final title =
          ContentGroupingService.getCategoryDisplayTitle(categoryId, category);
      final iconKey = category?.iconKey;

      final prayerItems =
          items.where((item) => item.type == ContentType.prayer).toList();
      final isShabadSection =
          items.every((item) => item.type == ContentType.shabad);
      final hasAnyShabad =
          items.any((item) => item.type == ContentType.shabad);
      final sectionShabadQueue = hasAnyShabad
          ? (controller.contentItems
              .where((item) =>
                  item.enabled &&
                  item.categoryId == categoryId &&
                  item.type == ContentType.shabad)
              .toList()
            ..sort((a, b) => a.displayOrder.compareTo(b.displayOrder)))
          : const <ContentItem>[];
      final hasMoreShabads =
          isShabadSection && items.length > _homeShabadLimit;
      final visibleItems = hasMoreShabads
          ? items.take(_homeShabadLimit).toList()
          : items;

      void openAllShabads() {
        Get.to(
          () => ShabadsListingScreen(
            title: title,
            categoryId: categoryId,
          ),
        );
      }

      sections.add(
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 18, 24, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: SacredTypography.headlineMd.copyWith(
                      color: c.textPrimary,
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      letterSpacing:
                          LocalizationService.languageCode == 'en' ? 0.5 : 0,
                    ),
                  ),
                ),
                if (prayerItems.isNotEmpty &&
                    Get.isRegistered<StreakController>())
                  Obx(() {
                    final completedIds =
                        Get.find<StreakController>().todayCompletedPrayerIds;
                    final doneCount = prayerItems
                        .where((p) => completedIds.contains(p.id))
                        .length;
                    return Text(
                      tr('listing.today_progress', {
                        'done': doneCount,
                        'total': prayerItems.length,
                      }),
                      style: SacredTypography.meta.copyWith(
                        color: doneCount == prayerItems.length
                            ? c.primary
                            : c.textSecondary,
                      ),
                    );
                  })
                else if (isShabadSection)
                  InkWell(
                    borderRadius: BorderRadius.circular(SacredRadius.full),
                    onTap: openAllShabads,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            hasMoreShabads
                                ? tr(
                                    'listing.see_all_count',
                                    {'count': items.length},
                                  )
                                : tr('listing.see_all'),
                            style: SacredTypography.meta.copyWith(
                              color: c.primaryAccent,
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 14,
                            color: c.primaryAccent,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );

      sections.add(
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final item = visibleItems[index];

                final primaryTitle = item.titles.getForLanguage(currentLang);
                final subtitleTitle =
                    currentLang != 'pa' ? item.titles.pa : item.titles.en;

                if (item.type == ContentType.youtube_live ||
                    item.type == ContentType.audio_stream) {
                  return _buildLiveTile(
                    item: item,
                    primaryTitle: primaryTitle,
                    subtitleTitle: subtitleTitle,
                    onTap: () => controller.onContentTap(item),
                  );
                }

                if (item.type == ContentType.shabad) {
                  return _buildShabadTile(
                    item: item,
                    primaryTitle: primaryTitle,
                    secondaryTitle: subtitleTitle,
                    onTap: () => controller.onContentTap(
                      item,
                      queue: sectionShabadQueue,
                    ),
                  );
                }

                final resolvedIconKey = item.iconKey ?? iconKey;
                final isCompleted = Get.isRegistered<StreakController>() &&
                    Get.find<StreakController>().isPrayerCompletedToday(item.id);
                return BaniListTile(
                  gurmukhiTitle: primaryTitle,
                  englishTitle: subtitleTitle,
                  iconAsset: _getSvgAsset(resolvedIconKey),
                  iconUrl: item.iconUrl,
                  isCompleted: isCompleted,
                  onTap: () => controller.onContentTap(item),
                );
              },
              childCount: visibleItems.length,
            ),
          ),
        ),
      );

      if (hasMoreShabads) {
        sections.add(
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 4),
              child: OutlinedButton(
                onPressed: openAllShabads,
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.primaryAccent,
                  side: BorderSide(
                    color: c.borderGold.withValues(alpha: 0.3),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(SacredRadius.md),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                child: Text(
                  tr('listing.see_all_shabads', {'count': items.length}),
                  textAlign: TextAlign.center,
                  style: SacredTypography.bodySm.copyWith(
                    color: c.primaryAccent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        );
      }

      sections.add(const SliverToBoxAdapter(child: SizedBox(height: 4)));
    }

    return sections;
  }

  Widget _buildShabadTile({
    required ContentItem item,
    required String primaryTitle,
    required String secondaryTitle,
    required VoidCallback onTap,
  }) {
    if (!Get.isRegistered<MiniPlayerController>()) {
      return ShabadAudioTile(
        primaryTitle: primaryTitle,
        secondaryTitle: secondaryTitle,
        artist: item.artist ?? item.sourceName,
        durationSeconds: item.durationSeconds,
        onTap: onTap,
      );
    }

    final miniCtrl = Get.find<MiniPlayerController>();
    return Obx(() {
      final isPlaying = miniCtrl.isPlaying.value &&
          miniCtrl.navArgs?.contentItem?.id == item.id;
      return ShabadAudioTile(
        primaryTitle: primaryTitle,
        secondaryTitle: secondaryTitle,
        artist: item.artist ?? item.sourceName,
        durationSeconds: item.durationSeconds,
        isPlaying: isPlaying,
        onTap: onTap,
      );
    });
  }

  Widget _buildLiveTile({
    required ContentItem item,
    required String primaryTitle,
    required String subtitleTitle,
    required VoidCallback onTap,
  }) {
    final subtitle = (item.artist != null && item.artist!.isNotEmpty)
        ? item.artist!
        : (item.sourceName != null && item.sourceName!.isNotEmpty
            ? item.sourceName!
            : subtitleTitle);

    if (!Get.isRegistered<MiniPlayerController>()) {
      return LiveStreamTile(
        type: item.type,
        primaryTitle: primaryTitle,
        subtitle: subtitle,
        onTap: onTap,
      );
    }

    final miniCtrl = Get.find<MiniPlayerController>();
    return Obx(() {
      final isPlaying = miniCtrl.isPlaying.value &&
          miniCtrl.navArgs?.contentItem?.id == item.id;
      return LiveStreamTile(
        type: item.type,
        primaryTitle: primaryTitle,
        subtitle: subtitle,
        isPlaying: isPlaying,
        onTap: onTap,
      );
    });
  }

  String _getSvgAsset(String? iconKey) {
    switch (iconKey?.toLowerCase()) {
      // Per-prayer icons
      case 'japji':       return 'assets/icons/ic_japji.svg';
      case 'jaap':        return 'assets/icons/ic_jaap.svg';
      case 'tav-prasad':  return 'assets/icons/ic_tav_prasad.svg';
      case 'chaupai':     return 'assets/icons/ic_chaupai.svg';
      case 'anand':       return 'assets/icons/ic_anand.svg';
      case 'rehras':      return 'assets/icons/ic_rehras.svg';
      case 'sohila':      return 'assets/icons/ic_sohila.svg';
      // Category icons
      case 'morning':     return 'assets/icons/ic_morning.svg';
      case 'evening':     return 'assets/icons/ic_evening.svg';
      case 'daily':       return 'assets/icons/ic_daily.svg';
      case 'nitnem':      return 'assets/icons/ic_nitnem_cat.svg';
      case 'live':        return 'assets/icons/ic_live.svg';
      // Legacy category icons (backward compat)
      case 'sun':         return 'assets/icons/ic_sun.svg';
      case 'moon':        return 'assets/icons/ic_moon.svg';
      case 'star':        return 'assets/icons/ic_star.svg';
      case 'shield':      return 'assets/icons/ic_shield.svg';
      case 'heart':       return 'assets/icons/ic_heart.svg';
      case 'book':        return 'assets/icons/ic_book.svg';
      default:            return 'assets/icons/ic_bani.svg';
    }
  }
}

// ── Quote card ────────────────────────────────────────────────────────────────

class _QuoteCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    return Obx(() {
      final q = Get.find<QuoteController>().homeQuote;
      if (q.text.isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: SacredSpacing.md,
          vertical: SacredSpacing.md,
        ),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(SacredSpacing.gutter),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(SacredRadius.md),
            border: Border.all(color: c.primaryAccent.withValues(alpha: 0.2)),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                c.primaryAccent.withValues(alpha: 0.06),
                c.surfaceContainerLow.withValues(alpha: 0.4),
              ],
            ),
          ),
          child: Column(
            children: [
              Text(
                '"${q.text}"',
                textAlign: TextAlign.center,
                style: SacredTypography.bodyMd.copyWith(
                  color: c.primary,
                  fontStyle: FontStyle.italic,
                  height: 1.55,
                  shadows: [
                    Shadow(
                      color: c.primaryAccent.withValues(alpha: 0.35),
                      blurRadius: 10,
                    ),
                  ],
                ),
              ),
              if (q.author != null) ...[
                const SizedBox(height: SacredSpacing.sm),
                Text(
                  '— ${q.author}',
                  textAlign: TextAlign.center,
                  style: SacredTypography.meta.copyWith(
                    color: c.textSecondary.withValues(alpha: 0.7),
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    });
  }
}

// ── Minimal Hukamnama bar ─────────────────────────────────────────────────────

class _MinimalHukamnamaBar extends StatelessWidget {
  const _MinimalHukamnamaBar();

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<HukamnamaController>()) {
      return const SizedBox.shrink();
    }
    final c = SacredColors.of(context);
    final ctrl = Get.find<HukamnamaController>();

    return Obx(() {
      if (!ctrl.isEnabled.value) return const SizedBox.shrink();

      final showOnHome = Get.isRegistered<SettingsController>() &&
          Get.find<SettingsController>().showHukamnamaOnHome.value;
      if (!showOnHome) return const SizedBox.shrink();

      final HukamnamaModel? data = ctrl.hukamnama.value;
      final firstLine = data?.gurmukhi
          .split('\n')
          .map((l) => l.trim())
          .firstWhere((l) => l.isNotEmpty, orElse: () => '');

      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
        child: Material(
          color: c.surfaceContainerLow,
          borderRadius: BorderRadius.circular(SacredRadius.md),
          child: InkWell(
            borderRadius: BorderRadius.circular(SacredRadius.md),
            onTap: data != null
                ? () => Get.to(() => HukamnamaScreen(data: data))
                : null,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(SacredRadius.md),
                border: Border.all(color: c.borderGold.withValues(alpha: 0.25)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: c.primaryAccent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(SacredRadius.sm),
                    ),
                    child: SvgPicture.asset(
                      'assets/icons/ic_hukamnama.svg',
                      colorFilter:
                          ColorFilter.mode(c.primaryAccent, BlendMode.srcIn),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                tr('common.hukamnama_sahib'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: SacredTypography.labelSm.copyWith(
                                  color: c.primary,
                                  letterSpacing:
                                      LocalizationService.languageCode == 'en'
                                          ? 0.6
                                          : 0,
                                ),
                              ),
                            ),
                            if (data != null) ...[
                              const SizedBox(width: 8),
                              Text(
                                trIsoDate(data.date),
                                style: SacredTypography.labelSm.copyWith(
                                  color: c.textSecondary,
                                  fontWeight: FontWeight.w400,
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          (firstLine != null && firstLine.isNotEmpty)
                              ? firstLine
                              : tr('home.loading_hukamnama'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SacredTypography.bodySm.copyWith(
                            color: firstLine != null
                                ? c.textPrimary
                                : c.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (data == null)
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 1.5,
                        color: c.primaryAccent,
                      ),
                    )
                  else
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: c.primaryAccent,
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    });
  }
}
