import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/home_controller.dart';
import '../controllers/language_controller.dart';
import '../core/design_system/tokens/colors.dart';
import '../core/design_system/tokens/radius.dart';
import '../core/design_system/tokens/spacing.dart';
import '../core/design_system/tokens/typography.dart';
import '../core/design_system/widgets/bani_tiles.dart';
import '../models/content_item.dart';

class ShabadListingView extends StatefulWidget {
  const ShabadListingView({super.key});

  @override
  State<ShabadListingView> createState() => _ShabadListingViewState();
}

class _ShabadListingViewState extends State<ShabadListingView> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedFilter = 'All';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<String> _buildFilters(List<ContentItem> shabads) {
    final filters = <String>{'All'};
    for (final item in shabads) {
      final source = item.sourceName?.trim();
      if (source != null && source.isNotEmpty) {
        filters.add(source);
      }
    }
    return filters.toList();
  }

  List<ContentItem> _filterShabads(List<ContentItem> shabads) {
    final q = _searchQuery.trim().toLowerCase();
    return shabads.where((item) {
      if (_selectedFilter != 'All' &&
          (item.sourceName?.trim() ?? '') != _selectedFilter) {
        return false;
      }
      if (q.isEmpty) return true;
      return item.titles.en.toLowerCase().contains(q) ||
          item.titles.pa.toLowerCase().contains(q) ||
          item.titles.hi.toLowerCase().contains(q) ||
          (item.artist?.toLowerCase().contains(q) ?? false) ||
          (item.sourceName?.toLowerCase().contains(q) ?? false);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<HomeController>();
    final langController = Get.find<LanguageController>();
    final c = SacredColors.of(context);

    return Obx(() {
      final currentLang = langController.currentLang.value;
      final liveStreams = controller.liveAudioItems;
      final allShabads = controller.shabadItems;
      final filters = _buildFilters(allShabads);
      final activeFilter =
          filters.contains(_selectedFilter) ? _selectedFilter : 'All';
      final filteredShabads = _filterShabads(allShabads);

      return GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        behavior: HitTestBehavior.translucent,
        child: RefreshIndicator(
          color: c.primaryAccent,
          backgroundColor: c.surfacePrimary,
          onRefresh: controller.refreshContent,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            slivers: [
              // ── Live Audio Streams Section ─────────────────────────────────
              if (liveStreams.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 14, 24, 8),
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: c.primaryAccent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Live Audio Streams',
                          style: SacredTypography.headlineMd.copyWith(
                            color: c.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final item = liveStreams[index];
                        final primaryTitle =
                            item.titles.getForLanguage(currentLang);
                        final subtitle = item.artist?.isNotEmpty == true
                            ? item.artist!
                            : (currentLang != 'pa'
                                ? item.titles.pa
                                : item.titles.en);
                        return BaniListTile(
                          gurmukhiTitle: primaryTitle,
                          englishTitle: subtitle,
                          iconAsset: 'assets/icons/ic_live.svg',
                          iconUrl: item.iconUrl,
                          onTap: () => controller.onContentTap(item),
                        );
                      },
                      childCount: liveStreams.length,
                    ),
                  ),
                ),
              ],

              // ── Shabad Search Bar ──────────────────────────────────────────
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                  child: Container(
                    decoration: BoxDecoration(
                      color: c.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(SacredRadius.lg),
                      border: Border.all(
                        color: c.borderGold.withValues(alpha: 0.22),
                      ),
                    ),
                    child: TextField(
                      controller: _searchController,
                      style: SacredTypography.bodyMd.copyWith(
                        color: c.textPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: 'Search Shabads or Raagi...',
                        hintStyle: SacredTypography.bodyMd.copyWith(
                          color: c.textSecondary.withValues(alpha: 0.55),
                        ),
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          color: c.primaryAccent,
                          size: 20,
                        ),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: Icon(
                                  Icons.close_rounded,
                                  color: c.textSecondary,
                                  size: 18,
                                ),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                },
                              )
                            : null,
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 14,
                          horizontal: 12,
                        ),
                      ),
                      onChanged: (val) => setState(() => _searchQuery = val),
                    ),
                  ),
                ),
              ),

              // ── Source Filter Chips ────────────────────────────────────────
              if (filters.length > 1)
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 44,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 4,
                      ),
                      itemCount: filters.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final label = filters[index];
                        final selected = label == activeFilter;
                        return ChoiceChip(
                          label: Text(label),
                          selected: selected,
                          onSelected: (_) =>
                              setState(() => _selectedFilter = label),
                          selectedColor: c.primaryAccent,
                          backgroundColor: c.surfaceContainerLow,
                          side: BorderSide(
                            color: selected
                                ? c.primaryAccent
                                : c.borderGold.withValues(alpha: 0.22),
                            width: 0.5,
                          ),
                          labelStyle: SacredTypography.labelSm.copyWith(
                            color: selected ? c.onPrimary : c.textSecondary,
                            fontWeight:
                                selected ? FontWeight.w600 : FontWeight.w500,
                          ),
                          showCheckmark: false,
                        );
                      },
                    ),
                  ),
                ),

              // ── Shabads Header ─────────────────────────────────────────────
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 14, 24, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Shabad Kirtan',
                        style: SacredTypography.headlineMd.copyWith(
                          color: c.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        '${filteredShabads.length} ${filteredShabads.length == 1 ? 'track' : 'tracks'}',
                        style: SacredTypography.meta.copyWith(
                          color: c.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // ── Shabad List / Empty State ──────────────────────────────────
              if (filteredShabads.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.all(SacredSpacing.xl),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.library_music_outlined,
                            size: 40,
                            color: c.primaryAccent.withValues(alpha: 0.45),
                          ),
                          const SizedBox(height: SacredSpacing.md),
                          Text(
                            allShabads.isEmpty
                                ? 'No Shabads added yet.'
                                : 'No matching Shabads found.',
                            textAlign: TextAlign.center,
                            style: SacredTypography.bodyMd.copyWith(
                              color: c.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final item = filteredShabads[index];
                        final primaryTitle =
                            item.titles.getForLanguage(currentLang);
                        final subtitleParts = <String>[
                          if (item.artist != null &&
                              item.artist!.trim().isNotEmpty)
                            item.artist!.trim()
                          else if (currentLang != 'pa' &&
                              item.titles.pa.isNotEmpty)
                            item.titles.pa
                          else
                            item.titles.en,
                          if (item.sourceName != null &&
                              item.sourceName!.trim().isNotEmpty)
                            item.sourceName!.trim(),
                        ];
                        return BaniListTile(
                          gurmukhiTitle: primaryTitle,
                          englishTitle: subtitleParts.join(' · '),
                          iconAsset: 'assets/icons/ic_bani.svg',
                          iconUrl: item.iconUrl ?? item.thumbnail,
                          estimatedTime: item.durationSeconds != null &&
                                  item.durationSeconds! > 0
                              ? Duration(seconds: item.durationSeconds!)
                              : null,
                          showEstimatedTime: item.durationSeconds != null &&
                              item.durationSeconds! > 0,
                          onTap: () => controller.onContentTap(item),
                        );
                      },
                      childCount: filteredShabads.length,
                    ),
                  ),
                ),

              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          ),
        ),
      );
    });
  }
}
