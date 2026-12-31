import 'package:flutter/material.dart';

/// Time-of-day bands used by the sacred Home header.
enum DayBand { dawn, morning, afternoon, evening, night }

/// Theme extension providing marble-arch-and-lamp artwork tokens for all
/// bundled themes (`light`, `dark`, `green`, `purple`).
@immutable
class SacredArt extends ThemeExtension<SacredArt> {
  const SacredArt({
    required this.wallTop,
    required this.wallBottom,
    required this.litInner,
    required this.litMid,
    required this.litOuter,
    required this.duskTop,
    required this.duskBottom,
    required this.halo,
    required this.deepTop,
    required this.deepBottom,
    required this.roomInner,
    required this.roomMid,
    required this.roomOuter,
    required this.stoneTop,
    required this.stoneBottom,
    required this.trim,
    required this.crenel,
    required this.innerRule,
    required this.archOutline,
    required this.dashedLine,
    required this.flame,
    required this.bowl,
    required this.waterLine,
    required this.reflection,
    required this.waterEdge,
    required this.pageStops,
    required this.panelStops,
    required this.panelBorder,
    required this.cardBorder,
    required this.accentTop,
    required this.accentBottom,
    required this.onAccent,
    required this.highlight,
    required this.prayerText,
    required this.heroLabel,
    required this.onGlow,
    required this.footerBg,
    required this.dawnSkyTop,
    required this.daySkyTop,
    required this.eveningSkyTop,
  });

  final Color wallTop;
  final Color wallBottom;
  final Color litInner;
  final Color litMid;
  final Color litOuter;
  final Color duskTop;
  final Color duskBottom;
  final Color halo;
  final Color deepTop;
  final Color deepBottom;
  final Color roomInner;
  final Color roomMid;
  final Color roomOuter;
  final Color stoneTop;
  final Color stoneBottom;
  final Color trim;
  final Color crenel;
  final Color innerRule;
  final Color archOutline;
  final Color dashedLine;
  final Color flame;
  final Color bowl;
  final Color waterLine;
  final Color reflection;
  final Color waterEdge;
  final List<Color> pageStops;
  final List<Color> panelStops;
  final Color panelBorder;
  final Color cardBorder;
  final Color accentTop;
  final Color accentBottom;
  final Color onAccent;
  final Color highlight;
  final Color prayerText;
  final Color heroLabel;
  final Color onGlow;
  final Color footerBg;
  final Color dawnSkyTop;
  final Color daySkyTop;
  final Color eveningSkyTop;

  static const SacredArt light = SacredArt(
    wallTop: Color(0xFFFFFFFF),
    wallBottom: Color(0xFFE4D6BA),
    litInner: Color(0xFFFFF8DC),
    litMid: Color(0xFFF8CB57),
    litOuter: Color(0xFFD98E1E),
    duskTop: Color(0xFFBFA273),
    duskBottom: Color(0xFFE6D3AA),
    halo: Color(0xFFF6C24A),
    deepTop: Color(0x33D8C8A2),
    deepBottom: Color(0xF2F7F3EC),
    roomInner: Color(0xF2FFFDF7),
    roomMid: Color(0xD9FBF4E4),
    roomOuter: Color(0xE6F1E5CC),
    stoneTop: Color(0xFFFFFFFF),
    stoneBottom: Color(0xFFCDBB94),
    trim: Color(0xFFC0922E),
    crenel: Color(0xFFFFFFFF),
    innerRule: Color(0xFFCDBB94),
    archOutline: Color(0xFFB8860B),
    dashedLine: Color(0xFF8A5A00),
    flame: Color(0xFFFFFDF2),
    bowl: Color(0xFF8A4B12),
    waterLine: Color(0xFFCBB98F),
    reflection: Color(0xFFF3BE45),
    waterEdge: Color(0xFFC79A35),
    pageStops: [
      Color(0xFFEFE0C0),
      Color(0xFFF4EBD8),
      Color(0xFFF7F3EC),
      Color(0xFFF2EDE3),
    ],
    panelStops: [
      Color(0xFFFFFBF1),
      Color(0xFFF7EFDD),
      Color(0xFFF2E8D2),
    ],
    panelBorder: Color(0xFFD0B878),
    cardBorder: Color(0xFFE0D2B2),
    accentTop: Color(0xFFF6D479),
    accentBottom: Color(0xFFDBA52B),
    onAccent: Color(0xFF2A1A02),
    highlight: Color(0xFF8A4B00),
    prayerText: Color(0xFF4A3B22),
    heroLabel: Color(0xFF5C4A2A),
    onGlow: Color(0xFF3A2103),
    footerBg: Color(0xFFF2EDE3),
    dawnSkyTop: Color(0xFFF3D3C2),
    daySkyTop: Color(0xFFCFE0E6),
    eveningSkyTop: Color(0xFFF2C894),
  );

  static const SacredArt dark = SacredArt(
    wallTop: Color(0xFFF3EAD8),
    wallBottom: Color(0xFFA89878),
    litInner: Color(0xFFFFF3C9),
    litMid: Color(0xFFF5C454),
    litOuter: Color(0xFFA65F14),
    duskTop: Color(0xFF17130D),
    duskBottom: Color(0xFF3B3020),
    halo: Color(0xFFF2CA50),
    deepTop: Color(0x4D1A1610),
    deepBottom: Color(0xF5131313),
    roomInner: Color(0xF2332B1D),
    roomMid: Color(0xBF262016),
    roomOuter: Color(0xE6181510),
    stoneTop: Color(0xFFF3EAD8),
    stoneBottom: Color(0xFF8C7C5E),
    trim: Color(0xFFD4AF37),
    crenel: Color(0xFFEFE5D0),
    innerRule: Color(0xFFA8987A),
    archOutline: Color(0xFFE0B640),
    dashedLine: Color(0xFFF2CA50),
    flame: Color(0xFFFFF6D6),
    bowl: Color(0xFF7A4A12),
    waterLine: Color(0xFF0E0C09),
    reflection: Color(0xFFFBD987),
    waterEdge: Color(0xFFF4E7C4),
    pageStops: [
      Color(0xFF2C2517),
      Color(0xFF1E1A12),
      Color(0xFF131313),
      Color(0xFF0E0E0E),
    ],
    panelStops: [
      Color(0xFF2A2418),
      Color(0xFF1C1914),
      Color(0xFF131313),
    ],
    panelBorder: Color(0xFF6B5A2E),
    cardBorder: Color(0xFF3A3220),
    accentTop: Color(0xFFFBE3A0),
    accentBottom: Color(0xFFE3B338),
    onAccent: Color(0xFF2A1A02),
    highlight: Color(0xFFFFE9AE),
    prayerText: Color(0xFFD0C5AF),
    heroLabel: Color(0xFFD0C5AF),
    onGlow: Color(0xFF3A2103),
    footerBg: Color(0xFF0E0E0E),
    dawnSkyTop: Color(0xFF4A3428),
    daySkyTop: Color(0xFF3A301C),
    eveningSkyTop: Color(0xFF4A3016),
  );

  static const SacredArt green = SacredArt(
    wallTop: Color(0xFFF1EEE2),
    wallBottom: Color(0xFFA9BDB8),
    litInner: Color(0xFFFFF3C9),
    litMid: Color(0xFFF5C454),
    litOuter: Color(0xFFA65F14),
    duskTop: Color(0xFF0A2F37),
    duskBottom: Color(0xFF15525C),
    halo: Color(0xFFF6C95F),
    deepTop: Color(0x4D0A3943),
    deepBottom: Color(0xF50A3039),
    // Slightly deeper than the HTML #2E8792 so active/body prayer lines hold >= 4.5:1.
    roomInner: Color(0xF21D626B),
    roomMid: Color(0xBF144A53),
    roomOuter: Color(0xE60A3640),
    stoneTop: Color(0xFFF1EEE2),
    stoneBottom: Color(0xFF7F9C99),
    trim: Color(0xFFC99A3A),
    crenel: Color(0xFFE9E6D8),
    innerRule: Color(0xFF8FA8A3),
    archOutline: Color(0xFFE0AE48),
    dashedLine: Color(0xFFF6CF70),
    flame: Color(0xFFFFF6D6),
    bowl: Color(0xFF8A4B12),
    waterLine: Color(0xFF072B33),
    reflection: Color(0xFFFBD987),
    waterEdge: Color(0xFFF4EBCF),
    pageStops: [
      Color(0xFF0F5561),
      Color(0xFF0A3B45),
      Color(0xFF05222A),
      Color(0xFF03151A),
    ],
    panelStops: [
      Color(0xFF0E3B44),
      Color(0xFF072830),
      Color(0xFF041A20),
    ],
    panelBorder: Color(0xFF3C7A83),
    cardBorder: Color(0xFF1D4A52),
    accentTop: Color(0xFFFBE3A0),
    accentBottom: Color(0xFFEDBB4B),
    onAccent: Color(0xFF2A1A02),
    highlight: Color(0xFFFFE9AE),
    prayerText: Color(0xFFC3D8D6),
    heroLabel: Color(0xFFCFE3E2),
    onGlow: Color(0xFF3A2103),
    footerBg: Color(0xFF03151A),
    dawnSkyTop: Color(0xFF544A5A),
    daySkyTop: Color(0xFF1F5E69),
    eveningSkyTop: Color(0xFF32544F),
  );

  static const SacredArt purple = SacredArt(
    wallTop: Color(0xFFF9E8E2),
    wallBottom: Color(0xFFC993AB),
    litInner: Color(0xFFFFF0DC),
    litMid: Color(0xFFFF9A52),
    litOuter: Color(0xFFA8332F),
    duskTop: Color(0xFF34102B),
    duskBottom: Color(0xFF6B2A58),
    halo: Color(0xFFFF8E50),
    deepTop: Color(0x4D43163A),
    deepBottom: Color(0xF532102A),
    roomInner: Color(0xF283386A),
    roomMid: Color(0xBF74305F),
    roomOuter: Color(0xE63B1431),
    stoneTop: Color(0xFFF9E8E2),
    stoneBottom: Color(0xFFA8718D),
    trim: Color(0xFFD9703C),
    crenel: Color(0xFFF6E0DA),
    innerRule: Color(0xFFB57F98),
    archOutline: Color(0xFFF08A4B),
    dashedLine: Color(0xFFFFAA6B),
    flame: Color(0xFFFFF4E4),
    bowl: Color(0xFF7A2420),
    waterLine: Color(0xFF2B0D24),
    reflection: Color(0xFFFFB680),
    waterEdge: Color(0xFFFFE2D2),
    pageStops: [
      Color(0xFF632552),
      Color(0xFF451838),
      Color(0xFF290D22),
      Color(0xFF170612),
    ],
    panelStops: [
      Color(0xFF4A1A3C),
      Color(0xFF300F28),
      Color(0xFF1D0818),
    ],
    panelBorder: Color(0xFF9A5280),
    cardBorder: Color(0xFF64304F),
    accentTop: Color(0xFFFFC08A),
    accentBottom: Color(0xFFF5813A),
    onAccent: Color(0xFF32100A),
    highlight: Color(0xFFFFD2AE),
    prayerText: Color(0xFFE6CBDB),
    heroLabel: Color(0xFFF0D9E5),
    onGlow: Color(0xFF35100A),
    footerBg: Color(0xFF170612),
    dawnSkyTop: Color(0xFF762D4C),
    daySkyTop: Color(0xFF6E2E5C),
    eveningSkyTop: Color(0xFF6E3244),
  );

  static SacredArt? maybeOf(BuildContext context) =>
      Theme.of(context).extension<SacredArt>();

  LinearGradient get pageGradient => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: const [0.0, 0.34, 0.68, 1.0],
        colors: pageStops,
      );

  LinearGradient pageGradientForBand(DayBand band) {
    final top = switch (band) {
      DayBand.dawn => dawnSkyTop,
      DayBand.morning || DayBand.afternoon => daySkyTop,
      DayBand.evening => eveningSkyTop,
      DayBand.night => pageStops[0],
    };
    return LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      stops: const [0.0, 0.34, 0.68, 1.0],
      colors: [top, pageStops[1], pageStops[2], pageStops[3]],
    );
  }

  LinearGradient get panelGradient => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: const [0.0, 0.45, 1.0],
        colors: panelStops,
      );

  LinearGradient get accentGradient => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [accentTop, accentBottom],
      );

  @override
  SacredArt copyWith({
    Color? wallTop,
    Color? wallBottom,
    Color? litInner,
    Color? litMid,
    Color? litOuter,
    Color? duskTop,
    Color? duskBottom,
    Color? halo,
    Color? deepTop,
    Color? deepBottom,
    Color? roomInner,
    Color? roomMid,
    Color? roomOuter,
    Color? stoneTop,
    Color? stoneBottom,
    Color? trim,
    Color? crenel,
    Color? innerRule,
    Color? archOutline,
    Color? dashedLine,
    Color? flame,
    Color? bowl,
    Color? waterLine,
    Color? reflection,
    Color? waterEdge,
    List<Color>? pageStops,
    List<Color>? panelStops,
    Color? panelBorder,
    Color? cardBorder,
    Color? accentTop,
    Color? accentBottom,
    Color? onAccent,
    Color? highlight,
    Color? prayerText,
    Color? heroLabel,
    Color? onGlow,
    Color? footerBg,
    Color? dawnSkyTop,
    Color? daySkyTop,
    Color? eveningSkyTop,
  }) {
    return SacredArt(
      wallTop: wallTop ?? this.wallTop,
      wallBottom: wallBottom ?? this.wallBottom,
      litInner: litInner ?? this.litInner,
      litMid: litMid ?? this.litMid,
      litOuter: litOuter ?? this.litOuter,
      duskTop: duskTop ?? this.duskTop,
      duskBottom: duskBottom ?? this.duskBottom,
      halo: halo ?? this.halo,
      deepTop: deepTop ?? this.deepTop,
      deepBottom: deepBottom ?? this.deepBottom,
      roomInner: roomInner ?? this.roomInner,
      roomMid: roomMid ?? this.roomMid,
      roomOuter: roomOuter ?? this.roomOuter,
      stoneTop: stoneTop ?? this.stoneTop,
      stoneBottom: stoneBottom ?? this.stoneBottom,
      trim: trim ?? this.trim,
      crenel: crenel ?? this.crenel,
      innerRule: innerRule ?? this.innerRule,
      archOutline: archOutline ?? this.archOutline,
      dashedLine: dashedLine ?? this.dashedLine,
      flame: flame ?? this.flame,
      bowl: bowl ?? this.bowl,
      waterLine: waterLine ?? this.waterLine,
      reflection: reflection ?? this.reflection,
      waterEdge: waterEdge ?? this.waterEdge,
      pageStops: pageStops ?? this.pageStops,
      panelStops: panelStops ?? this.panelStops,
      panelBorder: panelBorder ?? this.panelBorder,
      cardBorder: cardBorder ?? this.cardBorder,
      accentTop: accentTop ?? this.accentTop,
      accentBottom: accentBottom ?? this.accentBottom,
      onAccent: onAccent ?? this.onAccent,
      highlight: highlight ?? this.highlight,
      prayerText: prayerText ?? this.prayerText,
      heroLabel: heroLabel ?? this.heroLabel,
      onGlow: onGlow ?? this.onGlow,
      footerBg: footerBg ?? this.footerBg,
      dawnSkyTop: dawnSkyTop ?? this.dawnSkyTop,
      daySkyTop: daySkyTop ?? this.daySkyTop,
      eveningSkyTop: eveningSkyTop ?? this.eveningSkyTop,
    );
  }

  @override
  SacredArt lerp(covariant SacredArt? other, double t) {
    if (other == null) return this;
    List<Color> lerpList(List<Color> a, List<Color> b) => [
          for (var i = 0; i < a.length; i++) Color.lerp(a[i], b[i], t)!,
        ];
    return SacredArt(
      wallTop: Color.lerp(wallTop, other.wallTop, t)!,
      wallBottom: Color.lerp(wallBottom, other.wallBottom, t)!,
      litInner: Color.lerp(litInner, other.litInner, t)!,
      litMid: Color.lerp(litMid, other.litMid, t)!,
      litOuter: Color.lerp(litOuter, other.litOuter, t)!,
      duskTop: Color.lerp(duskTop, other.duskTop, t)!,
      duskBottom: Color.lerp(duskBottom, other.duskBottom, t)!,
      halo: Color.lerp(halo, other.halo, t)!,
      deepTop: Color.lerp(deepTop, other.deepTop, t)!,
      deepBottom: Color.lerp(deepBottom, other.deepBottom, t)!,
      roomInner: Color.lerp(roomInner, other.roomInner, t)!,
      roomMid: Color.lerp(roomMid, other.roomMid, t)!,
      roomOuter: Color.lerp(roomOuter, other.roomOuter, t)!,
      stoneTop: Color.lerp(stoneTop, other.stoneTop, t)!,
      stoneBottom: Color.lerp(stoneBottom, other.stoneBottom, t)!,
      trim: Color.lerp(trim, other.trim, t)!,
      crenel: Color.lerp(crenel, other.crenel, t)!,
      innerRule: Color.lerp(innerRule, other.innerRule, t)!,
      archOutline: Color.lerp(archOutline, other.archOutline, t)!,
      dashedLine: Color.lerp(dashedLine, other.dashedLine, t)!,
      flame: Color.lerp(flame, other.flame, t)!,
      bowl: Color.lerp(bowl, other.bowl, t)!,
      waterLine: Color.lerp(waterLine, other.waterLine, t)!,
      reflection: Color.lerp(reflection, other.reflection, t)!,
      waterEdge: Color.lerp(waterEdge, other.waterEdge, t)!,
      pageStops: lerpList(pageStops, other.pageStops),
      panelStops: lerpList(panelStops, other.panelStops),
      panelBorder: Color.lerp(panelBorder, other.panelBorder, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
      accentTop: Color.lerp(accentTop, other.accentTop, t)!,
      accentBottom: Color.lerp(accentBottom, other.accentBottom, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      highlight: Color.lerp(highlight, other.highlight, t)!,
      prayerText: Color.lerp(prayerText, other.prayerText, t)!,
      heroLabel: Color.lerp(heroLabel, other.heroLabel, t)!,
      onGlow: Color.lerp(onGlow, other.onGlow, t)!,
      footerBg: Color.lerp(footerBg, other.footerBg, t)!,
      dawnSkyTop: Color.lerp(dawnSkyTop, other.dawnSkyTop, t)!,
      daySkyTop: Color.lerp(daySkyTop, other.daySkyTop, t)!,
      eveningSkyTop: Color.lerp(eveningSkyTop, other.eveningSkyTop, t)!,
    );
  }
}
