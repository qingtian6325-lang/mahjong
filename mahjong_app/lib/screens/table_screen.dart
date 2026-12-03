import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../controllers/game_controller.dart';
import '../engine/mahjong_engine.dart';
import '../theme/parlor_theme.dart';
import '../widgets/compass_console.dart';
import '../widgets/game_modals.dart';
import '../widgets/mahjong_tile_widget.dart';
import '../widgets/vfx_overlay.dart';
import 'lobby_screen.dart';

/// Flagship 3D Luxury Mahjong Parlor Table Screen (v4.3.0 Native)
/// Zero overlap on hand tiles, zero overlap on CompassConsole, native gold vector HUD icons,
/// 3D standing side/top jade tile walls, and inlaid golden felt inner tabletop court.
class TableScreen extends StatelessWidget {
  final GameController controller;
  const TableScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final pal = ParlorPalette.of(c.theme);

    return Scaffold(
      backgroundColor: pal.feltEdge,
      body: Stack(
        children: [
          // 1. Woven Felt + Rosewood Border + Brass Filigree Backdrop
          Positioned.fill(
            child: CustomPaint(painter: ParlorBackdropPainter(palette: pal)),
          ),

          // 2. Main Table Safe Layout + Dynamically Positioned Action Overlays
          SafeArea(
            child: LayoutBuilder(
              builder: (context, box) {
                final w = box.maxWidth;
                final h = box.maxHeight;
                final compact = h < 410;
                final compassSize = (h * 0.255).clamp(88.0, 118.0);
                final discW = (h * 0.056).clamp(18.0, 27.0);
                final discH = discW * 1.35;

                // Responsive Human Hand Tile Sizing (always fits 14 tiles + drawn gap cleanly!)
                final maxHandW = ((w - 38) / 14.65).clamp(26.0, 56.0);
                final maxHandH = (h * (compact ? 0.168 : 0.185)).clamp(42.0, 74.0);
                final handTileW = math.min(maxHandW, maxHandH / 1.38);
                final handTileH = handTileW * 1.38;

                // Dynamic bottom clearance so floating Action Bar & Choice Trays NEVER cover hand tiles!
                final floatingOverlayBottom = handTileH + 34.0;
                final sideColWidth = (w * 0.175).clamp(108.0, 168.0);

                return Stack(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
                      child: Column(
                        children: [
                          // A. Top Game HUD Bar (crisp native gold vector icons)
                          _buildTopHud(context, c, pal),
                          SizedBox(height: compact ? 2 : 4),

                          // B. Top Opponent Seat (pos 2)
                          if (c.players.length == 4)
                            _buildTopSeat(c, pal, compact: compact),

                          // C. Middle Playfield: Left Seat + 3D Wall | Center Court | Right Seat + 3D Wall
                          Expanded(
                            child: c.players.length != 4
                                ? Center(
                                    child: Text(
                                      '正在准备牌桌...',
                                      style: parlorText(size: 16, color: pal.goldBright),
                                    ),
                                  )
                                : Row(
                                    children: [
                                      // Left Opponent (pos 3)
                                      SizedBox(
                                        width: sideColWidth,
                                        child: _buildSideSeat(
                                          c,
                                          pal,
                                          screenPos: 3,
                                          isLeft: true,
                                          compact: compact,
                                        ),
                                      ),

                                      // Center Arena: Inlaid Golden Felt Court + Compass + 4 Rivers
                                      Expanded(
                                        child: _buildCenterArena(
                                          c,
                                          pal,
                                          compassSize: compassSize,
                                          discW: discW,
                                          discH: discH,
                                        ),
                                      ),

                                      // Right Opponent (pos 1)
                                      SizedBox(
                                        width: sideColWidth,
                                        child: _buildSideSeat(
                                          c,
                                          pal,
                                          screenPos: 1,
                                          isLeft: false,
                                          compact: compact,
                                        ),
                                      ),
                                    ],
                                  ),
                          ),

                          // D. Bottom Human Info Strip (badge, melds, inline turn prompt, Ting hint, chat)
                          if (c.players.length == 4)
                            _buildHumanInfoStrip(context, c, pal, compact: compact),
                          SizedBox(height: compact ? 2 : 4),

                          // E. Bottom Human Hand Row (13-14 sculpted 3D tiles, zero overlap!)
                          if (c.players.length == 4)
                            _buildHumanHandRow(c, pal, tileW: handTileW, tileH: handTileH),
                        ],
                      ),
                    ),

                    // F. Floating Action Buttons Bar (dynamically positioned strictly ABOVE hand tiles!)
                    if (_hasActionBar(c))
                      Positioned(
                        left: 16,
                        right: 16,
                        bottom: floatingOverlayBottom,
                        child: Center(child: _buildActionBar(context, c, pal)),
                      ),

                    // G. Floating Wild Chi Selection Tray (dynamically positioned above hand tiles!)
                    if (c.chiChoiceOptions != null && c.chiChoiceOptions!.isNotEmpty)
                      Positioned(
                        left: 16,
                        right: 16,
                        bottom: floatingOverlayBottom,
                        child: Center(child: _buildChiChoiceTray(c, pal)),
                      ),

                    // H. Floating Kong Selection Tray (dynamically positioned above hand tiles!)
                    if (c.kongChoiceOptions != null && c.kongChoiceOptions!.isNotEmpty)
                      Positioned(
                        left: 16,
                        right: 16,
                        bottom: floatingOverlayBottom,
                        child: Center(child: _buildKongChoiceTray(c, pal)),
                      ),
                  ],
                );
              },
            ),
          ),

          // 3. Reconnect Warning Pill
          if (c.reconnectBanner != null)
            Positioned(
              key: const ValueKey('reconnect_banner'),
              top: 44,
              left: 0,
              right: 0,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xEE991B1B),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFFFE58F)),
                  ),
                  child: Text(
                    c.reconnectBanner!,
                    style: parlorText(size: 11.5, weight: FontWeight.w800, color: Colors.white),
                  ),
                ),
              ),
            ),

          // 4. Non-Overlapping Upper-Left Toast Banner
          if (c.toastText != null)
            Positioned(
              key: const ValueKey('toast_banner'),
              top: 44,
              left: 14,
              child: IgnorePointer(
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 320),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5.5),
                  decoration: BoxDecoration(
                    color: const Color(0xE80A1D15),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: pal.goldMid.withValues(alpha: 0.8), width: 1.1),
                    boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 10)],
                  ),
                  child: Text(
                    c.toastText!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: parlorText(size: 11.5, weight: FontWeight.w700, color: pal.goldBright),
                  ),
                ),
              ),
            ),

          // 5. 60FPS Ink-Gold Calligraphy & Particle VFX Overlay (stable key prevents remount!)
          Positioned.fill(
            key: const ValueKey('vfx_overlay_layer'),
            child: VfxOverlay(
              key: const ValueKey('vfx_overlay'),
              event: c.activeVfx,
              onCompleted: c.clearVfx,
            ),
          ),

          // 6. Online Room Lobby Modal
          if (c.showLobbyDialog)
            OnlineLobbyOverlay(key: const ValueKey('online_lobby_overlay'), controller: c),

          // 7. Full Settlement Reveal Modal
          if (c.showSettlementDialog)
            SettlementOverlay(key: const ValueKey('settlement_overlay'), controller: c),
        ],
      ),
    );
  }

  /* ==================== Top Game HUD (Native Gold Vector Icons) ==================== */
  Widget _buildTopHud(BuildContext context, GameController c, ParlorPalette pal) {
    Widget hudBtn({
      required IconData icon,
      required String label,
      required VoidCallback onTap,
      Color? accent,
      bool mutedState = false,
    }) {
      final iconColor = mutedState
          ? const Color(0xFFFCA5A5)
          : (accent != null ? const Color(0xFFFFF8DC) : pal.goldBright);
      final textColor = mutedState ? Colors.white60 : const Color(0xFFFFF8DC);

      return Padding(
        padding: const EdgeInsets.only(left: 5),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(9),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: (accent ?? Colors.black).withValues(alpha: accent != null ? 0.62 : 0.44),
              borderRadius: BorderRadius.circular(9),
              border: Border.all(
                color: mutedState
                    ? const Color(0x66FCA5A5)
                    : (accent ?? pal.goldMid).withValues(alpha: 0.65),
                width: 0.9,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 13, color: iconColor),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: parlorText(size: 10.5, weight: FontWeight.w700, color: textColor),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: 28,
      child: Row(
        children: [
          hudBtn(
            icon: Icons.home_rounded,
            label: '大厅',
            onTap: () => c.returnToTitle(),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [pal.goldDark.withValues(alpha: 0.72), Colors.black54],
              ),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: pal.goldMid.withValues(alpha: 0.78)),
            ),
            child: Text(
              c.mode == GameMode.single
                  ? '第 ${c.round} 局'
                  : '房间 ${c.network.code} · 第 ${c.round} 局',
              style: parlorText(size: 11, weight: FontWeight.w800, color: pal.goldBright),
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (c.over && !c.showSettlementDialog)
                      hudBtn(
                        icon: Icons.emoji_events_rounded,
                        label: '结算',
                        onTap: c.reopenSettlement,
                        accent: const Color(0xFFD97706),
                      ),
                    hudBtn(
                      icon: Icons.groups_rounded,
                      label: '联机',
                      onTap: c.openOnlineLobby,
                    ),
                    hudBtn(
                      icon: Icons.bar_chart_rounded,
                      label: '战绩',
                      onTap: () {
                        c.audio.playButton();
                        showHistoryDialog(context, c);
                      },
                    ),
                    hudBtn(
                      icon: Icons.menu_book_rounded,
                      label: '规则',
                      onTap: () {
                        c.audio.playButton();
                        showRulesDialog(context, c.theme);
                      },
                    ),
                    hudBtn(
                      icon: c.audio.muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                      label: '音效',
                      mutedState: c.audio.muted,
                      onTap: c.toggleMuted,
                    ),
                    hudBtn(
                      icon: c.audio.bgmMuted ? Icons.music_off_rounded : Icons.music_note_rounded,
                      label: '音乐',
                      mutedState: c.audio.bgmMuted,
                      onTap: c.toggleBgmMuted,
                    ),
                    hudBtn(
                      icon: Icons.settings_rounded,
                      label: '设置',
                      onTap: () {
                        c.audio.playButton();
                        showSettingsDialog(context, c);
                      },
                    ),
                    if (c.mode == GameMode.single)
                      hudBtn(
                        icon: Icons.refresh_rounded,
                        label: '新局',
                        onTap: () {
                          c.audio.playButton();
                          c.startNewGame(resetScores: false);
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /* ==================== Opponent Seats (Top, Left & Right 3D Walls) ==================== */
  Widget _buildTopSeat(GameController c, ParlorPalette pal, {required bool compact}) {
    final abs = c.absSeatAt(2);
    final p = c.players[abs];
    final isActive = c.current == abs && !c.over;
    final bubble = c.speechBubbles[abs];
    final backW = compact ? 15.0 : 18.0;
    final backH = backW * 1.42;

    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _seatBadge(c, pal, abs: abs, isActive: isActive, compact: true),
          const SizedBox(width: 8),
          Flexible(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // 3D Standing Jade Tile Backs (or revealed hand when round over)
                  for (var i = 0; i < p.hand.length; i++)
                    Padding(
                      padding: const EdgeInsets.only(right: 1.2),
                      child: MahjongTileWidget(
                        tile: p.hand[i],
                        width: c.over ? backW * 1.25 : backW,
                        height: c.over ? backH * 1.25 : backH,
                        theme: c.theme,
                        covered: !c.over,
                        flat: false,
                      ),
                    ),
                  if (p.melds.isNotEmpty) ...[
                    const SizedBox(width: 7),
                    _meldGroupRow(c, p.melds, tileW: compact ? 18 : 21),
                  ],
                  if (p.flowers.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    for (final f in p.flowers)
                      Padding(
                        padding: const EdgeInsets.only(right: 1.5),
                        child: MahjongTileWidget(
                          tile: f,
                          width: compact ? 17 : 20,
                          height: (compact ? 17 : 20) * 1.38,
                          theme: c.theme,
                          flat: true,
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
          if (bubble != null) ...[
            const SizedBox(width: 6),
            _speechBubble(bubble, pal),
          ],
        ],
      ),
    );
  }

  Widget _buildSideSeat(
    GameController c,
    ParlorPalette pal, {
    required int screenPos,
    required bool isLeft,
    required bool compact,
  }) {
    final abs = c.absSeatAt(screenPos);
    final p = c.players[abs];
    final isActive = c.current == abs && !c.over;
    final bubble = c.speechBubbles[abs];
    final meldSummary = _meldSummaryText(p.melds);

    final tileWall = _buildSideTileWall(
      pal,
      count: p.hand.length,
      isLeft: isLeft,
      compact: compact,
    );

    final infoColumn = Expanded(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: isLeft ? CrossAxisAlignment.start : CrossAxisAlignment.end,
        children: [
          _seatBadge(c, pal, abs: abs, isActive: isActive, compact: true),
          if (bubble != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: _speechBubble(bubble, pal),
            ),
          if (meldSummary != null)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                meldSummary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: parlorText(size: 9.5, color: pal.goldBright),
              ),
            ),
          if (p.melds.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Wrap(
                spacing: 4,
                runSpacing: 4,
                alignment: isLeft ? WrapAlignment.start : WrapAlignment.end,
                children: p.melds.map((m) => _singleMeldWidget(c, m, tileW: compact ? 15 : 18)).toList(),
              ),
            ),
          if (p.flowers.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(
                spacing: 2,
                runSpacing: 2,
                alignment: isLeft ? WrapAlignment.start : WrapAlignment.end,
                children: p.flowers
                    .map((f) => MahjongTileWidget(
                          tile: f,
                          width: compact ? 16 : 19,
                          height: (compact ? 16 : 19) * 1.38,
                          theme: c.theme,
                          flat: true,
                        ))
                    .toList(),
              ),
            ),
        ],
      ),
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: isLeft
          ? [tileWall, const SizedBox(width: 6), infoColumn]
          : [infoColumn, const SizedBox(width: 6), tileWall],
    );
  }

  /// Authentic 3D Side-View Stacked Standing Jade Mahjong Wall (shows exact opponent hand count!)
  Widget _buildSideTileWall(
    ParlorPalette pal, {
    required int count,
    required bool isLeft,
    required bool compact,
  }) {
    final safeCount = count.clamp(0, 14);
    if (safeCount == 0) return const SizedBox(width: 18);

    final tileW = compact ? 16.0 : 19.0;
    final tileH = compact ? 11.5 : 13.5;
    final step = compact ? 9.5 : 11.2;
    final totalH = tileH + (safeCount - 1) * step + 4;

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: SizedBox(
        width: tileW + 2,
        height: totalH,
        child: Stack(
          clipBehavior: Clip.none,
          children: List.generate(safeCount, (i) {
            return Positioned(
              top: i * step,
              left: 0,
              child: Container(
                width: tileW,
                height: tileH,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(3.2),
                  gradient: LinearGradient(
                    begin: isLeft ? Alignment.centerLeft : Alignment.centerRight,
                    end: isLeft ? Alignment.centerRight : Alignment.centerLeft,
                    colors: [
                      pal.tileBackBorder,
                      pal.tileBackTop,
                      pal.tileBackBottom,
                      const Color(0xFFE5DAC2), // Ivory inner face edge!
                    ],
                    stops: const [0.0, 0.45, 0.78, 1.0],
                  ),
                  border: Border.all(
                    color: Colors.black.withValues(alpha: 0.48),
                    width: 0.65,
                  ),
                  boxShadow: const [
                    BoxShadow(color: Colors.black38, blurRadius: 2, offset: Offset(0, 1.5)),
                  ],
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  /* ==================== Seat Info Badge (Zero Avatar Overlap!) ==================== */
  Widget _seatBadge(
    GameController c,
    ParlorPalette pal, {
    required int abs,
    required bool isActive,
    required bool compact,
  }) {
    final p = c.players[abs];
    final sc = abs < c.scores.length ? c.scores[abs] : 0;
    final isDealer = c.dealer == abs;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 9, vertical: compact ? 3.5 : 4.5),
      decoration: BoxDecoration(
        gradient: isActive
            ? LinearGradient(colors: [pal.goldDark.withValues(alpha: 0.78), const Color(0xCC163829)])
            : null,
        color: isActive ? null : Colors.black.withValues(alpha: 0.46),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(
          color: isActive ? pal.goldBright : pal.goldMid.withValues(alpha: 0.42),
          width: isActive ? 1.5 : 0.9,
        ),
        boxShadow: isActive
            ? [BoxShadow(color: pal.goldBright.withValues(alpha: 0.42), blurRadius: 10)]
            : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Clean Emerald-Gold Avatar Circle (never obscured by badges!)
          Container(
            width: compact ? 22 : 26,
            height: compact ? 22 : 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [pal.goldMid, pal.goldDark],
              ),
              border: Border.all(color: pal.goldBright.withValues(alpha: 0.85), width: 1.0),
            ),
            child: Text(
              p.av,
              style: parlorText(
                size: compact ? 10.5 : 12,
                weight: FontWeight.w900,
                color: const Color(0xFF231104),
                height: 1.0,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 72),
                        child: Text(
                          p.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: parlorText(size: 10.5, weight: FontWeight.w800, color: Colors.white),
                        ),
                      ),
                    ),
                    // Crisp Inline Imperial Dealer Seal (Zero overlap with avatar!)
                    if (isDealer)
                      Container(
                        margin: const EdgeInsets.only(left: 4),
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0.8),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [Color(0xFFDC2626), Color(0xFF991B1B)]),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: const Color(0xFFFFE58F), width: 0.75),
                        ),
                        child: Text('庄', style: parlorText(size: 8.0, weight: FontWeight.w900, height: 1.05)),
                      ),
                    if (!p.online)
                      Padding(
                        padding: const EdgeInsets.only(left: 3),
                        child: Text('离线', style: parlorText(size: 8.5, color: const Color(0xFFF87171))),
                      ),
                  ],
                ),
                Text(
                  '${kWinds[abs]} · ${sc >= 0 ? "+$sc" : "$sc"}分',
                  style: parlorText(
                    size: 9.5,
                    weight: FontWeight.w700,
                    color: sc > 0
                        ? const Color(0xFF6EE7B7)
                        : (sc < 0 ? const Color(0xFFFCA5A5) : pal.goldBright),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _speechBubble(String text, ParlorPalette pal) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 118),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xF2FFFDF5),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: pal.goldMid, width: 1.1),
        boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 6)],
      ),
      child: Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: parlorText(size: 10, weight: FontWeight.w800, color: const Color(0xFF1F2937)),
      ),
    );
  }

  /* ==================== Center Inlaid Golden Court + Compass + 4 Rivers ==================== */
  Widget _buildCenterArena(
    GameController c,
    ParlorPalette pal, {
    required double compassSize,
    required double discW,
    required double discH,
  }) {
    final activePos = (c.current >= 0 && !c.over) ? c.screenPos(c.current) : -1;
    final dealerPos = c.screenPos(c.dealer);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: pal.goldMid.withValues(alpha: 0.24), width: 1.0),
      ),
      child: Column(
        children: [
          // Top Player's Discard River (pos 2)
          Expanded(
            flex: 5,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: _discardRiver(
                c,
                screenPos: 2,
                tileW: discW,
                tileH: discH,
                alignment: WrapAlignment.center,
              ),
            ),
          ),
          const SizedBox(height: 3),

          // Middle Row: Left River | Zero-Overlap Compass | Right River
          SizedBox(
            height: compassSize + 4,
            child: Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: _discardRiver(
                      c,
                      screenPos: 3,
                      tileW: discW * 0.94,
                      tileH: discH * 0.94,
                      alignment: WrapAlignment.end,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: CompassConsole(
                    theme: c.theme,
                    round: c.round,
                    wallRemaining: c.wall.length,
                    timerRemaining: c.timerRemaining,
                    activeScreenPos: activePos,
                    dealerScreenPos: dealerPos,
                    viewSeat: c.view,
                    size: compassSize,
                  ),
                ),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _discardRiver(
                      c,
                      screenPos: 1,
                      tileW: discW * 0.94,
                      tileH: discH * 0.94,
                      alignment: WrapAlignment.start,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 3),

          // Bottom Human's Discard River (pos 0)
          Expanded(
            flex: 5,
            child: Align(
              alignment: Alignment.topCenter,
              child: _discardRiver(
                c,
                screenPos: 0,
                tileW: discW,
                tileH: discH,
                alignment: WrapAlignment.center,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _discardRiver(
    GameController c, {
    required int screenPos,
    required double tileW,
    required double tileH,
    required WrapAlignment alignment,
  }) {
    final abs = c.absSeatAt(screenPos);
    final discards = c.players[abs].discards;
    if (discards.isEmpty) return const SizedBox.shrink();

    var latestIdx = -1;
    if (c.lastDiscard != null && c.lastDiscard!.seat == abs) {
      for (var i = discards.length - 1; i >= 0; i--) {
        if (!discards[i].claimed && discards[i].tile == c.lastDiscard!.tile) {
          latestIdx = i;
          break;
        }
      }
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
      child: Wrap(
        spacing: 2,
        runSpacing: 2,
        alignment: alignment,
        children: List.generate(discards.length, (i) {
          final entry = discards[i];
          return MahjongTileWidget(
            tile: entry.tile,
            width: tileW,
            height: tileH,
            theme: c.theme,
            flat: true,
            isLastDiscard: i == latestIdx,
            claimedType: entry.claimed ? (entry.claimType ?? 'peng') : null,
            highlighted: !entry.claimed && c.highlightedTile == entry.tile,
          );
        }),
      ),
    );
  }

  /* ==================== Bottom Human Info Strip (with Inline Non-Overlapping Turn Prompt!) ==================== */
  Widget _buildHumanInfoStrip(
    BuildContext context,
    GameController c,
    ParlorPalette pal, {
    required bool compact,
  }) {
    final abs = c.absSeatAt(0);
    final p = c.players[abs];
    final isActive = c.current == abs && !c.over;
    final meldSummary = _meldSummaryText(p.melds);
    final bubble = c.speechBubbles[abs];

    // Active Ting waits (selected tile OR current 13-tile hand)
    List<TingWait>? activeWaits;
    String tingPrefix = '听牌';
    if (c.selectedHandIndex >= 0 && c.selectedHandIndex < p.hand.length) {
      final selTile = p.hand[c.selectedHandIndex];
      if (c.tingMap.containsKey(selTile)) {
        activeWaits = c.tingMap[selTile];
        tingPrefix = '打${tileShortName(selTile)}听';
      }
    }
    activeWaits ??= c.tingMap[-1];

    final showInlinePrompt = c.turnPromptText != null &&
        c.pendingClaim == null &&
        c.chiChoiceOptions == null &&
        c.kongChoiceOptions == null &&
        (c.pendingTurn == null || (!c.pendingTurn!.canHu && c.pendingTurn!.kongs.isEmpty));

    return Row(
      children: [
        _seatBadge(c, pal, abs: abs, isActive: isActive, compact: compact),
        const SizedBox(width: 8),

        // Human Melds, Flowers & Speech Bubble
        Expanded(
          child: Row(
            children: [
              if (p.melds.isNotEmpty || p.flowers.isNotEmpty || bubble != null)
                Flexible(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (p.melds.isNotEmpty) ...[
                          _meldGroupRow(c, p.melds, tileW: compact ? 20 : 24),
                          if (meldSummary != null) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.black38,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: pal.goldMid.withValues(alpha: 0.4)),
                              ),
                              child: Text(meldSummary, style: parlorText(size: 9.5, color: pal.goldBright)),
                            ),
                          ],
                        ],
                        if (p.flowers.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          for (final f in p.flowers)
                            Padding(
                              padding: const EdgeInsets.only(right: 2),
                              child: MahjongTileWidget(
                                tile: f,
                                width: compact ? 18 : 22,
                                height: (compact ? 18 : 22) * 1.38,
                                theme: c.theme,
                                flat: true,
                              ),
                            ),
                        ],
                        if (bubble != null) ...[
                          const SizedBox(width: 8),
                          _speechBubble(bubble, pal),
                        ],
                      ],
                    ),
                  ),
                ),

              // Inline Centered Turn Prompt (NEVER touches or blocks hand tiles!)
              if (showInlinePrompt)
                Expanded(
                  child: Center(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xCC0A2218),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: pal.goldMid.withValues(alpha: 0.72), width: 1.0),
                      ),
                      child: Text(
                        c.turnPromptText!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: parlorText(size: 11, weight: FontWeight.w700, color: pal.goldBright),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),

        // Ting Hint Pill
        if (activeWaits != null && activeWaits.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(left: 6),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
            decoration: BoxDecoration(
              gradient: const LinearGradient(colors: [Color(0xDD065F46), Color(0xDD047857)]),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFFFE58F), width: 1.0),
            ),
            child: Text(
              '✨ $tingPrefix：${activeWaits.take(4).map((w) => "${tileShortName(w.tile)}(余${w.remaining})").join(" ")}${activeWaits.length > 4 ? "…" : ""}',
              style: parlorText(size: 10.5, weight: FontWeight.w800, color: const Color(0xFFFFF8DC)),
            ),
          ),

        // Native Gold Vector Quick Chat Button
        Padding(
          padding: const EdgeInsets.only(left: 6),
          child: InkWell(
            onTap: () {
              c.audio.playButton();
              showQuickChatDialog(context, c);
            },
            borderRadius: BorderRadius.circular(10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.44),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: pal.goldMid.withValues(alpha: 0.65)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.chat_bubble_rounded, size: 12.5, color: pal.goldBright),
                  const SizedBox(width: 4),
                  Text('聊天', style: parlorText(size: 10.5, weight: FontWeight.w700, color: pal.goldBright)),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHumanHandRow(
    GameController c,
    ParlorPalette pal, {
    required double tileW,
    required double tileH,
  }) {
    final abs = c.absSeatAt(0);
    final p = c.players[abs];
    final isMyTurn = c.current == c.me && c.pendingTurn != null && !c.pendingTurn!.isOpeningFourWilds;

    final indexed = <({int tile, int origIndex, bool isDrawn})>[];
    var drawnMarked = false;
    final drawnCandidate = (p.lastDrawn != null && p.hand.length % 3 == 2) ? p.lastDrawn : null;
    int? drawnOrigIdx;
    if (drawnCandidate != null) {
      drawnOrigIdx = p.hand.lastIndexOf(drawnCandidate);
    }

    for (var i = 0; i < p.hand.length; i++) {
      if (i == drawnOrigIdx && !drawnMarked) {
        drawnMarked = true;
        continue;
      }
      indexed.add((tile: p.hand[i], origIndex: i, isDrawn: false));
    }
    if (drawnOrigIdx != null && drawnOrigIdx >= 0 && drawnOrigIdx < p.hand.length) {
      indexed.add((tile: p.hand[drawnOrigIdx], origIndex: drawnOrigIdx, isDrawn: true));
    }

    return SizedBox(
      height: tileH + 18,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.bottomCenter,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: indexed.map((item) {
              final t = item.tile;
              final isForb = p.forbiddenDiscard != null && t == p.forbiddenDiscard;
              final isTing = isMyTurn && t != kWildTile && c.tingMap.containsKey(t);
              final isSelected = c.selectedHandIndex == item.origIndex;

              return Padding(
                padding: EdgeInsets.only(left: item.isDrawn ? 10.0 : 1.5, right: 1.5),
                child: MahjongTileWidget(
                  tile: t,
                  width: tileW,
                  height: tileH,
                  theme: c.theme,
                  selected: isSelected,
                  isForbidden: isForb,
                  isTing: isTing,
                  highlighted: !isSelected && c.highlightedTile == t,
                  onTap: () => c.onHumanTileTap(t, item.origIndex),
                  onDragDiscard: isMyTurn ? () => c.onHumanTileDragDiscard(t) : null,
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  /* ==================== Melds Helper Widgets ==================== */
  Widget _meldGroupRow(GameController c, List<Meld> melds, {required double tileW}) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < melds.length; i++) ...[
          _singleMeldWidget(c, melds[i], tileW: tileW),
          if (i < melds.length - 1) const SizedBox(width: 5),
        ],
      ],
    );
  }

  Widget _singleMeldWidget(GameController c, Meld m, {required double tileW}) {
    final tileH = tileW * 1.36;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(m.tiles.length, (i) {
        final t = m.tiles[i];
        final isHiddenConcealed = m.kind == 'concealed' && (i == 0 || i == 3);
        return Padding(
          padding: const EdgeInsets.only(right: 1),
          child: MahjongTileWidget(
            tile: t,
            width: tileW,
            height: tileH,
            theme: c.theme,
            covered: isHiddenConcealed,
            flat: true,
            isNewMeld: m.isNew,
            wildAs: (!isHiddenConcealed && t == kWildTile && m.wildAs != null) ? m.wildAs : null,
          ),
        );
      }),
    );
  }

  String? _meldSummaryText(List<Meld> melds) {
    if (melds.isEmpty) return null;
    var chi = 0, peng = 0, gang = 0, tiles = 0;
    for (final m in melds) {
      tiles += m.tiles.length;
      if (m.kind == 'chi') {
        chi++;
      } else if (m.kind == 'pon') {
        peng++;
      } else {
        gang++;
      }
    }
    final parts = <String>[];
    if (peng > 0) parts.add('碰×$peng');
    if (chi > 0) parts.add('吃×$chi');
    if (gang > 0) parts.add('杠×$gang');
    return '${parts.join(" ")} · 共$tiles张';
  }

  /* ==================== Action Buttons & Wild Choice Trays ==================== */
  bool _hasActionBar(GameController c) {
    if (c.chiChoiceOptions != null || c.kongChoiceOptions != null) return false;
    if (c.pendingClaim != null) return true;
    if (c.pendingTurn != null && (c.pendingTurn!.canHu || c.pendingTurn!.kongs.isNotEmpty)) {
      return true;
    }
    return false;
  }

  Widget _buildActionBar(BuildContext context, GameController c, ParlorPalette pal) {
    final buttons = <Widget>[];

    Widget actBtn({
      required String label,
      String? badge,
      required List<Color> gradient,
      required Color border,
      required VoidCallback onTap,
      bool big = false,
    }) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Ink(
              padding: EdgeInsets.symmetric(horizontal: big ? 20 : 15, vertical: big ? 9 : 8),
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: gradient),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: border, width: big ? 2.0 : 1.4),
                boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 10, offset: Offset(0, 4))],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: parlorText(
                      size: big ? 17 : 15,
                      weight: FontWeight.w900,
                      color: const Color(0xFFFFF8DC),
                      letterSpacing: 1,
                    ),
                  ),
                  if (badge != null) ...[
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                      decoration: BoxDecoration(
                        color: Colors.black45,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFFFFE58F), width: 0.8),
                      ),
                      child: Text(badge, style: parlorText(size: 9.5, weight: FontWeight.w800, color: const Color(0xFFFFE58F))),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (c.pendingTurn != null) {
      final pt = c.pendingTurn!;
      if (pt.canHu) {
        buttons.add(actBtn(
          label: pt.huLabel,
          gradient: const [Color(0xFFEF4444), Color(0xFF991B1B)],
          border: const Color(0xFFFFE58F),
          big: true,
          onTap: () => pt.onSubmit('tsumo'),
        ));
      }
      if (pt.kongs.isNotEmpty) {
        buttons.add(actBtn(
          label: pt.kongs.length == 1
              ? (pt.kongs.first.kind == 'concealed' ? '暗杠' : '补杠')
              : '杠牌',
          gradient: const [Color(0xFF9333EA), Color(0xFF581C87)],
          border: const Color(0xFFE9D5FF),
          onTap: () async {
            if (pt.canHu) {
              final ok = await showHuConfirmDialog(context, c.theme, '杠牌');
              if (!ok) return;
            }
            if (pt.kongs.length == 1) {
              pt.onSubmit('kong', kong: pt.kongs.first);
            } else {
              c.openKongChoices(pt.kongs);
            }
          },
        ));
      }
      if (pt.isOpeningFourWilds) {
        buttons.add(actBtn(
          label: '过',
          gradient: const [Color(0xFF475569), Color(0xFF1E293B)],
          border: Colors.white54,
          onTap: () async {
            final ok = await showHuConfirmDialog(context, c.theme, '过牌');
            if (ok) pt.onSubmit('pass');
          },
        ));
      }
    } else if (c.pendingClaim != null) {
      final pc = c.pendingClaim!;
      final opts = pc.options;

      if (opts.canHu) {
        buttons.add(actBtn(
          label: '胡 牌',
          gradient: const [Color(0xFFEF4444), Color(0xFF991B1B)],
          border: const Color(0xFFFFE58F),
          big: true,
          onTap: () => pc.onSubmit('hu'),
        ));
      }
      if (opts.canGang) {
        buttons.add(actBtn(
          label: '明 杠',
          gradient: const [Color(0xFF9333EA), Color(0xFF581C87)],
          border: const Color(0xFFE9D5FF),
          onTap: () async {
            if (opts.canHu && !await showHuConfirmDialog(context, c.theme, '明杠')) return;
            pc.onSubmit('gang');
          },
        ));
      }
      if (opts.canPeng) {
        buttons.add(actBtn(
          label: '碰',
          badge: opts.pengUsesWild ? '含飞' : null,
          gradient: const [Color(0xFFD97706), Color(0xFF92400E)],
          border: const Color(0xFFFFE58F),
          onTap: () async {
            if (opts.canHu && !await showHuConfirmDialog(context, c.theme, '碰牌')) return;
            pc.onSubmit('peng', meld: opts.pengOpts.isNotEmpty ? opts.pengOpts.first : null);
          },
        ));
      }
      if (opts.canChi) {
        buttons.add(actBtn(
          label: '吃',
          badge: opts.chiOnlyWild ? '含飞' : null,
          gradient: const [Color(0xFF0284C7), Color(0xFF075985)],
          border: const Color(0xFFBAE6FD),
          onTap: () async {
            if (opts.canHu && !await showHuConfirmDialog(context, c.theme, '吃牌')) return;
            if (opts.chiOpts.length == 1) {
              pc.onSubmit('chi', meld: opts.chiOpts.first);
            } else {
              c.openChiChoices(opts.chiOpts);
            }
          },
        ));
      }
      buttons.add(actBtn(
        label: '过',
        gradient: const [Color(0xFF475569), Color(0xFF1E293B)],
        border: Colors.white54,
        onTap: () async {
          if (opts.canHu && !await showHuConfirmDialog(context, c.theme, '放弃胡牌')) return;
          pc.onSubmit('pass');
        },
      ));
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.56),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: pal.goldMid.withValues(alpha: 0.65)),
        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 12)],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: buttons),
    );
  }

  Widget _buildChiChoiceTray(GameController c, ParlorPalette pal) {
    final opts = c.chiChoiceOptions!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: pal.panelBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: pal.goldBright, width: 1.6),
        boxShadow: const [BoxShadow(color: Colors.black87, blurRadius: 18)],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('请选择吃牌组合（支持飞牌任意替位）', style: parlorText(size: 12, weight: FontWeight.w800, color: pal.goldBright)),
              const SizedBox(width: 12),
              InkWell(
                onTap: c.closeChoicePopups,
                child: Text('取消', style: parlorText(size: 11.5, color: const Color(0xFFFCA5A5))),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: opts.map((opt) {
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  child: InkWell(
                    onTap: () => c.pendingClaim?.onSubmit('chi', meld: opt),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(8, 12, 8, 6),
                      decoration: BoxDecoration(
                        color: opt.usesWild
                            ? const Color(0x33D97706)
                            : Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: opt.usesWild ? const Color(0xFFFFD54F) : pal.goldMid.withValues(alpha: 0.55),
                          width: opt.usesWild ? 1.5 : 1.0,
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: opt.tiles.map((t) {
                              return Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 1.5),
                                child: MahjongTileWidget(
                                  tile: t,
                                  width: 28,
                                  height: 39,
                                  theme: c.theme,
                                  flat: true,
                                  wildAs: (t == kWildTile && opt.wildAs != null) ? opt.wildAs : null,
                                ),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            opt.usesWild && opt.wildAs != null
                                ? '✨ 飞代${tileShortName(opt.wildAs!)}'
                                : opt.seq.map(tileShortName).join('-'),
                            style: parlorText(
                              size: 10,
                              weight: FontWeight.w800,
                              color: opt.usesWild ? const Color(0xFFFFE58F) : Colors.white70,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKongChoiceTray(GameController c, ParlorPalette pal) {
    final kongs = c.kongChoiceOptions!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: pal.panelBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: pal.goldBright, width: 1.6),
        boxShadow: const [BoxShadow(color: Colors.black87, blurRadius: 18)],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('请选择要杠的牌', style: parlorText(size: 12, weight: FontWeight.w800, color: pal.goldBright)),
              const SizedBox(width: 12),
              InkWell(
                onTap: c.closeChoicePopups,
                child: Text('取消', style: parlorText(size: 11.5, color: const Color(0xFFFCA5A5))),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: kongs.map((k) {
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5),
                child: InkWell(
                  onTap: () => c.pendingTurn?.onSubmit('kong', kong: k),
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0x339333EA),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFE9D5FF)),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MahjongTileWidget(tile: k.tile, width: 30, height: 42, theme: c.theme, flat: true),
                        const SizedBox(height: 4),
                        Text(
                          '${k.kind == "concealed" ? "暗杠" : "补杠"} ${tileShortName(k.tile)}',
                          style: parlorText(size: 10.5, weight: FontWeight.w800, color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}
