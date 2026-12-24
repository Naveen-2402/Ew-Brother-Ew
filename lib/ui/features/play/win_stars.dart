import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The stars of a solved level: cut like gems, they fly in from outside the card one by one and
/// land in their slots with a ring and sparks. Slots not earned stay dark.
class WinStars extends StatefulWidget {
  const WinStars({super.key, required this.stars, required this.onLand});

  final int stars;

  /// Star 0, 1 or 2 has landed.
  final ValueChanged<int> onLand;

  @override
  State<WinStars> createState() => _WinStarsState();
}

class _WinStarsState extends State<WinStars> with SingleTickerProviderStateMixin {
  /// Seconds: when star i sets off is [_first] + i * [_gap]; the flight takes [_flight].
  static const _first = 0.15;
  static const _gap = 0.26;
  static const _flight = 0.42;
  static const _total = 1.9;

  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1900))
    ..addListener(_land);
  int _landed = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _landed = 3;
      _c.value = 1;
    } else if (!_c.isAnimating && _c.value == 0) {
      _c.forward();
    }
  }

  void _land() {
    while (_landed < widget.stars && _c.value * _total >= _first + _landed * _gap + _flight) {
      HapticFeedback.lightImpact();
      widget.onLand(_landed);
      _landed++;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: '${widget.stars} of 3 stars',
        child: CustomPaint(size: const Size(168, 56), painter: _StarsPainter(_c, widget.stars)),
      );
}

class _StarsPainter extends CustomPainter {
  _StarsPainter(this.c, this.stars) : super(repaint: c);

  final Animation<double> c;
  final int stars;

  static const _light = Offset(-0.55, -0.83);

  @override
  void paint(Canvas canvas, Size size) {
    final now = c.value * _WinStarsState._total;
    for (var i = 0; i < 3; i++) {
      final middle = i == 1;
      final at = Offset(size.width / 2 + (i - 1) * 54, middle ? 25 : 32);
      final r = middle ? 25.0 : 20.0;
      final tilt = (i - 1) * 0.16;
      _slot(canvas, at, r, tilt);
      if (i >= stars) continue;
      final t = (now - _WinStarsState._first - i * _WinStarsState._gap) / _WinStarsState._flight;
      if (t <= 0) continue;
      if (t < 1) {
        // In from high above, on a curve, spinning and shrinking to size.
        final from = at + Offset((i - 1) * 150.0 + (middle ? 40 : 0), -260);
        final k = Curves.easeInQuad.transform(t);
        Offset path(double k) => Offset.lerp(from, at, k)! + Offset(math.sin(k * math.pi) * (i == 0 ? -46 : 46), 0);
        for (var j = 1; j <= 6; j++) {
          final back = k - j * 0.05;
          if (back <= 0) break;
          canvas.drawCircle(
            path(back),
            r * 0.34 * (1 - j / 8),
            Paint()
              ..color = const Color(0xFFFFC65C).withValues(alpha: 0.34 * (1 - j / 7))
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
          );
        }
        _star(canvas, path(k), r * (2.3 - 1.3 * k), tilt + (1 - k) * 4.2);
        continue;
      }
      final after = (t - 1) * _WinStarsState._flight; // seconds since landing
      final bounce = 1 + 0.30 * math.exp(-after * 9) * math.cos(after * 26);
      if (after < 0.6) _burst(canvas, at, r, after / 0.6, i);
      canvas.drawCircle(
        at,
        r * 1.5,
        Paint()
          ..color = const Color(0xFFFFB547).withValues(alpha: 0.20 + 0.35 * math.exp(-after * 5))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
      );
      _star(canvas, at, r * bounce, tilt);
      // One glint crosses it later.
      final g = (after - 0.55 + i * 0.12) / 0.4;
      if (g > 0 && g < 1) {
        canvas.save();
        canvas.clipPath(_shape(at, r, tilt));
        final x = at.dx - r * 1.6 + g * r * 3.2;
        canvas.drawPath(
          Path()
            ..moveTo(x, at.dy - r)
            ..lineTo(x + r * 0.5, at.dy - r)
            ..lineTo(x - r * 0.3, at.dy + r)
            ..lineTo(x - r * 0.8, at.dy + r)
            ..close(),
          Paint()..color = const Color(0xA6FFFFFF),
        );
        canvas.restore();
      }
    }
  }

  static Offset _corner(Offset at, double r, double turn, int k) {
    final a = -math.pi / 2 + k * math.pi / 5 + turn;
    final d = k.isEven ? r : r * 0.50;
    return at + Offset(math.cos(a) * d, math.sin(a) * d);
  }

  static Path _shape(Offset at, double r, double turn) =>
      Path()..addPolygon([for (var k = 0; k < 10; k++) _corner(at, r, turn, k)], true);

  void _slot(Canvas canvas, Offset at, double r, double turn) {
    final p = _shape(at, r * 0.94, turn);
    canvas.drawPath(p, Paint()..color = const Color(0x59000000));
    canvas.drawPath(
      p,
      Paint()
        ..color = const Color(0x40A99DB5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..strokeJoin = StrokeJoin.round,
    );
  }

  /// Ten facets, each lit by how much it faces the light.
  void _star(Canvas canvas, Offset at, double r, double turn) {
    canvas.drawPath(
      _shape(at, r, turn),
      Paint()
        ..color = const Color(0xFF8A4B0C)
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.16
        ..strokeJoin = StrokeJoin.round,
    );
    for (var k = 0; k < 10; k++) {
      final a = _corner(at, r, turn, k);
      final b = _corner(at, r, turn, (k + 1) % 10);
      final edge = b - a;
      var n = Offset(edge.dy, -edge.dx) / edge.distance;
      if ((a - at).dx * n.dx + (a - at).dy * n.dy < 0) n = -n;
      final lit = (n.dx * _light.dx + n.dy * _light.dy + 1) / 2;
      final color = lit < 0.5
          ? Color.lerp(const Color(0xFFB5630F), const Color(0xFFF5A52B), lit * 2)!
          : Color.lerp(const Color(0xFFF5A52B), const Color(0xFFFFF0B8), lit * 2 - 1)!;
      canvas.drawPath(Path()..addPolygon([at, a, b], true), Paint()..color = color);
    }
  }

  void _burst(Canvas canvas, Offset at, double r, double t, int seed) {
    final out = Curves.easeOutCubic.transform(t);
    canvas.drawCircle(
      at,
      r * (0.9 + 1.2 * out),
      Paint()
        ..color = const Color(0xFFFFE2A0).withValues(alpha: 0.7 * (1 - t))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 * (1 - t) + 0.4,
    );
    for (var j = 0; j < 9; j++) {
      final a = j * math.pi * 2 / 9 + seed * 0.7;
      final far = r * (1 + (1.1 + 0.5 * math.sin(j * 12.9 + seed)) * out);
      canvas.drawCircle(
        at + Offset(math.cos(a) * far, math.sin(a) * far + 14 * t * t),
        2.4 * (1 - t) + 0.3,
        Paint()..color = (j.isEven ? const Color(0xFFFFF0B8) : const Color(0xFFFFB547)).withValues(alpha: 1 - t),
      );
    }
  }

  @override
  bool shouldRepaint(_StarsPainter old) => old.stars != stars;
}
