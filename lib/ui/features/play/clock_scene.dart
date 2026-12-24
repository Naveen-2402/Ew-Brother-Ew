import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../domain/games.dart';
import 'game_scene.dart';

/// The drawn side of Math Sprint: the room behind the clock of the tower. The 60 seconds are a fuse
/// burning towards a rocket, every right answer turns the gears by a tooth and lights a part of
/// the dial. The room (shaders/clock_room.frag) is a still picture; the gears (gear.frag), the
/// fuse and the fireworks are drawn over it. The rules are in domain/games.dart.

/// Where everything stands, in px.
class ClockLayout {
  ClockLayout({required this.size, required EdgeInsets padding}) {
    unit = math.min(size.width, size.height * 0.52) / 360;
    keyHeight = ((size.height - padding.vertical) * 0.088).clamp(46.0, 64.0);
    keys = size.height - padding.bottom - 12 - 4 * keyHeight - 3 * keyGap;
    bench = keys - 14;
    fuseTop = padding.top + 34;
    final top = fuseTop + 46;
    radius = math.min((bench - 8 - top) / 2 / _rim, size.width * 0.385);
    dial = Offset(size.width / 2, (top + bench - 8) / 2);
    rocket = Offset(size.width - 34, fuseTop + 21);
    final end = rocket + const Offset(-6, 14);
    final x = size.width - 84;
    // Along the wall, once around itself, then to the rocket.
    final path = Path()
      ..moveTo(18, fuseTop + 24)
      ..cubicTo(18 + x * 0.12, fuseTop + 4, 18 + x * 0.22, fuseTop + 42, 18 + x * 0.38, fuseTop + 26)
      ..cubicTo(18 + x * 0.56, fuseTop + 8, 18 + x * 0.56, fuseTop - 2, 18 + x * 0.49, fuseTop + 2)
      ..cubicTo(18 + x * 0.40, fuseTop + 10, 18 + x * 0.52, fuseTop + 42, 18 + x * 0.68, fuseTop + 30)
      ..cubicTo(18 + x * 0.82, fuseTop + 18, 18 + x * 0.90, fuseTop + 44, end.dx, end.dy);
    fuse = path.computeMetrics().first;
  }

  static const keyGap = 8.0;

  /// The brass ring, in radii of the glass.
  static const _rim = 1.12;

  final Size size;
  late final double unit;
  late final double keyHeight;

  /// Top of the number keys.
  late final double keys;
  late final double bench;
  late final double fuseTop;
  late final Offset dial;

  /// Of the glass.
  late final double radius;
  late final Offset rocket;
  late final ui.PathMetric fuse;
}

/// What moves in the clock room.
class ClockStage {
  double _turn = 0;
  double _goal = 0;

  /// 1 just after a right or a wrong answer, then down to 0.
  double right = 0;
  double wrong = 0;

  /// Seconds since the fuse reached the rocket, or null.
  double? end;
  bool passed = false;

  /// How far the gears have turned, in teeth.
  double get turn => _turn;

  void reset() {
    end = null;
    _turn = _goal = 0;
    right = wrong = 0;
  }

  void answer(bool ok) {
    if (ok) {
      _goal++;
      right = 1;
    } else {
      wrong = 1;
    }
  }

  void finish({required bool passed}) {
    this.passed = passed;
    end = 0;
  }

  /// Returns whether anything is still moving.
  bool step(double dt) {
    var moving = false;
    if (_turn != _goal) {
      moving = true;
      _turn += (_goal - _turn) * (1 - math.exp(-dt * 15));
      if (_goal - _turn < 0.004) _turn = _goal;
    }
    if (right > 0) {
      moving = true;
      right = math.max(0, right - dt / 0.5);
    }
    if (wrong > 0) {
      moving = true;
      wrong = math.max(0, wrong - dt / 0.4);
    }
    final e = end;
    if (e != null && e < 4) {
      moving = true;
      end = e + dt;
    }
    return moving;
  }

  /// Where the words on the dial are while they shake.
  double get shake => math.sin(wrong * 26) * 9 * wrong;
}

class ClockRoomPainter extends CustomPainter {
  ClockRoomPainter({required this.layout, required this.room});

  final ClockLayout layout;
  final ui.FragmentShader? room;

  @override
  void paint(Canvas canvas, Size size) {
    final l = layout;
    final s = room;
    if (s != null) {
      // The order of the uniforms in the shader file.
      s
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, l.dial.dx)
        ..setFloat(3, l.dial.dy)
        ..setFloat(4, l.radius)
        ..setFloat(5, l.bench)
        ..setFloat(6, l.unit);
      canvas.drawRect(Offset.zero & size, Paint()..shader = s);
      return;
    }
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF2C2329));
    canvas.drawRect(Rect.fromLTRB(0, l.bench, size.width, size.height), Paint()..color = const Color(0xFF35200F));
    canvas.drawCircle(l.dial, l.radius * 1.11, Paint()..color = const Color(0xFFB07A2C));
    canvas.drawCircle(
      l.dial,
      l.radius,
      Paint()..shader = ui.Gradient.radial(l.dial, l.radius, const [Color(0xFFFFF3CC), Color(0xFFF0C478)]),
    );
  }

  @override
  bool shouldRepaint(ClockRoomPainter old) => false;
}

class ClockPainter extends CustomPainter {
  ClockPainter({
    required this.stage,
    required this.layout,
    required this.gear,
    required this.level,
    required this.score,
    required this.burnt,
    required this.time,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final ClockStage stage;
  final ClockLayout layout;
  final ui.FragmentShader? gear;
  final int level;

  /// Right answers so far, or null before the start.
  final int? score;

  /// 0 to 1: how much of the fuse is gone; null while it isn't lit.
  final double? Function() burnt;
  final double Function() time;

  static const _amber = Color(0xFFFFB547);

  @override
  void paint(Canvas canvas, Size size) {
    final now = time() % 1000;
    _gears(canvas, size);
    _score(canvas);
    _fuse(canvas, now);
    final e = stage.end;
    if (e != null) _sky(canvas, e);
  }

  /// Two pairs, behind the dial, turning against each other.
  void _gears(Canvas canvas, Size size) {
    final l = layout;
    final r = l.radius;
    canvas.save();
    canvas.clipPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(Rect.fromLTRB(0, 0, size.width, l.bench))
        ..addOval(Rect.fromCircle(center: l.dial, radius: r * 1.115)),
    );
    final x = math.min(size.width / 2 - 12, r * 1.24);
    for (final (at, radius, teeth, way, iron, start) in [
      (Offset(-x, r * 0.88), 0.50, 14, 1, 0.0, 0.0),
      (Offset(-x + r * 0.66, r * 1.12), 0.26, 7, -1, 1.0, 0.36),
      (Offset(x, -r * 0.86), 0.44, 12, -1, 1.0, 0.1),
      (Offset(x + r * 0.10, -r * 0.22), 0.27, 7, 1, 0.0, 0.42),
    ]) {
      _gear(canvas, l.dial + at, r * radius, teeth, start + way * stage.turn * math.pi * 2 / teeth, iron);
    }
    canvas.restore();
  }

  void _gear(Canvas canvas, Offset at, double r, int teeth, double turn, double iron) {
    canvas.drawCircle(at + Offset(r * 0.10, r * 0.16), r * 0.96, Paint()..color = const Color(0x59000000));
    canvas.save();
    canvas.translate(at.dx, at.dy);
    final s = gear;
    if (s != null) {
      // The order of the uniforms in the shader file.
      s
        ..setFloat(0, r)
        ..setFloat(1, teeth.toDouble())
        ..setFloat(2, turn)
        ..setFloat(3, iron)
        ..setFloat(4, stage.right);
      canvas.drawRect(Rect.fromCircle(center: Offset.zero, radius: r * 1.03), Paint()..shader = s);
    } else {
      canvas.rotate(turn);
      final p = Paint()..color = iron > 0 ? const Color(0xFF5A5A68) : const Color(0xFFB0803A);
      canvas.drawCircle(Offset.zero, r * 0.86, p);
      for (var i = 0; i < teeth; i++) {
        canvas.rotate(math.pi * 2 / teeth);
        canvas.drawRect(Rect.fromCenter(center: Offset(r * 0.9, 0), width: r * 0.2, height: r * 0.22), p);
      }
      canvas.drawCircle(Offset.zero, r * 0.3, Paint()..color = const Color(0xFF241A1E));
    }
    canvas.restore();
  }

  /// Around the dial: one part per answer up to 3 stars, with a mark where each star is.
  void _score(Canvas canvas) {
    final done = score;
    if (done == null) return;
    final l = layout;
    final target = SprintLevels.target(level);
    final all = target + 8;
    final r = l.radius * 0.904;
    final part = math.pi * 2 / all;
    for (var i = 0; i < math.min(done, all); i++) {
      final fresh = i == done - 1 ? stage.right : 0.0;
      final color = i < target ? const Color(0xFF2E9E4F) : const Color(0xFFE08A10);
      canvas.drawArc(
        Rect.fromCircle(center: l.dial, radius: r),
        -math.pi / 2 + i * part + part * 0.08,
        part * 0.84,
        false,
        Paint()
          ..color = Color.lerp(color, Colors.white, 0.7 * fresh)!.withValues(alpha: 0.86)
          ..style = PaintingStyle.stroke
          ..strokeWidth = l.radius * 0.115,
      );
    }
    for (final at in [target, target + 4, all]) {
      final a = -math.pi / 2 + at * part;
      final p = l.dial + Offset(math.cos(a), math.sin(a)) * l.radius * 1.056;
      final on = done >= at;
      if (on) paintGlow(canvas, p, l.radius * 0.24, _amber, 0.8);
      final star = Path()
        ..addPolygon([
          for (var k = 0; k < 10; k++)
            p +
                Offset(math.cos(-math.pi / 2 + k * math.pi / 5), math.sin(-math.pi / 2 + k * math.pi / 5)) *
                    (l.radius * (k.isEven ? 0.085 : 0.040)),
        ], true);
      canvas.drawPath(
        star,
        Paint()
          ..color = const Color(0xFF3A1E08)
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 3,
      );
      canvas.drawPath(star, Paint()..color = on ? const Color(0xFFFFE9A0) : const Color(0xFF8A5A24));
    }
  }

  void _fuse(Canvas canvas, double now) {
    final l = layout;
    final gone = stage.end != null ? 1.0 : burnt();
    final length = l.fuse.length;
    final from = length * (gone ?? 0).clamp(0.0, 1.0);
    Paint line(Color c, double w) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = w;
    // Ash where it has burnt.
    if (from > 0) canvas.drawPath(l.fuse.extractPath(0, from), line(const Color(0x66988E8A), 1.6));
    if (from < length) {
      final rope = l.fuse.extractPath(from, length);
      canvas.drawPath(rope.shift(const Offset(2, 4)), line(const Color(0x73000000), 6));
      canvas.drawPath(rope, line(const Color(0xFF5E3A1C), 6.4));
      canvas.drawPath(rope, line(const Color(0xFFD9A866), 4.4));
      for (var d = (from / 6).ceil() * 6.0; d < length; d += 6) {
        final t = l.fuse.getTangentForOffset(d);
        if (t == null) continue;
        final n = Offset(-t.vector.dy, t.vector.dx);
        canvas.drawLine(t.position - n * 2 - t.vector * 1.6, t.position + n * 2 + t.vector * 1.6, line(const Color(0xB35E3A1C), 1.2));
      }
    }
    if (stage.end == null || !stage.passed) _rocket(canvas, l.rocket, 0.20);
    final e = stage.end;
    if (e != null) {
      if (!stage.passed) _smoke(canvas, l.rocket + const Offset(-4, 16), e);
      return;
    }
    if (gone == null) return;
    final at = l.fuse.getTangentForOffset(from)?.position;
    if (at == null) return;
    final hurry = gone > 5 / 6 ? 1.35 : 1.0; // the last 10 seconds
    final beat = 0.8 + 0.2 * math.sin(now * 31) * math.sin(now * 17);
    paintGlow(canvas, at, 34 * hurry, const Color(0xFFFF7A1E), 0.65 * beat);
    paintGlow(canvas, at, 13 * hurry, const Color(0xFFFFE9A8), 0.95);
    for (var k = 0; k < 16; k++) {
      final t = (now * 2.6 + pick(k, 3)) % 1;
      final a = pick(k + (now * 2.6 + pick(k, 3)).floor() * 7, 1) * math.pi * 2;
      final far = (6 + 19 * pick(k, 2)) * hurry;
      Offset where(double t) => at + Offset(math.cos(a) * far * t, math.sin(a) * far * t + 13 * t * t);
      canvas.drawLine(
        where(math.max(0, t - 0.22)),
        where(t),
        Paint()
          ..blendMode = BlendMode.plus
          ..color = Color.lerp(const Color(0xFFFFF4C8), const Color(0xFFFF6A1E), t)!.withValues(alpha: 1 - t)
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 1.6,
      );
    }
    canvas.drawCircle(at, 2.6, Paint()..color = Colors.white);
  }

  /// A paper rocket on its stick, leaning by [lean].
  void _rocket(Canvas canvas, Offset at, double lean) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(lean);
    canvas.drawRect(const Rect.fromLTWH(4, -8, 2.4, 40), Paint()..color = const Color(0xFFB98A52));
    const body = Rect.fromLTWH(-7, -14, 14, 28);
    canvas.drawRRect(
      RRect.fromRectAndRadius(body, const Radius.circular(2.5)),
      Paint()
        ..shader = ui.Gradient.linear(
          body.centerLeft,
          body.centerRight,
          const [Color(0xFF8E1F2B), Color(0xFFF0525A), Color(0xFF7A1724)],
          const [0, 0.35, 1],
        ),
    );
    canvas.save();
    canvas.clipRect(body);
    for (var y = -18.0; y < 16; y += 9) {
      canvas.drawLine(Offset(-8, y + 6), Offset(8, y), Paint()..color = const Color(0xE6FFE2A0)..strokeWidth = 2.6);
    }
    canvas.restore();
    canvas.drawPath(
      Path()..addPolygon(const [Offset(-9.5, -13), Offset(0, -29), Offset(9.5, -13)], true),
      Paint()
        ..shader = ui.Gradient.linear(const Offset(-9, 0), const Offset(9, 0), const [Color(0xFFFFD27A), Color(0xFFB8701C)]),
    );
    canvas.restore();
  }

  /// Time is up without enough answers: the rocket only puffs.
  void _smoke(Canvas canvas, Offset at, double e) {
    for (var k = 0; k < 9; k++) {
      final t = (e - k * 0.09) / 1.6;
      if (t <= 0 || t >= 1) continue;
      canvas.drawCircle(
        at + Offset((pick(k, 1) - 0.6) * 60 * t, -46 * t + 10 * pick(k, 2)),
        5 + 17 * t,
        Paint()..color = const Color(0xFFB8B0B4).withValues(alpha: 0.34 * (1 - t)),
      );
    }
  }

  /// The rocket goes up and bursts over the clock, more often than once.
  void _sky(Canvas canvas, double e) {
    if (!stage.passed || e >= 4) return;
    final l = layout;
    final up = e / 0.55;
    final top = Offset(l.size.width * 0.66, l.fuseTop + 24);
    if (up < 1) {
      final k = Curves.easeIn.transform(up);
      final at = Offset.lerp(l.rocket, top, k)! + Offset(math.sin(k * math.pi) * 26, -30 * math.sin(k * math.pi));
      paintGlow(canvas, at + const Offset(2, 18), 30, _amber, 0.9);
      for (var j = 1; j < 9; j++) {
        paintGlow(canvas, Offset.lerp(at, l.rocket, j / 14)! + Offset(0, 14.0 + j * 2), 9 - j * 0.7, const Color(0xFFFF8A2E), 0.8 - j * 0.08);
      }
      _rocket(canvas, at, 0.2 - 0.9 * k);
      return;
    }
    final w = l.size.width;
    for (final (start, at, size, a, b) in [
      (0.55, top, 1.0, const Color(0xFFFFD45C), const Color(0xFFFF6A3C)),
      (0.95, Offset(w * 0.22, l.dial.dy - l.radius * 0.70), 0.95, const Color(0xFF9CF0C0), const Color(0xFF2E9EFF)),
      (1.35, Offset(w * 0.80, l.dial.dy + l.radius * 0.10), 1.05, const Color(0xFFFFB0DC), const Color(0xFFB45CFF)),
      (1.80, Offset(w * 0.40, l.fuseTop + 40), 0.90, const Color(0xFFFFF0B0), const Color(0xFF6DFF8A)),
      (2.20, Offset(w * 0.16, l.dial.dy + l.radius * 0.60), 0.85, const Color(0xFFFFD45C), const Color(0xFFFF5E8A)),
    ]) {
      final t = (e - start) / 1.7;
      if (t <= 0 || t >= 1) continue;
      final r = l.size.shortestSide * 0.27 * size;
      if (t < 0.12) paintGlow(canvas, at, r * 1.5, a, 0.85 * (1 - t / 0.12));
      for (var k = 0; k < 46; k++) {
        final turn = k * 2.39996 + start;
        final far = r * (0.35 + 0.65 * math.sqrt(pick(k, 5)));
        Offset where(double t) =>
            at + Offset(math.cos(turn), math.sin(turn)) * far * (1 - math.exp(-t * 5)) + Offset(0, 62 * t * t);
        final fade = math.pow(1 - t, 1.4) * (k % 3 == 0 ? 0.6 + 0.4 * math.sin(e * 40 + k) : 1.0);
        canvas.drawLine(
          where(math.max(0, t - 0.07)),
          where(t),
          Paint()
            ..blendMode = BlendMode.plus
            ..color = Color.lerp(a, b, t)!.withValues(alpha: fade.toDouble().clamp(0.0, 1.0))
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 2.3 * (1 - 0.5 * t),
        );
      }
    }
  }

  @override
  bool shouldRepaint(ClockPainter old) => true;
}
