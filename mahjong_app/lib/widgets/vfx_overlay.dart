import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../controllers/game_controller.dart';
import '../theme/parlor_theme.dart';

/// Ink-Gold 60FPS Particle & Calligraphy Action VFX Overlay (v4.0.0 Native)
/// Plays dramatic shockwave ring, embossed serif calligraphy callout (吃/碰/杠/胡/自摸/四飞天胡),
/// and particle burst (gold sparks for Chi/Peng/Gang, tumbling gold coins & festive confetti for Hu/Zimo/Tianhu).
class VfxOverlay extends StatefulWidget {
  final VfxEvent? event;
  final void Function(int id)? onCompleted;

  const VfxOverlay({super.key, required this.event, this.onCompleted});

  @override
  State<VfxOverlay> createState() => _VfxOverlayState();
}

class _VfxOverlayState extends State<VfxOverlay> with SingleTickerProviderStateMixin {
  static final Expando<bool> _playedEvents = Expando<bool>('vfxPlayed');

  late final AnimationController _ctrl;
  VfxEvent? _current;
  List<_VfxParticle> _particles = const [];
  final _rnd = math.Random();

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 1450));
    _ctrl.addStatusListener((status) {
      if (status == AnimationStatus.completed && _current != null) {
        final finishedId = _current!.id;
        _current = null;
        if (mounted) setState(() {});
        widget.onCompleted?.call(finishedId);
      }
    });
    if (widget.event != null && _playedEvents[widget.event!] != true) {
      _play(widget.event!);
    }
  }

  @override
  void didUpdateWidget(covariant VfxOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    final ev = widget.event;
    if (ev == null) {
      if (_current != null) {
        _ctrl.stop();
        _current = null;
      }
      return;
    }
    if (ev != _current && _playedEvents[ev] != true) {
      _play(ev);
    }
  }

  void _play(VfxEvent ev) {
    _playedEvents[ev] = true;
    _current = ev;
    final isGrand = ev.kind == 'hu' || ev.kind == 'zimo' || ev.kind == 'tianhu';
    final count = isGrand ? 68 : 28;
    final palette = isGrand
        ? const [
            Color(0xFFFFD54F),
            Color(0xFFFFA000),
            Color(0xFFFF5252),
            Color(0xFFFFF59D),
            Color(0xFF34D399),
          ]
        : (ev.kind == 'gang'
            ? const [Color(0xFFC084FC), Color(0xFFFFD54F), Color(0xFF818CF8)]
            : (ev.kind == 'peng'
                ? const [Color(0xFFFFD54F), Color(0xFFFB923C), Color(0xFFFFF3B0)]
                : const [Color(0xFF38BDF8), Color(0xFF34D399), Color(0xFFFFE58F)]));

    _particles = List.generate(count, (i) {
      final angle = _rnd.nextDouble() * math.pi * 2;
      final speed = (isGrand ? 110.0 : 80.0) + _rnd.nextDouble() * (isGrand ? 220.0 : 120.0);
      return _VfxParticle(
        vx: math.cos(angle) * speed,
        vy: math.sin(angle) * speed - (isGrand ? 55.0 : 15.0),
        size: (isGrand ? 5.0 : 3.5) + _rnd.nextDouble() * (isGrand ? 7.0 : 4.0),
        color: palette[i % palette.length],
        isCoin: isGrand && i % 3 == 0,
        spin: (_rnd.nextDouble() - 0.5) * 10,
      );
    });

    _ctrl.duration = Duration(milliseconds: isGrand ? 1650 : 1150);
    _ctrl.forward(from: 0);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_current == null) return const SizedBox.shrink();
    final ev = _current!;
    final isGrand = ev.kind == 'hu' || ev.kind == 'zimo' || ev.kind == 'tianhu';
    final primaryColor = switch (ev.kind) {
      'tianhu' => const Color(0xFFFFD54F),
      'zimo' => const Color(0xFFFFE066),
      'hu' => const Color(0xFFFF7043),
      'gang' => const Color(0xFFD8B4FE),
      'peng' => const Color(0xFFFBBF24),
      'chi' => const Color(0xFF38BDF8),
      _ => const Color(0xFFE2E8F0),
    };

    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          final t = _ctrl.value;
          if (t >= 0.995 || t <= 0.001) return const SizedBox.shrink();

          // Quick pop-in, hold, crisp fade-out
          final scale = t < 0.16
              ? Curves.easeOutBack.transform(t / 0.16)
              : (t > 0.78 ? 1.0 + (t - 0.78) * 0.55 : 1.0);
          final opacity = t < 0.10
              ? (t / 0.10)
              : (t > 0.75 ? ((1.0 - t) / 0.25).clamp(0.0, 1.0) : 1.0);

          return Opacity(
            opacity: opacity,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // 60fps Shockwave + Particles Canvas
                Positioned.fill(
                  child: CustomPaint(
                    painter: _VfxParticlesPainter(
                      progress: t,
                      particles: _particles,
                      ringColor: primaryColor,
                      isGrand: isGrand,
                    ),
                  ),
                ),

                // Embossed Calligraphy Callout Banner
                Transform.scale(
                  scale: scale,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: EdgeInsets.symmetric(
                          horizontal: isGrand ? 34 : 26,
                          vertical: isGrand ? 10 : 6,
                        ),
                        decoration: BoxDecoration(
                          gradient: RadialGradient(
                            radius: 1.2,
                            colors: [
                              const Color(0xEE2B0B08),
                              const Color(0xCC0D0504),
                              Colors.transparent,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(32),
                        ),
                        child: Text(
                          ev.title,
                          style: parlorText(
                            size: isGrand ? 46 : 42,
                            weight: FontWeight.w900,
                            color: primaryColor,
                            letterSpacing: 3,
                            shadows: [
                              const Shadow(color: Color(0xFF3E0E06), offset: Offset(0, 4), blurRadius: 4),
                              Shadow(color: primaryColor.withValues(alpha: 0.85), blurRadius: 20),
                            ],
                          ),
                        ),
                      ),
                      if (ev.sub.isNotEmpty)
                        Container(
                          margin: const EdgeInsets.only(top: 4),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xDD991B1B), Color(0xDD78350F)],
                            ),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: const Color(0xFFFFE58F), width: 1.1),
                            boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 8)],
                          ),
                          child: Text(
                            ev.sub,
                            style: parlorText(
                              size: 13,
                              weight: FontWeight.w800,
                              color: const Color(0xFFFFF8DC),
                              letterSpacing: 1,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _VfxParticle {
  final double vx;
  final double vy;
  final double size;
  final Color color;
  final bool isCoin;
  final double spin;

  const _VfxParticle({
    required this.vx,
    required this.vy,
    required this.size,
    required this.color,
    required this.isCoin,
    required this.spin,
  });
}

class _VfxParticlesPainter extends CustomPainter {
  final double progress;
  final List<_VfxParticle> particles;
  final Color ringColor;
  final bool isGrand;

  const _VfxParticlesPainter({
    required this.progress,
    required this.particles,
    required this.ringColor,
    required this.isGrand,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    // Expanding gold shockwave ring
    if (progress < 0.65) {
      final rt = progress / 0.65;
      final radius = (isGrand ? 220.0 : 140.0) * Curves.easeOutCubic.transform(rt);
      final ringPaint = Paint()
        ..color = ringColor.withValues(alpha: (1.0 - rt) * 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = (1.0 - rt) * (isGrand ? 9.0 : 5.0);
      canvas.drawCircle(center, radius, ringPaint);
    }

    // Particles / tumbling gold coins
    final gravity = isGrand ? 280.0 : 140.0;
    final fade = (1.0 - progress).clamp(0.0, 1.0);
    for (final p in particles) {
      final x = center.dx + p.vx * progress;
      final y = center.dy + p.vy * progress + 0.5 * gravity * progress * progress;
      final paint = Paint()..color = p.color.withValues(alpha: fade);

      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.spin * progress);
      if (p.isCoin) {
        // Golden Tongbao coin with square hole
        final scaleX = math.cos(progress * 10 + p.spin).abs().clamp(0.25, 1.0);
        canvas.scale(scaleX, 1.0);
        canvas.drawCircle(Offset.zero, p.size, paint);
        canvas.drawRect(
          Rect.fromCenter(center: Offset.zero, width: p.size * 0.65, height: p.size * 0.65),
          Paint()..color = const Color(0xFF451A03).withValues(alpha: fade),
        );
      } else {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset.zero, width: p.size * 1.4, height: p.size * 0.7),
            const Radius.circular(2),
          ),
          paint,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _VfxParticlesPainter old) => old.progress != progress;
}
