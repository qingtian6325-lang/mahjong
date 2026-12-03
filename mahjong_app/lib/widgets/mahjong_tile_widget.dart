import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../controllers/game_controller.dart';
import '../engine/mahjong_engine.dart';
import '../theme/parlor_theme.dart';

/// 3D Sculpted Bone-Porcelain & Jade Mahjong Tile Widget (v4.0.0 Native)
/// Vector-painted CustomPainter faces for all 43 tiles (Wan, Tiao, Tong, Winds, Dragons, Wild 飛, Flowers).
class MahjongTileWidget extends StatefulWidget {
  final int tile;
  final double width;
  final double height;
  final TableTheme theme;
  final bool covered;
  final bool selected;
  final bool isForbidden;
  final bool isTing;
  final bool isLastDiscard;
  final bool highlighted;
  final bool isWinTile;
  final bool isNewMeld;
  final int? wildAs;
  final String? claimedType; // 'peng' | 'chi' | 'gang'
  final bool flat; // true for table discards & melds (thinner 3D lip)
  final VoidCallback? onTap;
  final VoidCallback? onDragDiscard;

  const MahjongTileWidget({
    super.key,
    required this.tile,
    required this.width,
    required this.height,
    this.theme = TableTheme.emerald,
    this.covered = false,
    this.selected = false,
    this.isForbidden = false,
    this.isTing = false,
    this.isLastDiscard = false,
    this.highlighted = false,
    this.isWinTile = false,
    this.isNewMeld = false,
    this.wildAs,
    this.claimedType,
    this.flat = false,
    this.onTap,
    this.onDragDiscard,
  });

  @override
  State<MahjongTileWidget> createState() => _MahjongTileWidgetState();
}

class _MahjongTileWidgetState extends State<MahjongTileWidget> {
  double _dragDy = 0;

  @override
  Widget build(BuildContext context) {
    final pal = ParlorPalette.of(widget.theme);
    final isWildTile = !widget.covered && widget.tile == kWildTile;
    final radius = (widget.width * 0.16).clamp(3.0, 9.0);
    final slabDepth = widget.flat
        ? (widget.height * 0.08).clamp(2.0, 4.0)
        : (widget.height * 0.10).clamp(3.0, 6.0);

    final liftY = (widget.selected ? -13.0 : 0.0) + _dragDy.clamp(-28.0, 0.0);

    Widget tileCore = AnimatedContainer(
      duration: const Duration(milliseconds: 130),
      curve: Curves.easeOutCubic,
      transform: Matrix4.translationValues(0, liftY, 0),
      width: widget.width,
      height: widget.height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // 1. 3D Sculpted Base Body
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: widget.covered
                      ? [pal.tileBackTop, pal.tileBackBottom]
                      : (isWildTile
                          ? const [Color(0xFFC88719), Color(0xFF7B4A07)]
                          : [pal.tileBackTop, pal.tileBackBottom]),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: widget.selected ? 0.58 : 0.36),
                    blurRadius: widget.selected ? 10 : 4,
                    offset: Offset(0, widget.selected ? 8 : 3),
                  ),
                  if (widget.selected || widget.isWinTile || widget.isNewMeld)
                    BoxShadow(
                      color: const Color(0xFFFFD54F).withValues(alpha: 0.72),
                      blurRadius: 10,
                      spreadRadius: 1,
                    ),
                  if (widget.highlighted && !widget.selected)
                    BoxShadow(
                      color: const Color(0xFF38E8C6).withValues(alpha: 0.78),
                      blurRadius: 8,
                      spreadRadius: 1,
                    ),
                  if (widget.isLastDiscard)
                    BoxShadow(
                      color: const Color(0xFFFF5252).withValues(alpha: 0.85),
                      blurRadius: 10,
                      spreadRadius: 1.5,
                    ),
                ],
              ),
            ),
          ),

          // 2. Covered 3D Sculpted Jade Tile Back (with subtle ivory thickness lip) OR Ivory Front Face
          if (widget.covered) ...[
            // Subtle bottom ivory base edge for realistic 3D standing mahjong silhouette
            Positioned(
              left: 0.8,
              right: 0.8,
              top: 1.5,
              bottom: 0.6,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFE7DEC9), Color(0xFFC5B698)],
                  ),
                ),
              ),
            ),
            // Sculpted glossy jade tile back cap
            Positioned(
              left: 0.6,
              right: 0.6,
              top: 0,
              bottom: (slabDepth * 0.78).clamp(2.2, 5.0),
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      pal.tileBackBorder,
                      pal.tileBackTop,
                      pal.tileBackBottom,
                    ],
                    stops: const [0.0, 0.42, 1.0],
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.28),
                    width: 0.8,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular((radius - 0.8).clamp(1.5, 7.0)),
                  child: Stack(
                    children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        height: widget.height * 0.34,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.white.withValues(alpha: 0.28),
                                Colors.white.withValues(alpha: 0.0),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _TileBackPainter(accent: pal.goldBright.withValues(alpha: 0.26)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ] else ...[
            // Ivory middle rim
            Positioned(
              left: 0.6,
              right: 0.6,
              top: 0,
              bottom: slabDepth * 0.45,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(radius),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: isWildTile
                        ? const [Color(0xFFFFE082), Color(0xFFD69824)]
                        : const [Color(0xFFF3EBDC), Color(0xFFD9CCB3)],
                  ),
                ),
              ),
            ),
            // Polished Bone-Porcelain Front Face
            Positioned(
              left: 1.2,
              right: 1.2,
              top: 0.8,
              bottom: slabDepth,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular((radius - 1).clamp(2.0, 8.0)),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: isWildTile
                        ? const [Color(0xFFFFFCE6), Color(0xFFFFE082), Color(0xFFF5B83D)]
                        : const [Color(0xFFFFFEFA), Color(0xFFFBF6EA), Color(0xFFF1E7D2)],
                  ),
                  border: Border.all(
                    color: widget.isLastDiscard
                        ? const Color(0xFFFF5252)
                        : (widget.selected || widget.isWinTile
                            ? const Color(0xFFFFD54F)
                            : (isWildTile
                                ? const Color(0xFFD4921A)
                                : const Color(0xFFD8CBB1))),
                    width: (widget.selected || widget.isLastDiscard || widget.isWinTile) ? 1.6 : 0.85,
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular((radius - 1.5).clamp(1.5, 7.0)),
                  child: Stack(
                    children: [
                      // Subtle top specular highlight
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        height: widget.height * 0.28,
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Colors.white.withValues(alpha: isWildTile ? 0.55 : 0.65),
                                  Colors.white.withValues(alpha: 0.0),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Vector Tile Artwork
                      Positioned.fill(
                        child: CustomPaint(
                          painter: _MahjongFacePainter(tile: widget.tile),
                        ),
                      ),
                      // Claimed or Forbidden dim veil
                      if (widget.claimedType != null || widget.isForbidden)
                        Positioned.fill(
                          child: Container(
                            color: Colors.black.withValues(alpha: widget.isForbidden ? 0.32 : 0.44),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ],

          // 3. Unclipped Floating Badges & Indicators
          if (widget.selected && !widget.covered)
            Positioned(
              top: -19,
              left: -10,
              right: -10,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: isWildTile
                          ? const [Color(0xFFB45309), Color(0xFF78350F)]
                          : const [Color(0xFFE53935), Color(0xFFB71C1C)],
                    ),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFFFE082), width: 0.9),
                    boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 4)],
                  ),
                  child: Text(
                    isWildTile ? '不可打出' : '出牌 ⬆',
                    maxLines: 1,
                    overflow: TextOverflow.visible,
                    style: parlorText(size: 8.5, weight: FontWeight.w800, color: Colors.white),
                  ),
                ),
              ),
            ),

          if (widget.isTing && !widget.covered && !widget.selected)
            Positioned(
              top: -5,
              right: -3,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 3.5, vertical: 0.5),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF10B981), Color(0xFF047857)],
                  ),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: const Color(0xFFFFE58F), width: 0.8),
                  boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 3)],
                ),
                child: Text(
                  '听',
                  style: parlorText(size: 8, weight: FontWeight.w900, color: Colors.white),
                ),
              ),
            ),

          if (widget.isForbidden && !widget.covered)
            Positioned(
              bottom: 3,
              left: 1,
              right: 1,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                  decoration: BoxDecoration(
                    color: const Color(0xDDC62828),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '禁打',
                    style: parlorText(size: 8, weight: FontWeight.w800, color: Colors.white),
                  ),
                ),
              ),
            ),

          if (widget.wildAs != null && !widget.covered)
            Positioned(
              top: -7,
              left: -5,
              right: -5,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 3.5, vertical: 0.8),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFD97706), Color(0xFF92400E)],
                    ),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: const Color(0xFFFFF3B0), width: 0.7),
                    boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 3)],
                  ),
                  child: Text(
                    '代${tileShortName(widget.wildAs!)}',
                    maxLines: 1,
                    style: parlorText(size: 7.5, weight: FontWeight.w800, color: Colors.white),
                  ),
                ),
              ),
            ),

          if (widget.claimedType != null && !widget.covered)
            Positioned(
              bottom: 2,
              left: 1,
              right: 1,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 0.5),
                  decoration: BoxDecoration(
                    color: widget.claimedType == 'gang'
                        ? const Color(0xDD9333EA)
                        : (widget.claimedType == 'peng'
                            ? const Color(0xDDD97706)
                            : const Color(0xDD0284C7)),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    widget.claimedType == 'gang'
                        ? '杠'
                        : (widget.claimedType == 'peng' ? '碰' : '吃'),
                    style: parlorText(size: 7.5, weight: FontWeight.w800, color: Colors.white),
                  ),
                ),
              ),
            ),

          if (widget.isLastDiscard && !widget.covered)
            Positioned(
              top: -12,
              left: 0,
              right: 0,
              child: const Center(
                child: Icon(
                  Icons.arrow_drop_down_rounded,
                  size: 18,
                  color: Color(0xFFFF5252),
                  shadows: [Shadow(color: Colors.black87, blurRadius: 4)],
                ),
              ),
            ),

          if (widget.isWinTile && !widget.covered)
            Positioned(
              top: -8,
              right: -4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFFDC2626), Color(0xFF991B1B)]),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: const Color(0xFFFFE58F), width: 0.8),
                ),
                child: Text(
                  '胡',
                  style: parlorText(size: 8, weight: FontWeight.w900, color: const Color(0xFFFFF3B0)),
                ),
              ),
            ),
        ],
      ),
    );

    if (widget.onTap == null && widget.onDragDiscard == null) {
      return tileCore;
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.onTap,
      onVerticalDragUpdate: widget.onDragDiscard == null
          ? null
          : (details) {
              setState(() {
                _dragDy = (_dragDy + details.delta.dy).clamp(-32.0, 4.0);
              });
            },
      onVerticalDragEnd: widget.onDragDiscard == null
          ? null
          : (details) {
              final triggered = _dragDy < -20 || (details.primaryVelocity ?? 0) < -360;
              setState(() => _dragDy = 0);
              if (triggered) widget.onDragDiscard!();
            },
      onVerticalDragCancel: widget.onDragDiscard == null
          ? null
          : () => setState(() => _dragDy = 0),
      child: tileCore,
    );
  }
}

class _TileBackPainter extends CustomPainter {
  final Color accent;
  const _TileBackPainter({required this.accent});

  @override
  void paint(Canvas canvas, Size size) {
    final inset = math.min(size.width, size.height) * 0.16;
    final rect = Rect.fromLTWH(inset, inset, size.width - inset * 2, size.height - inset * 2);
    if (rect.width <= 3 || rect.height <= 3) return;
    final paint = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(2)), paint);
    final cx = size.width / 2;
    final cy = size.height / 2;
    final r = math.min(rect.width, rect.height) * 0.24;
    if (r >= 2) {
      final path = Path()
        ..moveTo(cx, cy - r)
        ..lineTo(cx + r, cy)
        ..lineTo(cx, cy + r)
        ..lineTo(cx - r, cy)
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _TileBackPainter oldDelegate) => oldDelegate.accent != accent;
}

class _MahjongFacePainter extends CustomPainter {
  final int tile;
  const _MahjongFacePainter({required this.tile});

  static const Color _inkNavy = Color(0xFF163263);
  static const Color _inkCrimson = Color(0xFFC61D23);
  static const Color _inkJade = Color(0xFF0E7D41);
  static const Color _inkGold = Color(0xFFB36E0A);

  @override
  void paint(Canvas canvas, Size size) {
    if (tile >= 0 && tile < 9) {
      _paintWan(canvas, size, tile + 1);
    } else if (tile >= 9 && tile < 18) {
      _paintTiao(canvas, size, tile - 8);
    } else if (tile >= 18 && tile < 27) {
      _paintTong(canvas, size, tile - 17);
    } else if (tile >= 27 && tile <= 33) {
      _paintHonor(canvas, size, tile - 27);
    } else if (tile == kWildTile) {
      _paintWild(canvas, size);
    } else if (isFlower(tile)) {
      _paintFlower(canvas, size, tile - 35);
    }
  }

  void _drawText(
    Canvas canvas,
    String text,
    Offset center,
    double fontSize,
    Color color, {
    FontWeight weight = FontWeight.w900,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: weight,
          color: color,
          height: 1.0,
          fontFamilyFallback: const [
            'Songti SC',
            'Kaiti SC',
            'Noto Serif CJK SC',
            'PingFang SC',
            'sans-serif',
          ],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(center.dx - tp.width / 2, center.dy - tp.height / 2));
  }

  /* ==================== 万 (Characters) ==================== */
  void _paintWan(Canvas canvas, Size size, int rank) {
    const nums = ['一', '二', '三', '四', '伍', '六', '七', '八', '九'];
    final numSize = size.height * 0.36;
    final wanSize = size.height * 0.38;
    _drawText(
      canvas,
      nums[rank - 1],
      Offset(size.width * 0.5, size.height * 0.29),
      numSize,
      _inkNavy,
    );
    _drawText(
      canvas,
      '萬',
      Offset(size.width * 0.5, size.height * 0.70),
      wanSize,
      _inkCrimson,
    );
  }

  /* ==================== 条 (Bamboos) ==================== */
  void _paintTiao(Canvas canvas, Size size, int rank) {
    if (rank == 1) {
      _paintYaoji(canvas, size);
      return;
    }
    final w = size.width;
    final h = size.height;

    void stalk(double cx, double cy, double len, double thick, Color color, {double angle = 0}) {
      canvas.save();
      canvas.translate(cx, cy);
      canvas.rotate(angle);
      final halfL = len / 2;
      final halfT = thick / 2;
      final rrect = RRect.fromRectAndRadius(
        Rect.fromLTRB(-halfT, -halfL, halfT, halfL),
        Radius.circular(halfT),
      );
      final bodyPaint = Paint()..color = color;
      canvas.drawRRect(rrect, bodyPaint);

      // Highlight stripe
      final hiPaint = Paint()
        ..color = Colors.white.withValues(alpha: 0.45)
        ..strokeWidth = (thick * 0.22).clamp(0.6, 1.8)
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(-halfT * 0.3, -halfL * 0.65), Offset(-halfT * 0.3, halfL * 0.65), hiPaint);

      // Center bamboo joint notch
      final jointPaint = Paint()
        ..color = const Color(0xFFFFFBF0)
        ..strokeWidth = (thick * 0.28).clamp(0.8, 2.0);
      canvas.drawLine(Offset(-halfT * 0.9, 0), Offset(halfT * 0.9, 0), jointPaint);

      // End caps
      final capPaint = Paint()
        ..color = color.withValues(alpha: 0.95)
        ..style = PaintingStyle.fill;
      canvas.drawOval(Rect.fromCenter(center: Offset(0, -halfL + halfT * 0.4), width: thick * 1.18, height: thick * 0.65), capPaint);
      canvas.drawOval(Rect.fromCenter(center: Offset(0, halfL - halfT * 0.4), width: thick * 1.18, height: thick * 0.65), capPaint);
      canvas.restore();
    }

    final t2 = w * 0.16;
    final t3 = w * 0.145;
    switch (rank) {
      case 2:
        stalk(w * 0.5, h * 0.31, h * 0.31, t2, _inkNavy);
        stalk(w * 0.5, h * 0.69, h * 0.31, t2, _inkJade);
        break;
      case 3:
        stalk(w * 0.5, h * 0.29, h * 0.29, t2, _inkNavy);
        stalk(w * 0.31, h * 0.69, h * 0.29, t2, _inkJade);
        stalk(w * 0.69, h * 0.69, h * 0.29, t2, _inkJade);
        break;
      case 4:
        stalk(w * 0.32, h * 0.30, h * 0.30, t2, _inkNavy);
        stalk(w * 0.68, h * 0.30, h * 0.30, t2, _inkJade);
        stalk(w * 0.32, h * 0.70, h * 0.30, t2, _inkJade);
        stalk(w * 0.68, h * 0.70, h * 0.30, t2, _inkNavy);
        break;
      case 5:
        stalk(w * 0.26, h * 0.29, h * 0.29, t3, _inkJade);
        stalk(w * 0.74, h * 0.29, h * 0.29, t3, _inkNavy);
        stalk(w * 0.50, h * 0.50, h * 0.29, t3, _inkCrimson);
        stalk(w * 0.26, h * 0.71, h * 0.29, t3, _inkNavy);
        stalk(w * 0.74, h * 0.71, h * 0.29, t3, _inkJade);
        break;
      case 6:
        for (final x in [0.25, 0.50, 0.75]) {
          stalk(w * x, h * 0.30, h * 0.29, t3, _inkJade);
          stalk(w * x, h * 0.70, h * 0.29, t3, _inkNavy);
        }
        break;
      case 7:
        stalk(w * 0.50, h * 0.21, h * 0.22, t3 * 0.92, _inkCrimson);
        for (final x in [0.25, 0.50, 0.75]) {
          stalk(w * x, h * 0.50, h * 0.23, t3 * 0.92, _inkJade);
          stalk(w * x, h * 0.79, h * 0.23, t3 * 0.92, _inkNavy);
        }
        break;
      case 8:
        // Classic M-shape / W-shape 青八条
        stalk(w * 0.22, h * 0.29, h * 0.28, t3 * 0.92, _inkJade);
        stalk(w * 0.78, h * 0.29, h * 0.28, t3 * 0.92, _inkJade);
        stalk(w * 0.39, h * 0.30, h * 0.26, t3 * 0.88, _inkJade, angle: -0.45);
        stalk(w * 0.61, h * 0.30, h * 0.26, t3 * 0.88, _inkJade, angle: 0.45);
        stalk(w * 0.22, h * 0.71, h * 0.28, t3 * 0.92, _inkNavy);
        stalk(w * 0.78, h * 0.71, h * 0.28, t3 * 0.92, _inkNavy);
        stalk(w * 0.39, h * 0.70, h * 0.26, t3 * 0.88, _inkNavy, angle: 0.45);
        stalk(w * 0.61, h * 0.70, h * 0.26, t3 * 0.88, _inkNavy, angle: -0.45);
        break;
      case 9:
        for (final y in [0.22, 0.50, 0.78]) {
          stalk(w * 0.24, h * y, h * 0.22, t3 * 0.9, _inkJade);
          stalk(w * 0.50, h * y, h * 0.22, t3 * 0.9, _inkCrimson);
          stalk(w * 0.76, h * y, h * 0.22, t3 * 0.9, _inkNavy);
        }
        break;
    }
  }

  /// Refined Traditional Chinese Mahjong Yaoji (一条 幺鸡神鸟) perched on bamboo branch
  void _paintYaoji(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // 1. Delicate bamboo perch twig at bottom
    final branchPaint = Paint()
      ..color = _inkJade
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.055).clamp(1.2, 2.8)
      ..strokeCap = StrokeCap.round;
    final branchPath = Path()
      ..moveTo(w * 0.14, h * 0.80)
      ..quadraticBezierTo(w * 0.48, h * 0.74, w * 0.86, h * 0.81);
    canvas.drawPath(branchPath, branchPaint);

    // Small twin bamboo leaves on left & right of branch
    final leafPaint = Paint()..color = _inkJade;
    final leftLeaf = Path()
      ..moveTo(w * 0.24, h * 0.78)
      ..quadraticBezierTo(w * 0.14, h * 0.70, w * 0.12, h * 0.62)
      ..quadraticBezierTo(w * 0.22, h * 0.66, w * 0.26, h * 0.77)
      ..close();
    canvas.drawPath(leftLeaf, leafPaint);
    final rightLeaf = Path()
      ..moveTo(w * 0.76, h * 0.79)
      ..quadraticBezierTo(w * 0.85, h * 0.72, w * 0.88, h * 0.64)
      ..quadraticBezierTo(w * 0.79, h * 0.68, w * 0.74, h * 0.78)
      ..close();
    canvas.drawPath(rightLeaf, leafPaint);

    // 2. Flowing layered peacock tail plumes (gold + crimson + jade)
    final tailJade = Path()
      ..moveTo(w * 0.54, h * 0.52)
      ..quadraticBezierTo(w * 0.78, h * 0.56, w * 0.82, h * 0.72)
      ..quadraticBezierTo(w * 0.64, h * 0.69, w * 0.48, h * 0.62)
      ..close();
    canvas.drawPath(tailJade, Paint()..color = _inkJade);

    final tailCrimson = Path()
      ..moveTo(w * 0.52, h * 0.55)
      ..quadraticBezierTo(w * 0.70, h * 0.65, w * 0.70, h * 0.76)
      ..quadraticBezierTo(w * 0.55, h * 0.71, w * 0.44, h * 0.63)
      ..close();
    canvas.drawPath(tailCrimson, Paint()..color = _inkCrimson);

    // Golden tail feather eye-spot
    canvas.drawCircle(Offset(w * 0.73, h * 0.65), w * 0.042, Paint()..color = const Color(0xFFFFD54F));
    canvas.drawCircle(Offset(w * 0.73, h * 0.65), w * 0.020, Paint()..color = _inkNavy);

    // 3. Slender legs clutching perch
    final legPaint = Paint()
      ..color = _inkGold
      ..strokeWidth = (w * 0.04).clamp(0.9, 1.8)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(w * 0.43, h * 0.64), Offset(w * 0.40, h * 0.76), legPaint);
    canvas.drawLine(Offset(w * 0.51, h * 0.64), Offset(w * 0.52, h * 0.76), legPaint);

    // 4. Graceful avian torso (crimson breast + jade back)
    final chestPath = Path()
      ..moveTo(w * 0.41, h * 0.32)
      ..quadraticBezierTo(w * 0.25, h * 0.45, w * 0.34, h * 0.61)
      ..quadraticBezierTo(w * 0.46, h * 0.67, w * 0.58, h * 0.58)
      ..quadraticBezierTo(w * 0.62, h * 0.42, w * 0.48, h * 0.33)
      ..close();
    canvas.drawPath(chestPath, Paint()..color = _inkCrimson);

    // Layered emerald & sapphire folded wing
    final wingPath = Path()
      ..moveTo(w * 0.46, h * 0.37)
      ..quadraticBezierTo(w * 0.67, h * 0.39, w * 0.66, h * 0.56)
      ..quadraticBezierTo(w * 0.50, h * 0.60, w * 0.39, h * 0.50)
      ..quadraticBezierTo(w * 0.38, h * 0.42, w * 0.46, h * 0.37)
      ..close();
    canvas.drawPath(wingPath, Paint()..color = _inkJade);

    final innerWing = Path()
      ..moveTo(w * 0.48, h * 0.42)
      ..quadraticBezierTo(w * 0.61, h * 0.44, w * 0.60, h * 0.53)
      ..quadraticBezierTo(w * 0.50, h * 0.55, w * 0.44, h * 0.48)
      ..close();
    canvas.drawPath(innerWing, Paint()..color = _inkNavy);

    // Subtle gold wing bar
    canvas.drawLine(
      Offset(w * 0.45, h * 0.46),
      Offset(w * 0.58, h * 0.50),
      Paint()
        ..color = const Color(0xFFFFD54F)
        ..strokeWidth = (w * 0.032).clamp(0.8, 1.6)
        ..strokeCap = StrokeCap.round,
    );

    // 5. Refined slender neck & head
    final headCenter = Offset(w * 0.42, h * 0.26);
    canvas.drawCircle(headCenter, w * 0.095, Paint()..color = _inkJade);

    // Delicate 3-plume crimson royal crest
    final crestPaint = Paint()
      ..color = _inkCrimson
      ..strokeWidth = (w * 0.038).clamp(0.9, 1.8)
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(w * 0.43, h * 0.19), Offset(w * 0.49, h * 0.12), crestPaint);
    canvas.drawLine(Offset(w * 0.46, h * 0.20), Offset(w * 0.55, h * 0.15), crestPaint);
    canvas.drawCircle(Offset(w * 0.49, h * 0.12), w * 0.025, Paint()..color = _inkCrimson);
    canvas.drawCircle(Offset(w * 0.55, h * 0.15), w * 0.022, Paint()..color = _inkCrimson);

    // Pointed golden beak & bright eye
    final beak = Path()
      ..moveTo(w * 0.34, h * 0.24)
      ..lineTo(w * 0.21, h * 0.275)
      ..lineTo(w * 0.34, h * 0.295)
      ..close();
    canvas.drawPath(beak, Paint()..color = _inkGold);
    canvas.drawCircle(Offset(w * 0.39, h * 0.25), w * 0.030, Paint()..color = Colors.white);
    canvas.drawCircle(Offset(w * 0.386, h * 0.25), w * 0.016, Paint()..color = const Color(0xFF111827));
  }

  /* ==================== 筒 (Dots / Circles) ==================== */
  void _paintTong(Canvas canvas, Size size, int rank) {
    final w = size.width;
    final h = size.height;

    if (rank == 1) {
      // Imperial Mandala Rosette (一筒)
      final c = Offset(w * 0.5, h * 0.5);
      final r = math.min(w, h) * 0.36;
      canvas.drawCircle(c, r, Paint()..color = _inkNavy);
      canvas.drawCircle(
        c,
        r * 0.86,
        Paint()
          ..color = const Color(0xFFFFFBF0)
          ..style = PaintingStyle.stroke
          ..strokeWidth = (r * 0.12).clamp(1.0, 2.6),
      );
      // 8 outer petals
      for (var i = 0; i < 8; i++) {
        final a = i * math.pi / 4;
        final px = c.dx + math.cos(a) * r * 0.62;
        final py = c.dy + math.sin(a) * r * 0.62;
        canvas.drawCircle(
          Offset(px, py),
          r * 0.16,
          Paint()..color = (i % 2 == 0) ? _inkJade : const Color(0xFFFFD54F),
        );
      }
      canvas.drawCircle(c, r * 0.42, Paint()..color = _inkCrimson);
      canvas.drawCircle(c, r * 0.22, Paint()..color = const Color(0xFFFFFBF0));
      canvas.drawCircle(c, r * 0.11, Paint()..color = _inkCrimson);
      return;
    }

    void dot(double cx, double cy, double r, Color color) {
      final c = Offset(cx, cy);
      canvas.drawCircle(c, r, Paint()..color = color);
      canvas.drawCircle(
        c,
        r * 0.66,
        Paint()
          ..color = const Color(0xFFFFFBF0)
          ..style = PaintingStyle.stroke
          ..strokeWidth = (r * 0.22).clamp(0.8, 2.2),
      );
      canvas.drawCircle(c, r * 0.24, Paint()..color = const Color(0xFFFFFBF0));
    }

    final rBig = math.min(w, h) * 0.19;
    final rMed = math.min(w, h) * 0.155;
    final rSm = math.min(w, h) * 0.135;

    switch (rank) {
      case 2:
        dot(w * 0.5, h * 0.30, rBig, _inkJade);
        dot(w * 0.5, h * 0.70, rBig, _inkNavy);
        break;
      case 3:
        dot(w * 0.28, h * 0.24, rMed, _inkNavy);
        dot(w * 0.50, h * 0.50, rMed, _inkCrimson);
        dot(w * 0.72, h * 0.76, rMed, _inkJade);
        break;
      case 4:
        dot(w * 0.31, h * 0.30, rMed, _inkNavy);
        dot(w * 0.69, h * 0.30, rMed, _inkJade);
        dot(w * 0.31, h * 0.70, rMed, _inkJade);
        dot(w * 0.69, h * 0.70, rMed, _inkNavy);
        break;
      case 5:
        dot(w * 0.28, h * 0.26, rSm, _inkNavy);
        dot(w * 0.72, h * 0.26, rSm, _inkJade);
        dot(w * 0.50, h * 0.50, rSm, _inkCrimson);
        dot(w * 0.28, h * 0.74, rSm, _inkJade);
        dot(w * 0.72, h * 0.74, rSm, _inkNavy);
        break;
      case 6:
        dot(w * 0.32, h * 0.22, rSm, _inkJade);
        dot(w * 0.68, h * 0.22, rSm, _inkJade);
        dot(w * 0.32, h * 0.56, rSm, _inkCrimson);
        dot(w * 0.68, h * 0.56, rSm, _inkCrimson);
        dot(w * 0.32, h * 0.80, rSm, _inkCrimson);
        dot(w * 0.68, h * 0.80, rSm, _inkCrimson);
        break;
      case 7:
        dot(w * 0.24, h * 0.18, rSm * 0.90, _inkJade);
        dot(w * 0.50, h * 0.26, rSm * 0.90, _inkJade);
        dot(w * 0.76, h * 0.34, rSm * 0.90, _inkJade);
        dot(w * 0.32, h * 0.59, rSm * 0.95, _inkCrimson);
        dot(w * 0.68, h * 0.59, rSm * 0.95, _inkCrimson);
        dot(w * 0.32, h * 0.82, rSm * 0.95, _inkCrimson);
        dot(w * 0.68, h * 0.82, rSm * 0.95, _inkCrimson);
        break;
      case 8:
        for (final y in [0.19, 0.40, 0.61, 0.82]) {
          dot(w * 0.32, h * y, rSm * 0.88, _inkNavy);
          dot(w * 0.68, h * y, rSm * 0.88, _inkNavy);
        }
        break;
      case 9:
        final colors = [_inkNavy, _inkCrimson, _inkJade];
        final ys = [0.22, 0.50, 0.78];
        for (var row = 0; row < 3; row++) {
          for (final x in [0.24, 0.50, 0.76]) {
            dot(w * x, h * ys[row], rSm * 0.88, colors[row]);
          }
        }
        break;
    }
  }

  /* ==================== 字牌 (Winds & Dragons) ==================== */
  void _paintHonor(Canvas canvas, Size size, int idx) {
    final w = size.width;
    final h = size.height;
    if (idx == 6) {
      // 白板 (Double-framed ornate sapphire border)
      final p1 = Paint()
        ..color = _inkNavy
        ..style = PaintingStyle.stroke
        ..strokeWidth = (w * 0.065).clamp(1.2, 2.8);
      final p2 = Paint()
        ..color = _inkNavy.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (w * 0.032).clamp(0.7, 1.4);
      final r1 = Rect.fromLTWH(w * 0.16, h * 0.14, w * 0.68, h * 0.72);
      final r2 = Rect.fromLTWH(w * 0.24, h * 0.21, w * 0.52, h * 0.58);
      canvas.drawRRect(RRect.fromRectAndRadius(r1, Radius.circular(w * 0.08)), p1);
      canvas.drawRRect(RRect.fromRectAndRadius(r2, Radius.circular(w * 0.04)), p2);
      return;
    }

    const chars = ['東', '南', '西', '北', '中', '發'];
    final colors = [_inkNavy, _inkNavy, _inkNavy, _inkNavy, _inkCrimson, _inkJade];
    _drawText(
      canvas,
      chars[idx],
      Offset(w * 0.5, h * 0.5),
      size.height * 0.56,
      colors[idx],
    );
  }

  /* ==================== 飛 (Imperial Wildcard) ==================== */
  void _paintWild(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Gold inner filigree frame
    final framePaint = Paint()
      ..color = const Color(0xFFB45309).withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (w * 0.045).clamp(0.8, 1.8);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.09, h * 0.07, w * 0.82, h * 0.86),
        Radius.circular(w * 0.09),
      ),
      framePaint,
    );

    // Auspicious 飛 calligraphy
    _drawText(
      canvas,
      '飛',
      Offset(w * 0.5, h * 0.44),
      h * 0.49,
      _inkCrimson,
    );

    // Crimson seal pill [万能] if tile is large enough
    if (w >= 26) {
      final pillRect = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(w * 0.5, h * 0.81), width: w * 0.66, height: h * 0.18),
        Radius.circular(h * 0.08),
      );
      canvas.drawRRect(pillRect, Paint()..color = const Color(0xFFB71C1C));
      _drawText(
        canvas,
        '万能',
        Offset(w * 0.5, h * 0.81),
        (h * 0.125).clamp(5.5, 10.0),
        const Color(0xFFFFF3B0),
        weight: FontWeight.w800,
      );
    }
  }

  /* ==================== 花牌 (Seasons & Botanicals) ==================== */
  void _paintFlower(Canvas canvas, Size size, int idx) {
    final w = size.width;
    final h = size.height;
    final isSeason = idx < 4;
    final primary = isSeason ? _inkCrimson : _inkJade;
    final badgeNum = '${(idx % 4) + 1}';

    // Clean corner numeral with proper breathing margin
    _drawText(
      canvas,
      badgeNum,
      Offset(w * 0.22, h * 0.19),
      (h * 0.17).clamp(6.0, 12.0),
      isSeason ? _inkCrimson : _inkNavy,
      weight: FontWeight.w800,
    );

    // Delicate 5-petal golden blossom flourish in top-right corner
    final bc = Offset(w * 0.77, h * 0.21);
    final pr = w * 0.048;
    final petalPaint = Paint()..color = const Color(0xFFD97706).withValues(alpha: 0.75);
    for (var i = 0; i < 5; i++) {
      final a = i * (2 * math.pi / 5) - math.pi / 2;
      canvas.drawCircle(Offset(bc.dx + math.cos(a) * pr * 1.1, bc.dy + math.sin(a) * pr * 1.1), pr * 0.72, petalPaint);
    }
    canvas.drawCircle(bc, pr * 0.48, Paint()..color = const Color(0xFFFFF8DC));

    // Centered flower/season calligraphy with generous clearance from top corner
    _drawText(
      canvas,
      kFlowerNames[idx],
      Offset(w * 0.50, h * 0.62),
      h * 0.42,
      primary,
    );
  }

  @override
  bool shouldRepaint(covariant _MahjongFacePainter oldDelegate) => oldDelegate.tile != tile;
}
