import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../domain/puzzles/level_rng.dart';
import '../scene_tools.dart';

Paint _fill(Color c) => Paint()..color = c;

/// A sweet jar from the shop next to the library, one per treat: [fill] (0 to 1) is how much of
/// its price is saved. The sweets come from the treat's [id]: gems, laddus, murukku, peanut
/// candy or wrapped toffees.
class JarPainter extends CustomPainter {
  const JarPainter({required this.id, required this.fill});

  final int id;
  final double fill;

  static const _lids = [Color(0xFFC2362F), Color(0xFF2C6E9B), Color(0xFFD9A02B), Color(0xFF3E8E3A), Color(0xFF7A3E8E)];
  static const _gems = [Color(0xFFE8453C), Color(0xFFF5A623), Color(0xFF3FA34D), Color(0xFFF06AA0), Color(0xFF4A90D9)];
  static const _wrappers = [Color(0xFFC2446F), Color(0xFF2E78C2), Color(0xFF3E8E3A), Color(0xFFE07A1F)];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final neck = h * 0.16;
    final glass = Path()
      ..moveTo(w * 0.16, neck)
      ..cubicTo(-w * 0.03, neck + h * 0.08, 0, h * 0.34, 0, h * 0.42)
      ..lineTo(0, h * 0.9)
      ..quadraticBezierTo(0, h, w * 0.12, h)
      ..lineTo(w * 0.88, h)
      ..quadraticBezierTo(w, h, w, h * 0.9)
      ..lineTo(w, h * 0.42)
      ..cubicTo(w, h * 0.34, w * 1.03, neck + h * 0.08, w * 0.84, neck)
      ..close();
    canvas.drawOval(
      Rect.fromCenter(center: Offset(w / 2 + 4, h), width: w * 1.12, height: h * 0.09),
      _fill(const Color(0x59000000)),
    );
    Paint across(List<Color> c, List<double> stops) =>
        Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(w, 0), c, stops);
    final all = Offset.zero & size;

    canvas.save();
    canvas.clipPath(glass);
    canvas.drawRect(all, across(const [Color(0x57BEE1E1), Color(0x1FAAD2D7), Color(0x4DBEE1E1)], const [0, 0.5, 1]));
    _sweets(canvas, size);
    canvas.drawRect(
      all,
      across(
        const [Color(0x73140A1E), Color(0x05140A1E), Color(0x0D140A1E), Color(0x80140A1E)],
        const [0, 0.16, 0.84, 1],
      ),
    );
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.12, h * 0.38)
        ..quadraticBezierTo(w * 0.10, h * 0.30, w * 0.20, h * 0.24)
        ..lineTo(w * 0.26, h * 0.24)
        ..quadraticBezierTo(w * 0.17, h * 0.34, w * 0.18, h * 0.84)
        ..lineTo(w * 0.12, h * 0.87)
        ..close(),
      _fill(const Color(0x57FFFFFF)),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.86, h * 0.42, w * 0.035, h * 0.36), const Radius.circular(3)),
      _fill(const Color(0x2EFFFFFF)),
    );
    canvas.restore();
    canvas.drawPath(
      glass,
      Paint()
        ..color = const Color(0x8CE1F5F5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3,
    );

    final lid = _lids[(id * 3 + 1) % _lids.length];
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.1, 0, w * 0.8, neck), const Radius.circular(4)),
      across([shade(lid, -0.4), shade(lid, 0.35), lid, shade(lid, -0.5)], const [0.1, 0.34, 0.5, 0.9]),
    );
    for (var i = 1; i < 14; i++) {
      canvas.drawRect(Rect.fromLTWH(w * (0.1 + 0.8 * i / 14), 3, 0.9, neck - 4), _fill(const Color(0x29000000)));
    }
  }

  void _sweets(Canvas canvas, Size size) {
    if (fill <= 0) return;
    final h = size.height;
    final r = h * 0.085;
    final top = h - h * 0.78 * fill;
    final rng = LevelRng(83, id);
    var row = 0;
    for (var y = h - r * 0.95; y > top + r * 0.3; y -= r * 1.62) {
      for (var x = r * (row.isOdd ? 1.75 : 0.95); x < size.width - r * 0.4; x += r * 1.82) {
        canvas.save();
        canvas.translate(x + (rng.nextDouble() - 0.5) * r * 0.35, y + (rng.nextDouble() - 0.5) * r * 0.35);
        _sweet(canvas, r, rng);
        canvas.restore();
      }
      row++;
    }
  }

  static void _ball(Canvas canvas, double r, Color c) => canvas.drawCircle(
        Offset.zero,
        r,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset(-r * 0.35, -r * 0.4),
            r * 1.5,
            [shade(c, 0.6), c, shade(c, -0.55)],
            const [0, 0.4, 1],
          ),
      );

  void _sweet(Canvas canvas, double r, LevelRng rng) {
    final turn = rng.nextDouble() * 2 * math.pi;
    double off(double span) => (rng.nextDouble() - 0.5) * r * span;
    switch (id % 5) {
      case 0:
        _ball(canvas, r, _gems[rng.nextInt(_gems.length)]);
      case 1: // laddu
        _ball(canvas, r, const Color(0xFFE09A2B));
        for (var i = 0; i < 9; i++) {
          canvas.drawCircle(
            Offset(off(1.4), off(1.4)),
            r * 0.13,
            _fill(i.isOdd ? const Color(0xFFB96A14) : const Color(0xFFF7C55A)),
          );
        }
      case 2: // murukku
        canvas.rotate(turn);
        final coil = Path()..moveTo(r * 0.12, 0);
        for (var i = 1; i <= 40; i++) {
          final p = Offset.fromDirection(i / 40 * 14, r * (0.12 + 0.8 * i / 40));
          coil.lineTo(p.dx, p.dy);
        }
        for (final (w, c) in const [(0.36, Color(0xFF7A4312)), (0.24, Color(0xFFD9963E)), (0.08, Color(0xFFF6CE86))]) {
          canvas.drawPath(
            coil,
            Paint()
              ..color = c
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round
              ..strokeWidth = r * w,
          );
        }
      case 3: // peanut candy
        canvas.rotate(turn);
        final s = r * 0.92;
        RRect block(double h) =>
            RRect.fromRectAndRadius(Rect.fromLTWH(-s, -s * 0.85, 2 * s, h * s), const Radius.circular(2));
        canvas.drawRRect(block(1.75), _fill(const Color(0xFF6E3B12)));
        canvas.drawRRect(block(1.55), _fill(const Color(0xFFA8652A)));
        for (var i = 0; i < 9; i++) {
          canvas.drawOval(
            Rect.fromCenter(center: Offset(off(1.4), off(1) - 1), width: s * 0.48, height: s * 0.34),
            _fill(i.isOdd ? const Color(0xFFDDB06B) : const Color(0xFFEFD3A0)),
          );
        }
      default: // wrapped toffee
        canvas.rotate(turn);
        final c = _wrappers[rng.nextInt(_wrappers.length)];
        for (final s in const [-1.0, 1.0]) {
          canvas.drawPath(
            Path()
              ..addPolygon([
                Offset(s * r * 0.55, 0),
                Offset(s * r * 1.25, -r * 0.5),
                Offset(s * r * 1.1, 0),
                Offset(s * r * 1.25, r * 0.5),
              ], true),
            _fill(shade(c, 0.25)),
          );
        }
        canvas.scale(1, 0.72);
        _ball(canvas, r, c);
        canvas.drawRect(Rect.fromLTWH(-r * 0.12, -r * 0.95, r * 0.24, r * 1.9), _fill(const Color(0x80FFFFFF)));
    }
  }

  @override
  bool shouldRepaint(JarPainter old) => old.id != id || old.fill != fill;
}

/// The shop's striped awning, its shadow falling on the wall below.
class AwningPainter extends CustomPainter {
  const AwningPainter();

  static const shadow = 26.0;

  @override
  void paint(Canvas canvas, Size size) {
    final n = (size.width / 36).round() | 1; // odd: red at both ends
    final s = size.width / n;
    final h = size.height - shadow;
    canvas.drawRect(
      Rect.fromLTRB(0, h - s / 2, size.width, size.height),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, h - s / 2),
          Offset(0, size.height),
          const [Color(0x8C000000), Color(0x00000000)],
        ),
    );
    for (var i = 0; i < n; i++) {
      final c = i.isOdd ? const Color(0xFFF0E4C8) : const Color(0xFFB8322C);
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(i * s, 0, s, h),
          bottomLeft: Radius.circular(s / 2),
          bottomRight: Radius.circular(s / 2),
        ),
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(0, h),
            [shade(c, -0.45), c, shade(c, -0.12)],
            const [0, 0.75, 1],
          ),
      );
    }
  }

  @override
  bool shouldRepaint(AwningPainter old) => false;
}
