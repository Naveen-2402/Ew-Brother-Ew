import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../play/game_scene.dart';
import 'sky_scene.dart';

/// The lower half of Today under the lake: the water, its floor, the bubbles in front of the tasks,
/// a jellyfish for each habit and the bell of the alerts.

/// The surface of the water, px below the top of the picture.
const waterTop = 14.0;

/// From the surface to the floor, with beams of light (shaders/deep_water.frag).
class WaterPainter extends CustomPainter {
  WaterPainter({required this.shader, required this.time, required this.foot, required Listenable repaint}) : super(repaint: repaint);

  final ui.FragmentShader? shader;
  final double Function() time;

  /// What the bar at the bottom covers.
  final double foot;

  @override
  void paint(Canvas canvas, Size size) {
    final s = shader;
    final floor = size.height - foot;
    if (s == null) {
      canvas.drawRect(
        Rect.fromLTRB(0, waterTop, size.width, size.height),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, waterTop),
            Offset(0, floor),
            const [Color(0xFF266B8F), Color(0xFF133C6B), Color(0xFF0B1F4A), Color(0xFF0E1433)],
            const [0, 0.22, 0.62, 1],
          ),
      );
      return;
    }
    // The order of the uniforms in the shader file.
    s
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, time() % 1000 + 20)
      ..setFloat(3, waterTop)
      ..setFloat(4, floor)
      ..setFloat(5, SkyLight.now().day);
    canvas.drawRect(Offset.zero & size, Paint()..shader = s);
  }

  @override
  bool shouldRepaint(WaterPainter old) => old.shader != shader || old.foot != foot;
}

/// Weeds that sway at both edges, small things in the water and a few fish.
class LakeLifePainter extends CustomPainter {
  LakeLifePainter({required this.time, required this.foot, required Listenable repaint}) : super(repaint: repaint);

  final double Function() time;
  final double foot;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final now = time() % 1000;
    final ground = size.height - foot;
    final deep = ground - waterTop - 40;
    if (deep <= 0) return;
    final dot = Paint();
    for (var i = 0; i < 60; i++) {
      // Rises slowly and starts again from the floor.
      final t = (scatter(i, 2) + now * 0.004 * (0.5 + scatter(i, 5))) % 1;
      dot.color = const Color(0xFFBEF0FF).withValues(alpha: (0.10 + 0.30 * scatter(i, 4)) * math.min(1, (1 - t) * 8));
      canvas.drawCircle(
        Offset(scatter(i, 1) * w + 5 * math.sin(now * 0.3 + i), ground - t * deep),
        0.5 + 1.1 * scatter(i, 3),
        dot,
      );
    }
    _weeds(canvas, Offset(4, ground + 34), math.min(320, deep * 0.6), const Color(0xFF1F7A6A), 11, now);
    _weeds(canvas, Offset(w - 2, ground + 34), 150, const Color(0xFF27808A), 12, now);

    // Five fish go to and fro over the floor.
    final way = now * 0.05;
    for (var i = 0; i < 5; i++) {
      final a = way + i * 0.05;
      final x = w * (0.40 + 0.30 * math.sin(a)) + 15 * (i - 2);
      final y = ground - 74 + 9 * math.sin(i * 2.1 + now * 0.4);
      _fish(canvas, Offset(x, y), 0.55 + 0.25 * scatter(i, 8), math.cos(a) >= 0 ? 1 : -1);
    }
  }

  void _weeds(Canvas canvas, Offset root, double tall, Color color, int seed, double now) {
    for (var i = 0; i < 6; i++) {
      final x = root.dx + (scatter(i, seed) - 0.5) * 34;
      final h = tall * (0.55 + 0.5 * scatter(i, seed + 1));
      final bend = 10 + 10 * scatter(i, seed + 2);
      final half = 3.4 + 2.4 * scatter(i, seed + 3);
      final left = <Offset>[];
      final right = <Offset>[];
      for (var k = 0; k <= 14; k++) {
        final t = k / 14;
        final at = x + bend * math.sin(t * 4.2 + i * 1.7 + now * 0.6) * t;
        final wide = half * (1 - t * 0.86);
        left.add(Offset(at - wide, root.dy - h * t));
        right.add(Offset(at + wide, root.dy - h * t));
      }
      canvas.drawPath(
        Path()..addPolygon([...left, ...right.reversed], true),
        Paint()
          ..shader = ui.Gradient.linear(root, Offset(root.dx, root.dy - h), [
            mixColor(color, const Color(0xFF04101E), 0.6),
            mixColor(color, const Color(0xFF8AF0D0), 0.25 * scatter(i, seed + 4)),
          ]),
      );
    }
  }

  void _fish(Canvas canvas, Offset at, double s, double way) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.scale(s * way, s);
    canvas.drawPath(
      Path()
        ..moveTo(12, 0)
        ..quadraticBezierTo(3, -7.5, -8, -1)
        ..lineTo(-15, -6)
        ..quadraticBezierTo(-12.5, 0, -15, 6)
        ..lineTo(-8, 1)
        ..quadraticBezierTo(3, 7.5, 12, 0),
      Paint()
        ..shader = ui.Gradient.linear(const Offset(0, -6), const Offset(0, 6), const [Color(0xFFF5C184), Color(0xFFA2703F)]),
    );
    canvas.drawCircle(const Offset(7.4, -1.2), 1, Paint()..color = const Color(0xFF0A1020));
    canvas.restore();
  }

  @override
  bool shouldRepaint(LakeLifePainter old) => old.foot != foot;
}

/// The floor of the lake with corals; [LakeFloorPainter.over] px of it lie above the bar.
class LakeFloorPainter extends CustomPainter {
  const LakeFloorPainter();

  static const over = 104.0;
  static const _line = 60.0;

  double _y(double x) => _line + 9 * math.sin(x / 52 + 0.8) + 4 * math.sin(x / 19);

  Path _ground(Size size, double up) {
    final p = Path()..moveTo(0, size.height);
    for (var x = 0.0; x <= size.width + 6; x += 6) {
      p.lineTo(x, _y(x) - up);
    }
    return p
      ..lineTo(size.width + 6, size.height)
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.drawPath(_ground(size, 14), Paint()..color = const Color(0xFF1C3452));
    final sand = _ground(size, 0);
    canvas.drawPath(
      sand,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, _line - 12),
          Offset(0, math.max(h, _line + 60)),
          const [Color(0xFF7A8AA0), Color(0xFF4E5E80), Color(0xFF26304E)],
          const [0, 0.35, 1],
        ),
    );
    canvas.save();
    canvas.clipPath(sand);
    final wave = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (var i = 0; _line + 8 + i * 7 < h; i++) {
      final p = Path();
      for (var x = -6.0; x <= w + 6; x += 8) {
        final y = _line + 8 + i * 7 + 3 * math.sin(x / 15 + i * 1.9) + 2 * math.sin(x / 41 + i);
        x < 0 ? p.moveTo(x, y) : p.lineTo(x, y);
      }
      canvas.drawPath(p, wave..color = const Color(0xFFD2ECFA).withValues(alpha: math.max(0.03, 0.16 - 0.008 * i)));
    }
    final grain = Paint();
    for (var i = 0; i < 140; i++) {
      grain.color = i.isOdd ? const Color(0x4DE6F0FF) : const Color(0x4D0A1028);
      canvas.drawRect(Rect.fromLTWH(scatter(i, 71) * w, _line + scatter(i, 72) * (h - _line), 1.3, 1.3), grain);
    }
    canvas.restore();
    _coral(canvas, const Offset(26, _line + 26), 1, const Color(0xFFE8607A), 3);
    _coral(canvas, Offset(w - 20, _line + 32), 0.9, const Color(0xFFF08A50), 5);
    _coral(canvas, Offset(w * 0.55, _line + 10), 0.5, const Color(0xFFA070E0), 8);
  }

  void _coral(Canvas canvas, Offset at, double s, Color color, int seed) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..shader = ui.Gradient.linear(at, at - Offset(0, 60 * s), [
        mixColor(color, const Color(0xFF0A1030), 0.55),
        mixColor(color, const Color(0xFFFFFFFF), 0.18),
      ]);
    void branch(Offset from, double angle, double long, double wide, int left) {
      final to = from + Offset.fromDirection(angle, long);
      canvas.drawLine(from, to, paint..strokeWidth = wide);
      if (left == 0) return;
      for (final (k, turn) in const [(0, -0.5), (1, 0.08), (2, 0.55)]) {
        branch(to, angle + turn + (scatter(left * 7 + k * 5, seed) - 0.5) * 0.4, long * 0.72, wide * 0.72, left - 1);
      }
    }

    branch(at, -math.pi / 2, 19 * s, 7 * s, 3);
  }

  @override
  bool shouldRepaint(LakeFloorPainter old) => false;
}

/// The bubble in front of a task; golden for a starred one. [pop] 1: burst into small ones.
class BubblePainter extends CustomPainter {
  const BubblePainter({required this.pop, required this.gold});

  final double pop;
  final bool gold;

  static const _bits = [(0.0, 2.0, 3.0), (6.0, -7.0, 2.0), (-6.0, -9.0, 2.4), (3.0, -18.0, 1.6), (10.0, -15.0, 1.4), (-9.0, 6.0, 1.6)];

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    // Swells a little, then it's gone and the small ones spread.
    if (pop < 0.3) _bubble(canvas, c, 11.5 + 8 * pop);
    if (pop <= 0.2) return;
    final t = Curves.easeOut.transform(((pop - 0.2) / 0.8).clamp(0.0, 1.0));
    for (final (x, y, r) in _bits) {
      _bubble(canvas, c + Offset(x, y) * (0.3 + 0.7 * t), r);
    }
  }

  void _bubble(Canvas canvas, Offset at, double r) {
    final rim = gold ? const Color(0xFFFFDC96) : const Color(0xFFD6F6FF);
    paintGlow(canvas, at, r * 2, gold ? const Color(0xFFFFC860) : const Color(0xFF9AE8FF), 0.28);
    canvas.drawCircle(
      at,
      r,
      Paint()
        ..shader = ui.Gradient.radial(at, r * 1.05, [
          rim.withValues(alpha: 0.06),
          rim.withValues(alpha: 0.20),
          rim.withValues(alpha: 0.55),
        ], const [0, 0.75, 1]),
    );
    final line = Paint()
      ..color = rim.withValues(alpha: 0.88)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawCircle(at, r, line);
    canvas.drawArc(
      Rect.fromCircle(center: at, radius: r * 0.68),
      3.5,
      1,
      false,
      line
        ..color = const Color(0xE6FFFFFF)
        ..strokeCap = StrokeCap.round
        ..strokeWidth = math.min(1.6, r * 0.3),
    );
  }

  @override
  bool shouldRepaint(BubblePainter old) => old.pop != pop || old.gold != gold;
}

const jellyColors = [
  Color(0xFF5AC8FF),
  Color(0xFFFF9ACB),
  Color(0xFFB49AFF),
  Color(0xFFFFC46A),
  Color(0xFF7AE8B8),
  Color(0xFFFF9A84),
];

/// A jellyfish: pale at [lit] 0, glowing at 1. The middle of its head is [head] in the picture.
class JellyPainter extends CustomPainter {
  JellyPainter({required this.color, required this.lit, required this.seed, required this.time, super.repaint});

  final Color color;
  final double lit;
  final int seed;
  final double Function() time;

  static const size = Size(62, 84);
  static const head = Offset(31, 24);

  static final _body = () {
    final p = Path()
      ..moveTo(-25, 6)
      ..cubicTo(-27, -14, -14, -25, 0, -25)
      ..cubicTo(14, -25, 27, -14, 25, 6);
    for (var i = 0; i < 6; i++) {
      final x = 25 - 50 * i / 6;
      p.quadraticBezierTo(x - 4.2, 11, x - 50 / 6, 6);
    }
    return p..close();
  }();

  @override
  void paint(Canvas canvas, Size size) {
    const white = Color(0xFFFFFFFF);
    final now = time() % 1000;
    final on = 0.12 + 0.88 * lit;
    canvas.save();
    canvas.translate(head.dx, head.dy + 7);
    paintGlow(canvas, const Offset(0, -2), 56, color, 0.10 + 0.46 * lit);
    final arm = Paint()
      ..color = mixColor(color, white, 0.4).withValues(alpha: 0.20 + 0.5 * on)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < 7; i++) {
      final x = -17 + i * 5.7;
      final long = 24 + 16 * scatter(i, 61 + seed);
      final wave = now * 1.3 + i + seed;
      canvas.drawPath(
        Path()
          ..moveTo(x, 6)
          ..cubicTo(
            x + 5 * math.sin(wave),
            6 + long * 0.4,
            x - 5 * math.cos(wave * 0.8),
            6 + long * 0.7,
            x + 4 * math.sin(wave * 0.7),
            6 + long,
          ),
        arm..strokeWidth = i.isOdd ? 1 : 1.9,
      );
    }
    // It breathes.
    final breath = 0.03 * math.sin(now * 1.3 + seed);
    canvas.scale(1 + breath, 1 - breath);
    canvas.drawPath(
      _body,
      Paint()
        ..shader = ui.Gradient.radial(const Offset(-6, -14), 40, [
          mixColor(color, white, 0.72).withValues(alpha: 0.30 + 0.6 * on),
          mixColor(color, white, 0.16).withValues(alpha: 0.20 + 0.6 * on),
          mixColor(color, const Color(0xFF101840), 0.35).withValues(alpha: math.min(1, 0.25 + 0.55 * on)),
        ], const [0, 0.5, 1]),
    );
    final rim = Paint()
      ..color = mixColor(color, white, 0.6).withValues(alpha: 0.35 + 0.5 * on)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    canvas.drawPath(_body, rim);
    canvas.drawArc(
      Rect.fromCircle(center: const Offset(0, -3), radius: 18.5),
      3.7,
      0.7,
      false,
      rim
        ..color = const Color(0xA6FFFFFF)
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(JellyPainter old) => old.lit != lit || old.color != color || old.seed != seed;
}

/// The bell of the alerts: fallen over and green with age, or upright and golden ([awake] 1).
class BellPainter extends CustomPainter {
  BellPainter({required this.awake, required this.time, super.repaint});

  final double awake;
  final double Function() time;

  static const size = Size(104, 104);

  @override
  void paint(Canvas canvas, Size size) {
    Color c(int asleep, int golden) => mixColor(Color(asleep), Color(golden), awake);
    canvas.save();
    canvas.translate(size.width / 2, size.height - 12);
    paintGlow(canvas, const Offset(0, -26), 50 + 24 * awake, const Color(0xFFFFC860), 0.5 * awake);
    canvas.rotate(0.34 * (1 - awake) + 0.035 * awake * math.sin(time() * 1.6));
    canvas.scale(1.05);
    canvas.drawCircle(
      const Offset(0, -54),
      6,
      Paint()
        ..color = const Color(0xFF8A6232)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5,
    );
    canvas.drawArc(Rect.fromCircle(center: const Offset(0, 6), radius: 5), 0, math.pi, true, Paint()..color = c(0xFF343C3A, 0xFF6A421A));
    canvas.drawPath(
      Path()
        ..moveTo(-26, 0)
        ..quadraticBezierTo(-17, -8, -16, -28)
        ..quadraticBezierTo(-15, -48, 0, -48)
        ..quadraticBezierTo(15, -48, 16, -28)
        ..quadraticBezierTo(17, -8, 26, 0)
        ..close(),
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(-26, 0),
          const Offset(26, 0),
          [c(0xFF3E4A4A, 0xFF9A6426), c(0xFFA0A878, 0xFFFFE09A), c(0xFF6E7450, 0xFFE0A244), c(0xFF2C3440, 0xFF7A4A1E)],
          const [0, 0.32, 0.6, 1],
        ),
    );
    final ring = Paint()
      ..color = const Color(0x7328140A)
      ..strokeWidth = 1.6;
    canvas.drawLine(const Offset(-17, -18), const Offset(17, -18), ring);
    canvas.drawLine(const Offset(-16, -24), const Offset(16, -24), ring);
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-28, -3, 56, 6), const Radius.circular(3)),
      Paint()..color = c(0xFF5C6248, 0xFFC88A3A),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(BellPainter old) => old.awake != awake;
}
