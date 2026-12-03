import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../controllers/game_controller.dart';
import '../engine/mahjong_engine.dart';
import '../theme/parlor_theme.dart';

/// Zero-Overlap Electronic Center Compass Console (v4.0.0 Native)
/// Outer rosewood-gold bezel holds the 4 seat wind markers + animated directional turn beam;
/// recessed inner circular dark-jade LED displays round, countdown progress ring, and remaining wall tiles.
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
    final innerSize = size * 0.62;

    Widget windTag(int pos) {
      final isActive = activeScreenPos == pos;
      final isDealer = dealerScreenPos == pos;
      return AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        padding: EdgeInsets.symmetric(horizontal: size * 0.055, vertical: size * 0.015),
        decoration: BoxDecoration(
          gradient: isActive
              ? const LinearGradient(colors: [Color(0xFFFFD54F), Color(0xFFD97706)])
              : null,
          color: isActive ? null : Colors.black.withValues(alpha: 0.42),
          borderRadius: BorderRadius.circular(5),
          border: Border.all(
            color: isActive
                ? const Color(0xFFFFF8DC)
                : (isDealer ? const Color(0xFFE53935) : pal.goldMid.withValues(alpha: 0.35)),
            width: isActive ? 1.2 : 0.8,
          ),
          boxShadow: isActive
              ? [BoxShadow(color: const Color(0xFFFFD54F).withValues(alpha: 0.7), blurRadius: 8)]
              : null,
        ),
        child: Text(
          _windForPos(pos),
          style: parlorText(
            size: (size * 0.10).clamp(9.0, 13.0),
            weight: FontWeight.w900,
            color: isActive ? const Color(0xFF2B1205) : pal.goldBright.withValues(alpha: 0.85),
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
              border: Border.all(color: pal.goldMid.withValues(alpha: 0.78), width: 1.8),
              boxShadow: const [
                BoxShadow(color: Colors.black54, blurRadius: 12, offset: Offset(0, 4)),
              ],
            ),
            child: CustomPaint(
              painter: _CompassBeamPainter(
                activeScreenPos: activeScreenPos,
                beamColor: isUrgent ? const Color(0xFFFF5252) : const Color(0xFFFFD54F),
              ),
            ),
          ),

          // Four non-overlapping cardinal wind badges on the outer rim
          Positioned(top: size * 0.035, child: windTag(2)), // Top
          Positioned(bottom: size * 0.035, child: windTag(0)), // Bottom
          Positioned(left: size * 0.035, child: windTag(3)), // Left
          Positioned(right: size * 0.035, child: windTag(1)), // Right

          // Recessed Inner LED Core
          Container(
            width: innerSize,
            height: innerSize,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const RadialGradient(
                colors: [Color(0xFF0E3022), Color(0xFF04140D)],
              ),
              border: Border.all(color: pal.goldMid.withValues(alpha: 0.65), width: 1.4),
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
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '第$round局',
                      style: parlorText(
                        size: (size * 0.088).clamp(8.0, 11.0),
                        weight: FontWeight.w700,
                        color: pal.goldBright.withValues(alpha: 0.85),
                      ),
                    ),
                    Text(
                      activeScreenPos >= 0 ? '$timerRemaining' : '--',
                      style: parlorText(
                        size: (size * 0.21).clamp(16.0, 26.0),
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
                        size: (size * 0.085).clamp(8.0, 10.5),
                        weight: FontWeight.w700,
                        color: const Color(0xFF86EFAC),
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
  }
}

class _CompassBeamPainter extends CustomPainter {
  final int activeScreenPos;
  final Color beamColor;

  const _CompassBeamPainter({
    required this.activeScreenPos,
    required this.beamColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (activeScreenPos < 0 || activeScreenPos > 3) return;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.48;

    // 0=bottom (pi/2), 1=right (0), 2=top (-pi/2), 3=left (pi)
    final angle = switch (activeScreenPos) {
      0 => math.pi / 2,
      1 => 0.0,
      2 => -math.pi / 2,
      3 => math.pi,
      _ => 0.0,
    };

    final sweep = 0.68;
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
      old.activeScreenPos != activeScreenPos || old.beamColor != beamColor;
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
    final radius = (math.min(size.width, size.height) / 2) - 3.5;
    final stroke = (size.width * 0.055).clamp(2.2, 4.0);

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
