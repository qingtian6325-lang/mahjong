import 'package:flutter/material.dart';
import '../controllers/game_controller.dart';

/// Luxury 3D Traditional Chinese Mahjong Parlor Color Palettes (v4.0.0)
class ParlorPalette {
  final String label;
  final String subtitle;
  final Color feltCenter;
  final Color feltMid;
  final Color feltEdge;
  final Color feltWeave;
  final Color railOuter;
  final Color railInner;
  final Color tileBackTop;
  final Color tileBackBottom;
  final Color tileBackBorder;
  final Color goldBright;
  final Color goldMid;
  final Color goldDark;
  final Color panelBg;
  final Color panelBorder;

  const ParlorPalette({
    required this.label,
    required this.subtitle,
    required this.feltCenter,
    required this.feltMid,
    required this.feltEdge,
    required this.feltWeave,
    required this.railOuter,
    required this.railInner,
    required this.tileBackTop,
    required this.tileBackBottom,
    required this.tileBackBorder,
    required this.goldBright,
    required this.goldMid,
    required this.goldDark,
    required this.panelBg,
    required this.panelBorder,
  });

  static const emerald = ParlorPalette(
    label: '翡翠雀绿',
    subtitle: '经典国风翠玉牌桌',
    feltCenter: Color(0xFF156947),
    feltMid: Color(0xFF0D4A31),
    feltEdge: Color(0xFF052417),
    feltWeave: Color(0x18D4AF37),
    railOuter: Color(0xFF2B140A),
    railInner: Color(0xFF532815),
    tileBackTop: Color(0xFF1A8759),
    tileBackBottom: Color(0xFF0B4E32),
    tileBackBorder: Color(0xFF2AA671),
    goldBright: Color(0xFFFFE58F),
    goldMid: Color(0xFFD8AF4E),
    goldDark: Color(0xFF8C641D),
    panelBg: Color(0xEE092418),
    panelBorder: Color(0x99D8AF4E),
  );

  static const obsidian = ParlorPalette(
    label: '曜石黑金',
    subtitle: '尊爵暗夜黑金会所',
    feltCenter: Color(0xFF232934),
    feltMid: Color(0xFF151922),
    feltEdge: Color(0xFF090B10),
    feltWeave: Color(0x18F2C96B),
    railOuter: Color(0xFF15110E),
    railInner: Color(0xFF31251B),
    tileBackTop: Color(0xFF39465B),
    tileBackBottom: Color(0xFF1A212E),
    tileBackBorder: Color(0xFF596A85),
    goldBright: Color(0xFFFFEBA0),
    goldMid: Color(0xFFE0B454),
    goldDark: Color(0xFF8A651D),
    panelBg: Color(0xEE10141D),
    panelBorder: Color(0x99E0B454),
  );

  static const crimson = ParlorPalette(
    label: '朱砂吉庆',
    subtitle: '皇家朱红鸿运雀馆',
    feltCenter: Color(0xFF7B1B22),
    feltMid: Color(0xFF531016),
    feltEdge: Color(0xFF270508),
    feltWeave: Color(0x1FF5CA69),
    railOuter: Color(0xFF270C08),
    railInner: Color(0xFF591F14),
    tileBackTop: Color(0xFFA9262E),
    tileBackBottom: Color(0xFF5C0E14),
    tileBackBorder: Color(0xFFD1444D),
    goldBright: Color(0xFFFFE899),
    goldMid: Color(0xFFE6B64E),
    goldDark: Color(0xFF966316),
    panelBg: Color(0xEE2B090C),
    panelBorder: Color(0xAAE6B64E),
  );

  static ParlorPalette of(TableTheme theme) {
    switch (theme) {
      case TableTheme.obsidian:
        return obsidian;
      case TableTheme.crimson:
        return crimson;
      case TableTheme.emerald:
        return emerald;
    }
  }
}

/// Shared serif-leaning luxury text style helper (uses system Songti/PingFang/Noto Serif on iOS & Android)
TextStyle parlorText({
  double size = 14,
  FontWeight weight = FontWeight.w600,
  Color color = const Color(0xFFFDF6E3),
  double? letterSpacing,
  double? height,
  List<Shadow>? shadows,
}) {
  return TextStyle(
    fontSize: size,
    fontWeight: weight,
    color: color,
    letterSpacing: letterSpacing,
    height: height,
    shadows: shadows,
    fontFamilyFallback: const [
      'PingFang SC',
      'Songti SC',
      'Noto Serif CJK SC',
      'Noto Sans CJK SC',
      'sans-serif',
    ],
  );
}
