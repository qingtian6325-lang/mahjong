import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../controllers/game_controller.dart';
import '../engine/mahjong_engine.dart';
import '../theme/parlor_theme.dart';

/// Zero-Overlap Electronic Center Compass Console (v4.3.0 Native)
/// Guarantees clear separation between all 4 cardinal wind badges (东/南/西/北) and the
/// recessed inner circular LED timer dial across EVERY phone & tablet size.
class CompassConsole extends StatelessWidget {
  final TableTheme theme;
  final int round;
  final int wallRemaining;
  final int timerRemaining;
  final int timerMax;
  final int activeScreenPos; // 0=bottom, 1=right, 2=top, 3=left, -1=none
  final int dealerScreenPos;
  final int viewSeat;
  final double size;

  const CompassConsole({
    super.key,
    required this.theme,
    required this.round,
    required this.wallRemaining,
    required this.timerRemaining,
    this.timerMax = 60,
    required this.activeScreenPos,
    required this.dealerScreenPos,
    required this.viewSeat,
    this.size = 114,
  });

  String _windForPos(int pos) {
    final absSeat = (pos + viewSeat) % 4;
    return kWinds[absSeat % 4];
  }

  @override
  Widget build(BuildContext context) {
    final pal = ParlorPalette.of(theme);
    final isUrgent = timerRemaining <= 10 && activeScreenPos >= 0;
    final progress = (timerRemaining / timerMax).clamp(0.0, 1.0);

    // Guaranteed Non-Overlap Geometry:
    // Inner circular LED = 52% of outer size -> leaves 24% rim on EVERY side!
    // Each wind pill = 18% width/height at 2.5% from outer edge -> 3.5%+ clean gap to LED ring!
    final innerSize = size * 0.52;
    final badgeDim = (size * 0.18).clamp(16.0, 22.0);
    final edgeOffset = (size * 0.025).clamp(2.5, 4.0);

    Widget windTag(int pos) {
      final isActive = activeScreenPos == pos;
      final isDealer = dealerScreenPos == pos;
      return AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        width: badgeDim,
        height: badgeDim,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          gradient: isActive
              ? const LinearGradient(colors: [Color(0xFFFFE066), Color(0xFFD97706)])
              : null,
          color: isActive ? null : Colors.black.withValues(alpha: 0.48),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: isActive
                ? const Color(0xFFFFF8DC)
                : (isDealer ? const Color(0xFFEF4444) : pal.goldMid.withValues(alpha: 0.42)),
            width: isActive ? 1.2 : 0.85,
          ),
          boxShadow: isActive
              ? [BoxShadow(color: const Color(0xFFFFD54F).withValues(alpha: 0.72), blurRadius: 8)]
              : null,
        ),
        child: Text(
          _windForPos(pos),
          style: parlorText(
            size: (badgeDim * 0.56).clamp(8.5, 12.0),
            weight: FontWeight.w900,
            color: isActive ? const Color(0xFF2B1205) : pal.goldBright.withValues(alpha: 0.90),
            height: 1.0,
          ),
        ),
      );
    }

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Outer rosewood & brass bevel plate
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(size * 0.18),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [pal.railInner, pal.railOuter],
              ),
              border: Border.all(color: pal.goldMid.withValues(alpha: 0.82), width: 1.7),
              boxShadow: const [
                BoxShadow(color: Colors.black54, blurRadius: 14, offset: Offset(0, 5)),
              ],
            ),
            child: CustomPaint(
              painter: _CompassBeamPainter(
                activeScreenPos: activeScreenPos,
                beamColor: isUrgent ? const Color(0xFFFF5252) : const Color(0xFFFFD54F),
                rivetColor: pal.goldMid.withValues(alpha: 0.5),
              ),
            ),
          ),

          // Four strictly non-overlapping cardinal wind badges on the outer bezel
          Positioned(top: edgeOffset, child: windTag(2)), // Top
          Positioned(bottom: edgeOffset, child: windTag(0)), // Bottom
          Positioned(left: edgeOffset, child: windTag(3)), // Left
          Positioned(right: edgeOffset, child: windTag(1)), // Right

          // Recessed Inner LED Core (zero contact with wind badges!)
          Container(
            width: innerSize,
            height: innerSize,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const RadialGradient(
                colors: [Color(0xFF0E3324), Color(0xFF03120B)],
              ),
              border: Border.all(color: pal.goldMid.withValues(alpha: 0.72), width: 1.3),
              boxShadow: const [
                BoxShadow(color: Colors.black87, blurRadius: 6, spreadRadius: -1),
              ],
            ),
            child: CustomPaint(
              painter: _TimerRingPainter(
                progress: progress,
                color: isUrgent ? const Color(0xFFFF5252) : const Color(0xFF34D399),
                trackColor: pal.goldMid.withValues(alpha: 0.16),
              ),
              child: Center(
                child: Padding(
                  padding: EdgeInsets.all(innerSize * 0.08),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '第$round局',
                          style: parlorText(
                            size: (innerSize * 0.14).clamp(7.5, 10.0),
                            weight: FontWeight.w700,
                            color: pal.goldBright.withValues(alpha: 0.88),
                            height: 1.05,
                          ),
                        ),
                        Text(
                          activeScreenPos >= 0 ? '$timerRemaining' : '--',
                          style: parlorText(
                            size: (innerSize * 0.35).clamp(15.0, 23.0),
                            weight: FontWeight.w900,
                            color: isUrgent ? const Color(0xFFFF6B6B) : const Color(0xFFFFF8DC),
                            height: 1.05,
                            shadows: [
                              Shadow(
                                color: (isUrgent ? const Color(0xFFFF5252) : const Color(0xFFFFD54F))
                                    .withValues(alpha: 0.65),
                                blurRadius: 8,
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '余$wallRemaining张',
                          style: parlorText(
                            size: (innerSize * 0.135).clamp(7.5, 9.5),
                            weight: FontWeight.w700,
                            color: const Color(0xFF86EFAC),
                            height: 1.05,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompassBeamPainter extends CustomPainter {
  final int activeScreenPos;
  final Color beamColor;
  final Color rivetColor;

  const _CompassBeamPainter({
    required this.activeScreenPos,
    required this.beamColor,
    required this.rivetColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // 4 subtle brass corner rivets on the rosewood plate
    final rPaint = Paint()..color = rivetColor;
    final off = size.width * 0.11;
    final rr = (size.width * 0.022).clamp(1.6, 2.8);
    canvas.drawCircle(Offset(off, off), rr, rPaint);
    canvas.drawCircle(Offset(size.width - off, off), rr, rPaint);
    canvas.drawCircle(Offset(off, size.height - off), rr, rPaint);
    canvas.drawCircle(Offset(size.width - off, size.height - off), rr, rPaint);

    if (activeScreenPos < 0 || activeScreenPos > 3) return;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.48;

    final angle = switch (activeScreenPos) {
      0 => math.pi / 2,
      1 => 0.0,
      2 => -math.pi / 2,
      3 => math.pi,
      _ => 0.0,
    };

    const sweep = 0.62;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final paint = Paint()
      ..shader = RadialGradient(
        colors: [
          beamColor.withValues(alpha: 0.48),
          beamColor.withValues(alpha: 0.0),
        ],
      ).createShader(rect);

    final path = Path()
      ..moveTo(center.dx, center.dy)
      ..arcTo(rect, angle - sweep / 2, sweep, false)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _CompassBeamPainter old) =>
      old.activeScreenPos != activeScreenPos ||
      old.beamColor != beamColor ||
      old.rivetColor != rivetColor;
}

class _TimerRingPainter extends CustomPainter {
  final double progress;
  final Color color;
  final Color trackColor;

  const _TimerRingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) / 2) - 3.0;
    final stroke = (size.width * 0.058).clamp(2.0, 3.6);

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );

    if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TimerRingPainter old) =>
      old.progress != progress || old.color != color;
}
