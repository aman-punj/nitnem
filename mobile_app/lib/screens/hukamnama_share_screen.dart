import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../controllers/theme_controller.dart';
import '../core/design_system/theme/sacred_art.dart';
import '../core/design_system/tokens/colors.dart';
import '../core/design_system/tokens/typography.dart';
import '../core/design_system/widgets/sacred_app_bar.dart';
import '../core/design_system/widgets/sacred_snack_bar.dart';
import '../core/hukamnama_share/share_image_layout.dart';
import '../core/hukamnama_share/share_image_maker.dart';
import '../core/hukamnama_share/share_image_palette.dart';
import '../core/hukamnama_share/share_image_painter.dart';
import '../models/hukamnama_model.dart';
import '../services/localization_service.dart';

/// Callback invoked when the user taps Share or Save with the chosen pages.
typedef ShareImagesAction = Future<void> Function(
  BuildContext context,
  List<ShareImagePage> pages,
  ShareImagePalette palette,
);

/// Tracks selected image sets, ensuring at least one stays selected.
class ShareCardSelection {
  ShareCardSelection({required this.hasExplanation})
      : _hukamnamaSelected = true,
        _explanationSelected = hasExplanation;

  final bool hasExplanation;
  bool _hukamnamaSelected;
  bool _explanationSelected;

  bool get hukamnamaSelected => _hukamnamaSelected;
  bool get explanationSelected => _explanationSelected;

  bool isSelected(ShareImageKind kind) => switch (kind) {
        ShareImageKind.hukamnama => _hukamnamaSelected,
        ShareImageKind.explanation => _explanationSelected,
      };

  int get selectedSetCount =>
      (_hukamnamaSelected ? 1 : 0) + (_explanationSelected ? 1 : 0);

  /// True when [kind] is the only selected set and cannot be turned off.
  bool isLastSelected(ShareImageKind kind) =>
      isSelected(kind) && selectedSetCount == 1;

  /// Toggles [kind] unless doing so would leave no set selected.
  bool toggle(ShareImageKind kind) {
    if (kind == ShareImageKind.explanation && !hasExplanation) return false;
    if (isLastSelected(kind)) return false;

    if (kind == ShareImageKind.hukamnama) {
      _hukamnamaSelected = !_hukamnamaSelected;
    } else {
      _explanationSelected = !_explanationSelected;
    }
    return true;
  }

  /// Returns all pages of the selected sets in display order.
  List<ShareImagePage> selectedPages({
    required List<ShareImagePage> hukamnamaPages,
    required List<ShareImagePage> explanationPages,
  }) {
    return [
      if (_hukamnamaSelected) ...hukamnamaPages,
      if (_explanationSelected) ...explanationPages,
    ];
  }
}

/// Resolves the initial share image theme from the app theme setting and brightness.
ShareImageTheme resolveInitialShareTheme(
  Brightness brightness, {
  String? selectedTheme,
}) {
  final themeName = selectedTheme ??
      (Get.isRegistered<ThemeController>()
          ? Get.find<ThemeController>().selectedTheme.value
          : null);
  return switch (themeName) {
    'green' => ShareImageTheme.green,
    'purple' => ShareImageTheme.purple,
    _ => brightness == Brightness.light
        ? ShareImageTheme.light
        : ShareImageTheme.dark,
  };
}

enum _BusyAction { save, share }

class _DotSpec {
  const _DotSpec({
    required this.theme,
    required this.labelKey,
    required this.fill,
    required this.rim,
  });

  final ShareImageTheme theme;
  final String labelKey;
  final Color fill;
  final Color rim;
}

const List<_DotSpec> _colourDots = [
  _DotSpec(
    theme: ShareImageTheme.green,
    labelKey: 'settings.theme.green',
    fill: Color(0xFF11464F),
    rim: Color(0xFFE0AE48),
  ),
  _DotSpec(
    theme: ShareImageTheme.light,
    labelKey: 'settings.theme.light',
    fill: Color(0xFFFBF4E4),
    rim: Color(0xFFB8860B),
  ),
  _DotSpec(
    theme: ShareImageTheme.dark,
    labelKey: 'settings.theme.dark',
    fill: Color(0xFF1E1A12),
    rim: Color(0xFFD4AF37),
  ),
  _DotSpec(
    theme: ShareImageTheme.purple,
    labelKey: 'settings.theme.purple',
    fill: Color(0xFF5A2349),
    rim: Color(0xFFF08A4B),
  ),
];

/// Preview screen for selecting Hukamnama share images and choosing a colour theme.
class HukamnamaShareScreen extends StatefulWidget {
  const HukamnamaShareScreen({
    super.key,
    required this.data,
    required this.onShare,
    required this.onSave,
  });

  final HukamnamaModel data;
  final ShareImagesAction onShare;
  final ShareImagesAction onSave;

  @override
  State<HukamnamaShareScreen> createState() => _HukamnamaShareScreenState();
}

class _HukamnamaShareScreenState extends State<HukamnamaShareScreen> {
  static const double _sidePadding = 20;
  static const double _cardGap = 14;
  static const double _cardRadius = 14;
  static const double _buttonHeight = 54;
  static const double _buttonGap = 12;

  late ShareCardSelection _selection;
  ShareImageTheme _selectedTheme = ShareImageTheme.dark;
  bool _themeInitialized = false;

  ui.Image? _logo;
  List<ShareImagePage> _hukamnamaPages = const [];
  List<ShareImagePage> _explanationPages = const [];
  bool _isLoading = true;
  bool _hasError = false;
  _BusyAction? _busyAction;
  int _loadGeneration = 0;

  bool get _hasExplanation => widget.data.translationPunjabi.trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _selection = ShareCardSelection(hasExplanation: _hasExplanation);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadContent();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_themeInitialized) {
      _themeInitialized = true;
      _selectedTheme = resolveInitialShareTheme(Theme.of(context).brightness);
    }
  }

  @override
  void dispose() {
    _loadGeneration++;
    _logo?.dispose();
    _logo = null;
    super.dispose();
  }

  Future<void> _loadContent() async {
    final generation = ++_loadGeneration;
    setState(() {
      _isLoading = true;
      _hasError = false;
    });

    ui.Image? loadedLogo;
    try {
      loadedLogo = _logo ?? await ShareImageMaker.loadLogo();
      if (!mounted || generation != _loadGeneration) {
        if (!identical(loadedLogo, _logo)) {
          loadedLogo.dispose();
        }
        return;
      }

      final hukamnamaPages = layoutHukamnamaPages(widget.data);
      if (hukamnamaPages.isEmpty) throw StateError('Hukamnama has no text');
      final explanationPages = layoutExplanationPages(widget.data);

      setState(() {
        _logo = loadedLogo;
        _hukamnamaPages = hukamnamaPages;
        _explanationPages = explanationPages;
        if (explanationPages.isEmpty && _selection.hasExplanation) {
          _selection = ShareCardSelection(hasExplanation: false);
        }
        _isLoading = false;
      });
    } catch (_) {
      if (!identical(loadedLogo, _logo)) {
        loadedLogo?.dispose();
      }
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _isLoading = false;
        _hasError = true;
      });
    }
  }

  List<ShareImagePage> get _selectedPages => _selection.selectedPages(
        hukamnamaPages: _hukamnamaPages,
        explanationPages: _explanationPages,
      );

  int get _shareImageCount {
    if (_isLoading || _hasError) {
      return _hasExplanation ? 2 : 1;
    }
    return _selectedPages.length;
  }

  void _toggleCard(ShareImageKind kind) {
    if (_isLoading || _hasError || _busyAction != null) return;
    if (_selection.toggle(kind)) {
      setState(() {});
    }
  }

  void _pickTheme(ShareImageTheme theme) {
    if (_busyAction != null || _selectedTheme == theme) return;
    setState(() => _selectedTheme = theme);
  }

  Future<void> _runAction(
    _BusyAction action,
    ShareImagesAction callback,
  ) async {
    if (_isLoading || _hasError || _busyAction != null) return;
    final pages = _selectedPages;
    if (pages.isEmpty) return;

    setState(() => _busyAction = action);
    try {
      await callback(context, pages, ShareImagePalette.of(_selectedTheme));
    } catch (_) {
      if (mounted) {
        showSacredSnackBar(
          context,
          tr('hukamnama.share.error'),
          icon: Icons.error_outline_rounded,
        );
      }
    } finally {
      if (mounted) {
        setState(() => _busyAction = null);
      }
    }
  }

  String _cardLabel(String base, int pageCount) {
    if (pageCount > 1) return '$base ($pageCount)';
    return base;
  }

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final art = SacredArt.maybeOf(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final accent = isLight && art != null ? art.accentBottom : c.primary;
    final onAccent = isLight && art != null ? art.onAccent : c.onPrimary;
    final accentText = art != null && isLight ? art.highlight : c.primary;
    final dividerColor = isLight && art != null
        ? art.panelBorder
        : c.outlineVariant;
    final palette = ShareImagePalette.of(_selectedTheme);

    final buttonsDisabled = _isLoading || _hasError || _busyAction != null;
    final showExplanationCard =
        _isLoading ? _hasExplanation : _explanationPages.isNotEmpty;

    final scaffold = Scaffold(
      backgroundColor: art != null ? Colors.transparent : c.backgroundPrimary,
      appBar: SacredDsAppBar(
        title: tr('hukamnama.share.tooltip'),
        transparent: art != null,
        leading: IconButton(
          icon: Icon(
            Icons.close_rounded,
            color: art != null ? c.textPrimary : null,
          ),
          tooltip: tr('common.close'),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        // Avoid letter-spacing that breaks Gurmukhi words.
        appBarStyle: LocalizationService.languageCode == 'en'
            ? (art != null
                ? TextStyle(
                    color: c.textPrimary,
                    fontWeight: FontWeight.w600,
                  )
                : null)
            : TextStyle(
                color: art != null ? c.textPrimary : null,
                fontWeight: FontWeight.w600,
              ),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(_sidePadding, 6, _sidePadding, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    tr('hukamnama.share.hint'),
                    style: SacredTypography.bodyMd.copyWith(
                      fontSize: 16,
                      height: 22 / 16,
                      color: c.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_hasError)
                    _buildErrorState(c, accentText)
                  else
                    _buildCardsRow(
                      c: c,
                      accent: accent,
                      onAccent: onAccent,
                      palette: palette,
                      showExplanationCard: showExplanationCard,
                    ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.only(top: 12),
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(color: dividerColor, width: 1),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tr('hukamnama.share.image_colour'),
                          style: SacredTypography.bodyMd.copyWith(
                            fontSize: 16,
                            height: 22 / 16,
                            fontWeight: FontWeight.w600,
                            color: c.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _buildColourDots(c, accent),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                _sidePadding,
                12,
                _sidePadding,
                20,
              ),
              child: _buildActionButtons(
                accent: accent,
                onAccent: onAccent,
                accentText: accentText,
                disabled: buttonsDisabled,
              ),
            ),
          ),
        ],
      ),
    );

    if (art != null) {
      return DecoratedBox(
        decoration: BoxDecoration(gradient: art.pageGradient),
        child: scaffold,
      );
    }
    return scaffold;
  }

  Widget _buildErrorState(SacredColors c, Color accentText) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline_rounded, size: 40, color: c.textSecondary),
          const SizedBox(height: 12),
          Text(
            tr('hukamnama.share.error'),
            textAlign: TextAlign.center,
            style: SacredTypography.bodyMd.copyWith(
              fontSize: 16,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: _loadContent,
            style: OutlinedButton.styleFrom(
              foregroundColor: accentText,
              side: BorderSide(color: accentText, width: 1.5),
              minimumSize: const Size(120, 44),
              shape: const StadiumBorder(),
            ),
            child: Text(tr('common.retry')),
          ),
        ],
      ),
    );
  }

  Widget _buildCardsRow({
    required SacredColors c,
    required Color accent,
    required Color onAccent,
    required ShareImagePalette palette,
    required bool showExplanationCard,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth = (constraints.maxWidth - _cardGap) / 2;

        Widget buildCard({
          required ShareImageKind kind,
          required String baseLabel,
          required List<ShareImagePage> pages,
        }) {
          if (_isLoading || pages.isEmpty) {
            return SizedBox(
              width: cardWidth,
              child: _buildLoadingCard(c, baseLabel),
            );
          }

          final isSelected = _selection.isSelected(kind);
          final label = _cardLabel(baseLabel, pages.length);

          return SizedBox(
            width: cardWidth,
            child: _PreviewCard(
              page: pages.first,
              palette: palette,
              logoImage: _logo,
              label: label,
              isSelected: isSelected,
              accent: accent,
              onAccent: onAccent,
              textColor: c.textPrimary,
              cardRadius: _cardRadius,
              onTap: () => _toggleCard(kind),
            ),
          );
        }

        final hukamnamaCard = buildCard(
          kind: ShareImageKind.hukamnama,
          baseLabel: tr('hukamnama.share.card_hukamnama'),
          pages: _hukamnamaPages,
        );

        if (!showExplanationCard) {
          return Center(child: hukamnamaCard);
        }

        final explanationCard = buildCard(
          kind: ShareImageKind.explanation,
          baseLabel: tr('hukamnama.tab.explanation'),
          pages: _explanationPages,
        );

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            hukamnamaCard,
            const SizedBox(width: _cardGap),
            explanationCard,
          ],
        );
      },
    );
  }

  Widget _buildLoadingCard(SacredColors c, String label) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AspectRatio(
          aspectRatio: 9 / 16,
          child: Container(
            decoration: BoxDecoration(
              color: c.surfaceContainerLow.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(_cardRadius),
              border: Border.all(color: c.outlineVariant.withValues(alpha: 0.5)),
            ),
            child: Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: c.primary,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          textAlign: TextAlign.center,
          style: SacredTypography.bodyMd.copyWith(
            fontSize: 16,
            height: 22 / 16,
            fontWeight: FontWeight.w600,
            color: c.textSecondary,
          ),
        ),
      ],
    );
  }

  Widget _buildColourDots(SacredColors c, Color accent) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < _colourDots.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: _ColourDotButton(
              spec: _colourDots[i],
              label: tr(_colourDots[i].labelKey),
              isSelected: _selectedTheme == _colourDots[i].theme,
              accent: accent,
              textColor: c.textPrimary,
              onTap: () => _pickTheme(_colourDots[i].theme),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildActionButtons({
    required Color accent,
    required Color onAccent,
    required Color accentText,
    required bool disabled,
  }) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final saveBusy = _busyAction == _BusyAction.save;
    final shareBusy = _busyAction == _BusyAction.share;

    final saveBorder = disabled ? accentText.withValues(alpha: 0.45) : accentText;
    final shareBg = disabled ? accent.withValues(alpha: 0.45) : accent;
    final shareFg = disabled ? onAccent.withValues(alpha: 0.7) : onAccent;

    final saveButton = OutlinedButton(
      onPressed: disabled ? null : () => _runAction(_BusyAction.save, widget.onSave),
      style: OutlinedButton.styleFrom(
        foregroundColor: accentText,
        disabledForegroundColor: accentText.withValues(alpha: 0.45),
        side: BorderSide(color: saveBorder, width: 2),
        minimumSize: const Size(0, _buttonHeight),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        shape: const StadiumBorder(),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (saveBusy)
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: accentText,
              ),
            )
          else
            const Icon(Icons.download_rounded, size: 22),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              tr('hukamnama.share.save'),
              textAlign: TextAlign.center,
              style: SacredTypography.bodyMd.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                height: 1.2,
                color: saveBorder,
              ),
            ),
          ),
        ],
      ),
    );

    final shareButton = FilledButton(
      onPressed: disabled ? null : () => _runAction(_BusyAction.share, widget.onShare),
      style: FilledButton.styleFrom(
        backgroundColor: shareBg,
        foregroundColor: shareFg,
        disabledBackgroundColor: shareBg,
        disabledForegroundColor: shareFg,
        minimumSize: const Size(0, _buttonHeight),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        shape: const StadiumBorder(),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (shareBusy) ...[
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2.2,
                color: shareFg,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text(
              trCount('hukamnama.share.share_images', _shareImageCount),
              textAlign: TextAlign.center,
              style: SacredTypography.bodyMd.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                height: 1.2,
                color: shareFg,
              ),
            ),
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final shouldStack = textScale >= 1.5 ||
            (constraints.maxWidth < 300 && textScale > 1.2);
        if (shouldStack) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              shareButton,
              const SizedBox(height: _buttonGap),
              saveButton,
            ],
          );
        }

        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              saveButton,
              const SizedBox(width: _buttonGap),
              Expanded(child: shareButton),
            ],
          ),
        );
      },
    );
  }
}

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({
    required this.page,
    required this.palette,
    required this.logoImage,
    required this.label,
    required this.isSelected,
    required this.accent,
    required this.onAccent,
    required this.textColor,
    required this.cardRadius,
    required this.onTap,
  });

  static const double _outline = 3;

  final ShareImagePage page;
  final ShareImagePalette palette;
  final ui.Image? logoImage;
  final String label;
  final bool isSelected;
  final Color accent;
  final Color onAccent;
  final Color textColor;
  final double cardRadius;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Opacity(
                  opacity: isSelected ? 1.0 : 0.4,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(cardRadius),
                    child: AspectRatio(
                      aspectRatio: 9 / 16,
                      child: RepaintBoundary(
                        child: ExcludeSemantics(
                          child: CustomPaint(
                            painter: ShareImagePainter(
                              page: page,
                              palette: palette,
                              logoImage: logoImage,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (isSelected)
                  Positioned(
                    left: -_outline,
                    top: -_outline,
                    right: -_outline,
                    bottom: -_outline,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius:
                            BorderRadius.circular(cardRadius + _outline),
                        border: Border.all(color: accent, width: _outline),
                      ),
                    ),
                  ),
                Positioned(
                  top: 10,
                  right: 10,
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isSelected
                          ? accent
                          : Colors.black.withValues(alpha: 0.45),
                      border: Border.all(
                        color: isSelected ? accent : Colors.white,
                        width: 2,
                      ),
                    ),
                    child: isSelected
                        ? Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: onAccent,
                          )
                        : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: SacredTypography.bodyMd.copyWith(
                  fontSize: 16,
                  height: 22 / 16,
                  fontWeight: FontWeight.w600,
                  color: textColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ColourDotButton extends StatelessWidget {
  const _ColourDotButton({
    required this.spec,
    required this.label,
    required this.isSelected,
    required this.accent,
    required this.textColor,
    required this.onTap,
  });

  final _DotSpec spec;
  final String label;
  final bool isSelected;
  final Color accent;
  final Color textColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: isSelected ? accent : Colors.transparent,
                      width: 3,
                    ),
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: spec.fill,
                      border: Border.all(color: spec.rim, width: 3),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: SacredTypography.bodySm.copyWith(
                      fontSize: 14,
                      height: 18 / 14,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: textColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
