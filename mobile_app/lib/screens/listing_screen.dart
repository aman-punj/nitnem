import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:get/get.dart';
import 'package:nitnem/controllers/home_controller.dart';
import 'package:nitnem/controllers/hukamnama_controller.dart';
import 'package:nitnem/controllers/language_controller.dart';
import 'package:nitnem/controllers/settings_controller.dart';
import 'package:nitnem/controllers/streak_controller.dart';
import 'package:nitnem/core/design_system/tokens/colors.dart';
import 'package:nitnem/core/design_system/tokens/typography.dart';
import 'package:nitnem/core/design_system/widgets/bani_tiles.dart';
import 'package:nitnem/models/content_category.dart';
import 'package:nitnem/screens/hukamnama_screen.dart';
import 'package:nitnem/models/content_item.dart';
import 'package:nitnem/models/hukamnama_model.dart';
import 'package:nitnem/controllers/quote_controller.dart';
import 'package:nitnem/core/design_system/tokens/radius.dart';
import 'package:nitnem/core/design_system/tokens/spacing.dart';
import 'package:nitnem/services/content_grouping_service.dart';

class ListingScreen extends StatelessWidget {
  const ListingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<HomeController>();
    final c = SacredColors.of(context);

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
        excludeTypes: const {ContentType.shabad},
      );
      final categoryMap = {
        for (final category in controller.categories) category.id: category
      };

      final allCategoryIds = groupedContent.keys.toList();
      final sortedCategoryIds = ContentGroupingService.getSortedCategoryIds(
          allCategoryIds, categoryMap);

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
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            slivers: [
              // ─── Minimal Hukamnama Strip (optional via Settings) ───────────
              const SliverToBoxAdapter(child: _MinimalHukamnamaBar()),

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
              ..._buildCategorySections(sortedCategoryIds, categoryMap,
                  groupedContent, controller, c, currentLang),

              SliverToBoxAdapter(child: _QuoteCard()),
              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          ),
        ),
      );
    });
  }

  List<Widget> _buildCategorySections(
    List<String> orderedCategoryIds,
    Map<String, ContentCategory> categoryMap,
    Map<String, List<ContentItem>> groupedContent,
    HomeController controller,
    SacredColors c,
    String currentLang,
  ) {
    final sections = <Widget>[];

    if (controller.contentItems.isEmpty && !controller.isLoading.value) {
      return [
        SliverFillRemaining(
          hasScrollBody: false,
          child: Center(
            child: Text(
              'No content available yet.',
              style: TextStyle(color: c.textSecondary),
            ),
          ),
        ),
      ];
    }

    for (final categoryId in orderedCategoryIds) {
      final items = groupedContent[categoryId];
      if (items == null || items.isEmpty) continue;

      final category = categoryMap[categoryId];
      final title =
          ContentGroupingService.getCategoryDisplayTitle(categoryId, category);
      final iconKey = category?.iconKey;

      final prayerItems =
          items.where((item) => item.type == ContentType.prayer).toList();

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
                      letterSpacing: 0.5,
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
                      'Today · $doneCount/${prayerItems.length}',
                      style: SacredTypography.meta.copyWith(
                        color: doneCount == prayerItems.length
                            ? c.primary
                            : c.textSecondary,
                      ),
                    );
                  }),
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
                final item = items[index];

                final primaryTitle = item.titles.getForLanguage(currentLang);
                final subtitleTitle =
                    currentLang != 'pa' ? item.titles.pa : item.titles.en;

                if (item.type == ContentType.youtube_live ||
                    item.type == ContentType.audio_stream) {
                  return BaniListTile(
                    gurmukhiTitle: primaryTitle,
                    englishTitle: (item.artist != null && item.artist!.isNotEmpty)
                        ? item.artist!
                        : subtitleTitle,
                    iconAsset: 'assets/icons/ic_live.svg',
                    iconUrl: item.iconUrl,
                    onTap: () => controller.onContentTap(item),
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
              childCount: items.length,
            ),
          ),
        ),
      );

      sections.add(const SliverToBoxAdapter(child: SizedBox(height: 4)));
    }

    return sections;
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

      final showOnHome = !Get.isRegistered<SettingsController>() ||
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
                                'Hukamnama Sahib',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: SacredTypography.labelSm.copyWith(
                                  color: c.primary,
                                ),
                              ),
                            ),
                            if (data != null) ...[
                              const SizedBox(width: 8),
                              Text(
                                data.date,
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
                              : 'Loading today\'s Hukamnama...',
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
