import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../core/design_system/theme/sacred_art.dart';
import '../core/design_system/tokens/colors.dart';
import '../core/design_system/tokens/typography.dart';
import '../core/design_system/widgets/sacred_app_bar.dart';
import '../core/design_system/widgets/sacred_arches.dart';
import '../models/hukamnama_model.dart';
import '../services/localization_service.dart';

class HukamnamaScreen extends StatefulWidget {
  const HukamnamaScreen({super.key, required this.data});

  final HukamnamaModel data;

  @override
  State<HukamnamaScreen> createState() => _HukamnamaScreenState();
}

class _HukamnamaScreenState extends State<HukamnamaScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    final tabCount = _tabCount;
    _tabController = TabController(length: tabCount, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  int get _tabCount {
    int count = 1; // Gurmukhi always present
    if (widget.data.translationPunjabi.isNotEmpty) count++;
    if (widget.data.translationEnglish.isNotEmpty) count++;
    return count;
  }

  List<({String label, String content, bool isGurbani})> get _tabs {
    final tabs = <({String label, String content, bool isGurbani})>[];
    tabs.add((
      label: tr('hukamnama.tab.gurbani'),
      content: widget.data.gurmukhi,
      isGurbani: true,
    ));
    if (widget.data.translationPunjabi.isNotEmpty) {
      tabs.add((
        label: tr('hukamnama.tab.explanation'),
        content: widget.data.translationPunjabi,
        isGurbani: false,
      ));
    }
    if (widget.data.translationEnglish.isNotEmpty) {
      tabs.add((
        label: tr('hukamnama.tab.english'),
        content: widget.data.translationEnglish,
        isGurbani: false,
      ));
    }
    return tabs;
  }

  String _formatDate(String isoDate) {
    try {
      return trDate(DateTime.parse(isoDate));
    } catch (_) {
      return isoDate;
    }
  }

  // Future<void> _openSgpc() async {
  //   final now = DateTime.now();
  //   final monthNames = [
  //     'january', 'february', 'march', 'april', 'may', 'june',
  //     'july', 'august', 'september', 'october', 'november', 'december',
  //   ];
  //   final url = Uri.parse(
  //       'https://sgpc.net/${now.day}-${monthNames[now.month - 1]}-${now.year}/');
  //   if (await canLaunchUrl(url)) launchUrl(url);
  // }

  Future<void> _shareHukamnama() async {
    final d = widget.data;
    final buf = StringBuffer();

    buf.writeln('ੴ ਸਤਿ ਨਾਮੁ ਕਰਤਾ ਪੁਰਖੁ ॥');
    buf.writeln();
    buf.writeln('🙏 ${tr('common.hukamnama_sahib')}');
    buf.writeln('📅 ${_formatDate(d.date)}');
    if (d.source.isNotEmpty) buf.writeln('📍 ${d.source}');
    buf.writeln();
    buf.writeln('━━━━━━━━━━━━━━━━━━━━');
    buf.writeln();
    buf.writeln(d.gurmukhi.trim());

    if (d.translationPunjabi.isNotEmpty) {
      buf.writeln();
      buf.writeln('━━━━━━━━━━━━━━━━━━━━');
      buf.writeln(tr('hukamnama.tab.explanation'));
      buf.writeln('━━━━━━━━━━━━━━━━━━━━');
      buf.writeln();
      buf.writeln(d.translationPunjabi.trim());
    }

    if (d.translationEnglish.isNotEmpty) {
      buf.writeln();
      buf.writeln('━━━━━━━━━━━━━━━━━━━━');
      buf.writeln(tr('hukamnama.share.english_translation'));
      buf.writeln('━━━━━━━━━━━━━━━━━━━━');
      buf.writeln();
      buf.writeln(d.translationEnglish.trim());
    }

    buf.writeln();
    buf.writeln('─────────────────────');
    buf.writeln(tr('hukamnama.share.footer'));

    final box = context.findRenderObject() as RenderBox?;
    final rect = box != null ? box.localToGlobal(Offset.zero) & box.size : null;

    await SharePlus.instance.share(
      ShareParams(
        text: buf.toString(),
        subject: '${tr('common.hukamnama_sahib')} — ${_formatDate(d.date)}',
        sharePositionOrigin: rect,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    final art = SacredArt.maybeOf(context);
    final isLight = Theme.of(context).brightness == Brightness.light;
    final accentText = art != null && isLight ? art.highlight : c.primary;
    final tabs = _tabs;

    final scaffold = Scaffold(
      backgroundColor: art != null ? Colors.transparent : c.backgroundPrimary,
      appBar: SacredDsAppBar(
        title: tr('common.hukamnama_sahib'),
        transparent: art != null,
        // The default style's letter spacing breaks up Gurmukhi words.
        appBarStyle: LocalizationService.languageCode == 'en'
            ? (art != null ? TextStyle(color: c.textPrimary, fontWeight: FontWeight.w600) : null)
            : TextStyle(
                color: art != null ? c.textPrimary : null,
                fontWeight: FontWeight.w600,
              ),
        actions: [
          IconButton(
            icon: Icon(
              Icons.share_rounded,
              color: art != null ? c.textPrimary : c.primary,
            ),
            tooltip: tr('hukamnama.share.tooltip'),
            onPressed: _shareHukamnama,
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Date + source header
          Container(
            width: double.infinity,
            color: art != null ? Colors.transparent : c.surfaceContainerLow,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.data.source.isNotEmpty)
                  Text(
                    widget.data.source,
                    style: SacredTypography.bodySm
                        .copyWith(color: accentText, fontWeight: FontWeight.w600),
                  ),
                const SizedBox(height: 2),
                Text(
                  _formatDate(widget.data.date),
                  style: SacredTypography.bodySm
                      .copyWith(color: c.textSecondary),
                ),
              ],
            ),
          ),

          if (art != null) const ArchFrieze(),

          // Tab bar
          TabBar(
            controller: _tabController,
            labelColor: accentText,
            unselectedLabelColor: c.textSecondary,
            indicatorColor: accentText,
            indicatorWeight: 2.5,
            labelStyle: SacredTypography.bodySm
                .copyWith(fontWeight: FontWeight.w600),
            tabs: tabs.map((t) => Tab(text: t.label)).toList(),
          ),

          // Tab content
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: tabs.map((t) => _ContentTab(
                    content: t.content,
                    largeFontGurmukhi: t.isGurbani,
                  )).toList(),
            ),
          ),

          // SGPC attribution footer
          Container(
            color: art != null ? art.footerBg : c.surfaceContainerLow,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 20),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(Icons.link_rounded,
                        size: 14, color: c.textSecondary),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        tr('hukamnama.source_credit'),
                        style: SacredTypography.bodySm.copyWith(
                          color: c.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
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
}

class _ContentTab extends StatelessWidget {
  const _ContentTab({required this.content, required this.largeFontGurmukhi});

  final String content;
  final bool largeFontGurmukhi;

  @override
  Widget build(BuildContext context) {
    final c = SacredColors.of(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      child: Text(
        content,
        style: largeFontGurmukhi
            ? TextStyle(
                fontSize: 19,
                height: 2.1,
                color: c.textPrimary,
                fontWeight: FontWeight.w400,
              )
            : SacredTypography.bodySm.copyWith(
                color: c.textPrimary,
                height: 1.8,
                fontSize: 15,
              ),
      ),
    );
  }
}
