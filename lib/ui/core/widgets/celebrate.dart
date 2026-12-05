import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../app_controller.dart';

/// Small moments on a tick: a pop with a ripple (off with the Celebrations switch), a check that
/// draws itself and a number that rolls. All of them are still when the phone has animations
/// turned off.

/// Whether ticks may pop and bursts may play here.
bool celebrationsOn(BuildContext context) =>
    context.select<AppController, bool>((a) => a.settings.celebrations) && !MediaQuery.disableAnimationsOf(context);

/// Two firm taps: day complete and milestones.
void doubleHaptic() {
  HapticFeedback.mediumImpact();
  Future<void>.delayed(const Duration(milliseconds: 140), HapticFeedback.mediumImpact);
}

/// Pops [child] when [level] goes up (a tick, or one more on a count habit). Becoming [done]
/// pops bigger and sends a ripple out ([radius]: the child's corner radius). Going down is quiet.
class TickPop extends StatefulWidget {
  const TickPop({super.key, required this.level, required this.done, required this.child, this.radius = 14});

  final int level;
  final bool done;
  final double radius;
  final Widget child;

  @override
  State<TickPop> createState() => _TickPopState();
}

class _TickPopState extends State<TickPop> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  bool _big = false;
  bool _on = false; // celebrationsOn, as of the last build

  static final _scale = TweenSequence<double>([
    TweenSequenceItem(tween: Tween<double>(begin: 0, end: 1).chain(CurveTween(curve: Curves.easeOut)), weight: 30),
    TweenSequenceItem(tween: Tween<double>(begin: 1, end: 0).chain(CurveTween(curve: Curves.elasticOut)), weight: 70),
  ]);

  @override
  void didUpdateWidget(TickPop old) {
    super.didUpdateWidget(old);
    if (widget.level > old.level && _on) {
      _big = widget.done && !old.done;
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _on = celebrationsOn(context);
    final ring = Theme.of(context).colorScheme.primary;
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final t = _c.value;
        final pop = _c.isAnimating ? _scale.transform(t) : 0.0;
        return Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            if (_big && _c.isAnimating)
              Positioned.fill(
                child: IgnorePointer(
                  child: Transform.scale(
                    scale: 1 + 0.55 * Curves.easeOut.transform(t),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(widget.radius),
                        border: Border.all(color: ring.withValues(alpha: 0.5 * (1 - t)), width: 2),
                      ),
                    ),
                  ),
                ),
              ),
            Transform.scale(scale: 1 + (_big ? 0.16 : 0.07) * pop, child: child),
          ],
        );
      },
    );
  }
}

/// A check mark that draws itself in when it appears (shown in place of an icon once done).
class DrawnCheck extends StatelessWidget {
  const DrawnCheck({super.key, required this.color, this.size = 22});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: still ? Duration.zero : const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      builder: (_, v, _) => CustomPaint(size: Size.square(size), painter: _CheckPainter(v, color)),
    );
  }
}

class _CheckPainter extends CustomPainter {
  _CheckPainter(this.progress, this.color);

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final s = size.shortestSide;
    final path = Path()
      ..moveTo(s * 0.2, s * 0.53)
      ..lineTo(s * 0.42, s * 0.74)
      ..lineTo(s * 0.8, s * 0.3);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = s * 0.12
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final metric = path.computeMetrics().first;
    canvas.drawPath(metric.extractPath(0, metric.length * progress), paint);
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.progress != progress || old.color != color;
}

/// [value] that rolls up into place when it grows and drops quietly when it shrinks.
class RollingNumber extends StatefulWidget {
  const RollingNumber({super.key, required this.value, required this.style});

  final int value;
  final TextStyle? style;

  @override
  State<RollingNumber> createState() => _RollingNumberState();
}

class _RollingNumberState extends State<RollingNumber> {
  int _dir = 1;

  @override
  void didUpdateWidget(RollingNumber old) {
    super.didUpdateWidget(old);
    if (widget.value != old.value) _dir = widget.value > old.value ? 1 : -1;
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return ClipRect(
      child: AnimatedSwitcher(
        duration: still ? Duration.zero : const Duration(milliseconds: 320),
        switchInCurve: Curves.easeOutBack,
        switchOutCurve: Curves.easeIn,
        transitionBuilder: (child, a) {
          // The new number comes in from below when growing; the old one leaves the other way
          // (the outgoing animation runs in reverse).
          final incoming = child.key == ValueKey(widget.value);
          final from = Offset(0, incoming ? 0.7 * _dir : -0.7 * _dir);
          return SlideTransition(
            position: Tween(begin: from, end: Offset.zero).animate(a),
            child: FadeTransition(opacity: a, child: child),
          );
        },
        child: Text('${widget.value}', key: ValueKey(widget.value), style: widget.style),
      ),
    );
  }
}

/// Confetti-like pieces flying out from the upper middle of the box and falling, once.
class BurstPainter extends CustomPainter {
  BurstPainter({required this.t, required this.colors});

  final double t;
  final List<Color> colors;

  /// Angle, speed, spin and shape of each piece: the same every frame (seeded), so they fly
  /// instead of flicker.
  static final List<(double, double, double, int)> _pieces = () {
    final r = math.Random(7);
    return [
      for (var i = 0; i < 28; i++)
        (r.nextDouble() * math.pi * 2, 0.45 + r.nextDouble() * 0.55, (r.nextDouble() - 0.5) * 8, r.nextInt(3)),
    ];
  }();

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0 || t >= 1) return;
    final o = Offset(size.width * 0.5, size.height * 0.35);
    final reach = size.shortestSide * 0.42;
    final fade = t < 0.7 ? 1.0 : (1 - t) / 0.3;
    for (var i = 0; i < _pieces.length; i++) {
      final (angle, speed, spin, shape) = _pieces[i];
      final d = reach * speed * Curves.easeOutCubic.transform(t);
      final p = o + Offset(math.cos(angle) * d, math.sin(angle) * d + 120 * t * t); // a little gravity
      final paint = Paint()..color = colors[i % colors.length].withValues(alpha: fade);
      canvas.save();
      canvas.translate(p.dx, p.dy);
      canvas.rotate(spin * t);
      switch (shape) {
        case 0:
          canvas.drawCircle(Offset.zero, 4, paint);
        case 1:
          canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(-5, -2.5, 10, 5), const Radius.circular(2)), paint);
        default:
          canvas.drawPath(
            Path()
              ..moveTo(0, -5)
              ..lineTo(4.5, 4)
              ..lineTo(-4.5, 4)
              ..close(),
            paint,
          );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(BurstPainter old) => old.t != t;
}
