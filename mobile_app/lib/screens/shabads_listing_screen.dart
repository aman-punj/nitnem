import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/home_controller.dart';
import '../controllers/language_controller.dart';
import '../controllers/mini_player_controller.dart';
import '../core/design_system/tokens/colors.dart';
import '../core/design_system/tokens/radius.dart';
import '../core/design_system/tokens/spacing.dart';
import '../core/design_system/tokens/typography.dart';
import '../core/design_system/widgets/sacred_app_bar.dart';
import '../core/design_system/widgets/shabad_and_live_tiles.dart';
import '../models/content_item.dart';
import '../services/localization_service.dart';

/// Dedicated searchable directory for all Shabad& Kirtan tracks, built to
/// stay smooth and scannable as the catalog grows to 50+ tracks.
class ShabadsListingScreen extends StatefulWidget {
  const ShabadsListingScreen({
    super.key,
    this.title,
    this.categoryId,
  });

  /// Falls back to the general Shabad & Kirtan heading.
  final String? title;
  final String? categoryId;

  @override
  State<ShabadsListingScreen> createState() => _ShabadsListingScreenState();
}

class _ShabadsListingScreenState extends State<ShabadsListingScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  String? _selectedArtist;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final homeCtrl = Get.find<HomeController>();
    final langCtrl = Get.find<LanguageController>();

    return Scaffold(
      backgroundColor: c.backgroundPrimary,
      appBar: SacredDsAppBar(
        title: widget.title ?? tr('common.shabad_kirtan'),
        appBarStyle: SacredTypography.headlineMd.copyWith(
          color: c.primary,
          fontSize: 21,
          fontWeight: FontWeight.w600,
        ),
      ),
      body: Obx(() {
        final currentLang = langCtrl.currentLang.value;
        final allShabads = homeCtrl.contentItems.where((item) {
          if (!item.enabled) return false;
          if (widget.categoryId != null) {
            return item.categoryId == widget.categoryId;
          }
          return item.type == ContentType.shabad;
        }).toList()
          ..sort((a, b) => a.displayOrder.compareTo(b.displayOrder));

        final artists = allShabads
            .map((s) => s.artist?.trim() ?? '')
            .where((a) => a.isNotEmpty)
            .toSet()
            .toList()
          ..sort();

        final activeArtist =
            artists.contains(_selectedArtist) ? _selectedArtist : null;
        final queueShabads = activeArtist == null
            ? allShabads
            : allShabads
                .where((item) => item.artist?.trim() == activeArtist)
                .toList();
        final q = _query.trim().toLowerCase();

        final filtered = queueShabads.where((item) {
          if (q.isEmpty) return true;
          return item.titles.en.toLowerCase().contains(q) ||
              item.titles.pa.toLowerCase().contains(q) ||
              item.titles.hi.toLowerCase().contains(q) ||
              (item.artist?.toLowerCase().contains(q) ?? false) ||
              (item.sourceName?.toLowerCase().contains(q) ?? false);
        }).toList();

        final activeItemId = Get.isRegistered<MiniPlayerController>()
            ? Get.find<MiniPlayerController>().navArgs?.contentItem?.id
            : null;
        final isAudioPlaying = Get.isRegistered<MiniPlayerController>() &&
            Get.find<MiniPlayerController>().isPlaying.value;

        return Column(
          children: [
            _buildSearchBar(c),
            SizedBox(height: 10,),
            if (artists.length > 1) _buildArtistChips(c, artists, activeArtist),
            SizedBox(height: 10,),
            // Padding(
            //   padding: const EdgeInsets.fromLTRB(
            //     SacredSpacing.marginMobile,
            //     SacredSpacing.base,
            //     SacredSpacing.marginMobile,
            //     SacredSpacing.xs,
            //   ),
            //   child: Row(
            //     children: [
            //       Text(
            //         "shabad",
            //         style: SacredTypography.meta.copyWith(
            //           color: c.textSecondary,
            //           fontSize: 12,
            //         ),
            //       ),
            //     ],
            //   ),
            // ),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(SacredSpacing.md),
                        child: Text(
                          tr('shabads.no_results'),
                          textAlign: TextAlign.center,
                          style: SacredTypography.bodyMd.copyWith(
                            color: c.textSecondary,
                          ),
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(
                        SacredSpacing.sm,
                        SacredSpacing.xs,
                        SacredSpacing.sm,
                        SacredSpacing.md,
                      ),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final item = filtered[index];
                        final primaryTitle =
                            item.titles.getForLanguage(currentLang);
                        final secondaryTitle =
                            currentLang != 'pa' ? item.titles.pa : item.titles.en;
                        final isPlayingThis =
                            isAudioPlaying && activeItemId == item.id;

                        return ShabadAudioTile(
                          primaryTitle: primaryTitle,
                          secondaryTitle: secondaryTitle,
                          artist: item.artist ?? item.sourceName,
                          durationSeconds: item.durationSeconds,
                          isPlaying: isPlayingThis,
                          onTap: () {
                            Navigator.of(context).pop();
                            homeCtrl.onContentTap(item, queue: queueShabads);
                          },
                        );
                      },
                    ),
            ),
          ],
        );
      }),
    );
  }

  Widget _buildSearchBar(SacredColors c) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        SacredSpacing.gutter,
        SacredSpacing.sm,
        SacredSpacing.gutter,
        SacredSpacing.base,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: c.surfaceContainerLow,
          borderRadius: BorderRadius.circular(SacredRadius.md),
          border: Border.all(
            color: c.borderGold.withValues(alpha: 0.2),
          ),
        ),
        child: TextField(
          controller: _searchCtrl,
          style: SacredTypography.bodySm.copyWith(color: c.textPrimary),
          onChanged: (value) => setState(() => _query = value),
          decoration: InputDecoration(
            hintText: tr('shabads.search_hint'),
            hintStyle: SacredTypography.bodySm.copyWith(
              color: c.textSecondary.withValues(alpha: 0.7),
            ),
            prefixIcon: Icon(
              Icons.search_rounded,
              color: c.primaryAccent,
              size: 20,
            ),
            suffixIcon: _query.isNotEmpty
                ? IconButton(
                    icon: Icon(
                      Icons.close_rounded,
                      color: c.textSecondary,
                      size: 18,
                    ),
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() => _query = '');
                    },
                  )
                : null,
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: SacredSpacing.sm,
              vertical: 12,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildArtistChips(
    SacredColors c,
    List<String> artists,
    String? activeArtist,
  ) {
    return SizedBox(
      height: 36,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: SacredSpacing.gutter),
        children: [
          _ArtistChip(
            label: tr('shabads.all_ragis'),
            selected: activeArtist == null,
            onTap: () => setState(() => _selectedArtist = null),
          ),
          ...artists.map(
            (artist) => _ArtistChip(
              label: artist,
              selected: activeArtist == artist,
              onTap: () => setState(() => _selectedArtist = artist),
            ),
          ),
        ],
      ),
    );
  }
}

class _ArtistChip extends StatelessWidget {
  const _ArtistChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: SacredSpacing.base),
      child: InkWell(
        borderRadius: BorderRadius.circular(SacredRadius.full),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? c.primaryAccent : c.surfaceContainerLow,
            borderRadius: BorderRadius.circular(SacredRadius.full),
            border: Border.all(
              color: selected
                  ? Colors.transparent
                  : c.borderGold.withValues(alpha: 0.2),
            ),
          ),
          child: Text(
            label,
            style: SacredTypography.labelSm.copyWith(
              fontSize: 11.5,
              letterSpacing:
                  LocalizationService.languageCode == 'en' ? 0.6 : 0,
              color: selected ? c.onPrimary : c.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
