import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../controllers/game_controller.dart';
import '../engine/mahjong_engine.dart';
import '../theme/parlor_theme.dart';
import '../widgets/game_modals.dart';
import '../widgets/mahjong_tile_widget.dart';

/// Flagship Luxury 3D Mahjong Parlor Title & Lobby Screen (v4.0.0 Native)
class LobbyScreen extends StatefulWidget {
  final GameController controller;
  const LobbyScreen({super.key, required this.controller});

  @override
  State<LobbyScreen> createState() => _LobbyScreenState();
}

class _LobbyScreenState extends State<LobbyScreen> with SingleTickerProviderStateMixin {
  late final TextEditingController _nameCtrl;
  late final AnimationController _floatCtrl;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.controller.playerName);
    _floatCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant LobbyScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_nameCtrl.text != widget.controller.playerName &&
        widget.controller.playerName.isNotEmpty) {
      _nameCtrl.text = widget.controller.playerName;
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _floatCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final pal = ParlorPalette.of(c.theme);

    return Scaffold(
      backgroundColor: pal.feltEdge,
      body: Stack(
        children: [
          // 1. Luxury Parlor Woven Felt & Rosewood Frame Backdrop
          Positioned.fill(
            child: CustomPaint(
              painter: ParlorBackdropPainter(palette: pal),
            ),
          ),

          // 2. Main Responsive Content
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide = constraints.maxWidth >= 620;
                return Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.symmetric(
                      horizontal: isWide ? 28 : 18,
                      vertical: isWide ? 14 : 18,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 900),
                      child: isWide
                          ? Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(flex: 11, child: _buildCrestPanel(c, pal, compact: constraints.maxHeight < 380)),
                                const SizedBox(width: 24),
                                Expanded(flex: 12, child: _buildActionCard(c, pal)),
                              ],
                            )
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _buildCrestPanel(c, pal, compact: true),
                                const SizedBox(height: 16),
                                _buildActionCard(c, pal),
                              ],
                            ),
                    ),
                  ),
                );
              },
            ),
          ),

          // 3. Online Lobby Modal
          if (c.showLobbyDialog) OnlineLobbyOverlay(controller: c),

          // 4. Floating Toast
          if (c.toastText != null)
            Positioned(
              top: 14,
              left: 16,
              child: SafeArea(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  decoration: BoxDecoration(
                    color: const Color(0xEE101C16),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: pal.goldMid, width: 1.2),
                    boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 10)],
                  ),
                  child: Text(
                    c.toastText!,
                    style: parlorText(size: 12.5, weight: FontWeight.w700, color: pal.goldBright),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildCrestPanel(GameController c, ParlorPalette pal, {required bool compact}) {
    final tileW = compact ? 46.0 : 58.0;
    final tileH = tileW * 1.38;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Floating 3D Tile Fan Crest (發 · 飛[万能] · 中)
        AnimatedBuilder(
          animation: _floatCtrl,
          builder: (_, child) {
            final dy = math.sin(_floatCtrl.value * math.pi) * -5.0;
            return Transform.translate(offset: Offset(0, dy), child: child);
          },
          child: SizedBox(
            height: tileH + 22,
            width: tileW * 3.1,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Subtle golden halo behind crest
                Container(
                  width: tileW * 2.5,
                  height: tileW * 1.4,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFFFD54F).withValues(alpha: 0.25),
                        blurRadius: 36,
                        spreadRadius: 8,
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: tileW * 0.16,
                  top: 14,
                  child: Transform.rotate(
                    angle: -0.18,
                    child: MahjongTileWidget(tile: 32, width: tileW, height: tileH, theme: c.theme),
                  ),
                ),
                Positioned(
                  right: tileW * 0.16,
                  top: 14,
                  child: Transform.rotate(
                    angle: 0.18,
                    child: MahjongTileWidget(tile: 31, width: tileW, height: tileH, theme: c.theme),
                  ),
                ),
                Positioned(
                  top: 2,
                  child: MahjongTileWidget(
                    tile: kWildTile,
                    width: tileW * 1.08,
                    height: tileH * 1.08,
                    theme: c.theme,
                  ),
                ),
              ],
            ),
          ),
        ),
        SizedBox(height: compact ? 6 : 12),

        // Calligraphy Title
        ShaderMask(
          shaderCallback: (bounds) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFFF8DC), Color(0xFFFFD54F), Color(0xFFD97706)],
          ).createShader(bounds),
          child: Text(
            '打 麻 将',
            style: parlorText(
              size: compact ? 36 : 46,
              weight: FontWeight.w900,
              color: Colors.white,
              letterSpacing: 6,
              shadows: const [
                Shadow(color: Colors.black87, offset: Offset(0, 4), blurRadius: 10),
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '豪华立体国风雀馆 · 万能飞牌纯原生版',
          textAlign: TextAlign.center,
          style: parlorText(
            size: compact ? 11.5 : 13,
            weight: FontWeight.w700,
            color: pal.goldBright.withValues(alpha: 0.9),
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          alignment: WrapAlignment.center,
          children: [
            _featureBadge('✨ 飞牌万能吃碰胡', pal),
            _featureBadge('👑 开局四飞天胡', pal),
            _featureBadge('🌐 跨端实时联机', pal),
          ],
        ),
      ],
    );
  }

  Widget _featureBadge(String text, ParlorPalette pal) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.34),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: pal.goldMid.withValues(alpha: 0.5)),
      ),
      child: Text(text, style: parlorText(size: 10.5, color: pal.goldBright)),
    );
  }

  Widget _buildActionCard(GameController c, ParlorPalette pal) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      decoration: BoxDecoration(
        color: pal.panelBg.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: pal.goldMid.withValues(alpha: 0.78), width: 1.6),
        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 24, offset: Offset(0, 8))],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Nickname Bar
          Row(
            children: [
              Icon(Icons.person_rounded, size: 18, color: pal.goldBright),
              const SizedBox(width: 6),
              Expanded(
                child: TextField(
                  controller: _nameCtrl,
                  maxLength: 8,
                  style: parlorText(size: 13.5, color: Colors.white),
                  onChanged: (v) => c.setPlayerName(v, updateTable: false),
                  decoration: InputDecoration(
                    counterText: '',
                    isDense: true,
                    hintText: '输入您的雀神昵称（留空随机）',
                    hintStyle: parlorText(size: 12, color: Colors.white38),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    filled: true,
                    fillColor: Colors.black.withValues(alpha: 0.35),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: pal.goldMid.withValues(alpha: 0.4)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: pal.goldBright, width: 1.4),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () {
                  final rnd = c.pickRandomName();
                  _nameCtrl.text = rnd;
                  c.setPlayerName(rnd, updateTable: false);
                  c.audio.playButton();
                },
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: pal.goldMid.withValues(alpha: 0.55)),
                  ),
                  child: Text('🎲 随机', style: parlorText(size: 12, color: pal.goldBright)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Primary CTA: Start Single Player
          _luxuryLaunchButton(
            title: '开始单人对局',
            subtitle: '立即开桌 · 对战 3 位智能雀神 AI',
            icon: Icons.casino_rounded,
            gradient: const [Color(0xFFDC2626), Color(0xFF991B1B)],
            borderColor: const Color(0xFFFFE58F),
            onTap: () => c.startSinglePlayer(),
          ),
          const SizedBox(height: 10),

          // Secondary CTA: Online Multiplayer
          _luxuryLaunchButton(
            title: '好友联机对战',
            subtitle: '创建 4 位房号或扫码加入 · iOS/Android/Web 互通',
            icon: Icons.groups_rounded,
            gradient: const [Color(0xFF059669), Color(0xFF065F46)],
            borderColor: const Color(0xFF6EE7B7),
            onTap: () => c.openOnlineLobby(),
          ),
          const SizedBox(height: 12),

          // Quick Utility Strip + Version Badge
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _utilityBtn('📖 规则', () {
                      c.audio.playButton();
                      showRulesDialog(context, c.theme);
                    }),
                    _utilityBtn(c.audio.muted ? '🔇 静音' : '🔊 音效', () => c.toggleMuted()),
                    _utilityBtn(c.audio.bgmMuted ? '🎵 乐关' : '🎵 古筝', () => c.toggleBgmMuted()),
                    _utilityBtn('⚙️ 设置', () {
                      c.audio.playButton();
                      showSettingsDialog(context, c);
                    }),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              if (c.availableUpdate != null)
                InkWell(
                  onTap: () => showUpdateDialog(context, c, c.availableUpdate!),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [Color(0xFFD97706), Color(0xFFB91C1C)]),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFFFE58F), width: 1.1),
                    ),
                    child: Text(
                      '✨ 新版 v${c.availableUpdate!.version}',
                      style: parlorText(size: 10, weight: FontWeight.w900, color: const Color(0xFFFFF8DC)),
                    ),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.black38,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: pal.goldMid.withValues(alpha: 0.4)),
                  ),
                  child: Text('v${c.updater.installedVersion} Native', style: parlorText(size: 10, color: pal.goldBright)),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _luxuryLaunchButton({
    required String title,
    required String subtitle,
    required IconData icon,
    required List<Color> gradient,
    required Color borderColor,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          decoration: BoxDecoration(
            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: gradient),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor, width: 1.5),
            boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 10, offset: Offset(0, 4))],
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.24),
                  shape: BoxShape.circle,
                  border: Border.all(color: borderColor.withValues(alpha: 0.6)),
                ),
                child: Icon(icon, size: 22, color: const Color(0xFFFFF8DC)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: parlorText(size: 16, weight: FontWeight.w900, color: const Color(0xFFFFF8DC), letterSpacing: 1),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: parlorText(size: 11, color: Colors.white.withValues(alpha: 0.85)),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, size: 24, color: Color(0xFFFFF8DC)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _utilityBtn(String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: Colors.white24),
        ),
        child: Text(label, style: parlorText(size: 11, color: Colors.white)),
      ),
    );
  }
}

/// Shared Luxury Rosewood Rail + Brass Filigree Corners + Woven Felt CustomPainter Backdrop
class ParlorBackdropPainter extends CustomPainter {
  final ParlorPalette palette;
  const ParlorBackdropPainter({required this.palette});

  @override
  void paint(Canvas canvas, Size size) {
    final fullRect = Offset.zero & size;

    // 1. Overhead Spotlight Radial Felt Gradient
    final feltPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(0, -0.05),
        radius: 0.95,
        colors: [palette.feltCenter, palette.feltMid, palette.feltEdge],
        stops: const [0.0, 0.56, 1.0],
      ).createShader(fullRect);
    canvas.drawRect(fullRect, feltPaint);

    // 2. Subtle Woven Silk Diamond Pattern
    final weavePaint = Paint()
      ..color = palette.feltWeave
      ..strokeWidth = 0.7;
    const step = 34.0;
    for (double x = -size.height; x < size.width + size.height; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x + size.height, size.height), weavePaint);
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), weavePaint);
    }

    // 3. Rosewood Parlor Table Border Rail + Brass Trim
    const rail = 8.0;
    final outerPath = Path()..addRect(fullRect);
    final innerRect = Rect.fromLTWH(rail, rail, size.width - rail * 2, size.height - rail * 2);
    if (innerRect.width > 20 && innerRect.height > 20) {
      final railPath = Path.combine(
        PathOperation.difference,
        outerPath,
        Path()..addRRect(RRect.fromRectAndRadius(innerRect, const Radius.circular(14))),
      );
      canvas.drawPath(
        railPath,
        Paint()
          ..shader = LinearGradient(
            colors: [palette.railOuter, palette.railInner, palette.railOuter],
          ).createShader(fullRect),
      );

      // Gold hairline trim along inner felt rim
      canvas.drawRRect(
        RRect.fromRectAndRadius(innerRect, const Radius.circular(14)),
        Paint()
          ..color = palette.goldMid.withValues(alpha: 0.58)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4,
      );

      // Brass Corner L-Ornaments
      final brass = Paint()
        ..color = palette.goldBright.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round;
      const cl = 18.0;
      // Top-left
      canvas.drawLine(Offset(innerRect.left + 4, innerRect.top + cl), Offset(innerRect.left + 4, innerRect.top + 4), brass);
      canvas.drawLine(Offset(innerRect.left + 4, innerRect.top + 4), Offset(innerRect.left + cl, innerRect.top + 4), brass);
      // Top-right
      canvas.drawLine(Offset(innerRect.right - cl, innerRect.top + 4), Offset(innerRect.right - 4, innerRect.top + 4), brass);
      canvas.drawLine(Offset(innerRect.right - 4, innerRect.top + 4), Offset(innerRect.right - 4, innerRect.top + cl), brass);
      // Bottom-left
      canvas.drawLine(Offset(innerRect.left + 4, innerRect.bottom - cl), Offset(innerRect.left + 4, innerRect.bottom - 4), brass);
      canvas.drawLine(Offset(innerRect.left + 4, innerRect.bottom - 4), Offset(innerRect.left + cl, innerRect.bottom - 4), brass);
      // Bottom-right
      canvas.drawLine(Offset(innerRect.right - cl, innerRect.bottom - 4), Offset(innerRect.right - 4, innerRect.bottom - 4), brass);
      canvas.drawLine(Offset(innerRect.right - 4, innerRect.bottom - 4), Offset(innerRect.right - 4, innerRect.bottom - cl), brass);
    }
  }

  @override
  bool shouldRepaint(covariant ParlorBackdropPainter old) => old.palette != palette;
}
