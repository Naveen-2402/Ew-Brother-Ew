import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../domain/games.dart';
import '../../core/theme.dart';
import 'game_scene.dart';

/// The drawn side of What comes next: each series is a constellation seen from the observatory. Its
/// stars come out one by one; the right answer joins the last one on. The sky and the room
/// (shaders/observatory.frag) are a still picture. The rules are in domain/games.dart.

const _gold = Color(0xFFFFD87A);
const _blue = Color(0xFF9CC8FF);
const _ember = Color(0xFFFF9A5C);

/// Where everything stands, in px.
class SkyLayout {
  /// [seed]: another constellation for every series.
  SkyLayout({required this.size, required EdgeInsets padding, required int seed}) {
    unit = math.min(size.width, size.height * 0.52) / 360;
    controls = size.height - padding.bottom - 12 - controlsHeight;
    floor = controls - 22;
    moons = padding.top + 50;
    final top = moons + 26;
    final bottom = floor - 62; // the rule goes under the stars
    final mid = (top + bottom) / 2;
    // A number needs 30 px beside its star.
    final swing = math.min((bottom - top) / 2 - 34, 92 * unit);
    final w = math.min(size.width * 0.76, 560.0);
    stars = [
      for (var i = 0; i < 6; i++)
        Offset(
          size.width / 2 + w * (i / 5 - 0.5) + (i == 0 || i == 5 ? 0 : (pick(seed + i, 4) - 0.5) * w * 0.05),
          mid + (up(i) ? -1 : 1) * swing * (0.30 + 0.70 * pick(seed * 3 + i, 7)),
        ),
    ];
  }

  /// Two rows of answers, then the button.
  static const controlsHeight = 56.0 * 2 + 10 + 14 + 52;

  final Size size;
  late final double unit;
  late final double controls;

  /// Where the room starts.
  late final double floor;

  /// The five series of a level, as moons in a row.
  late final double moons;
  late final List<Offset> stars;

  /// Every other star is high, with its number above it.
  bool up(int i) => i.isEven;
}

/// What the sky shows right now.
class SkyStage {
  /// Seconds since these stars started to come out.
  double age = 0;

  /// Seconds since the answer, or null; and whether it was right.
  double? answered;
  bool right = false;

  /// Seconds since a passed level ended, or null: shooting stars.
  double? shower;

  /// A new series.
  void show() {
    age = 0;
    answered = null;
    shower = null;
  }

  void answer({required bool right}) {
    this.right = right;
    answered = 0;
  }

  void finish({required bool passed}) {
    if (passed) shower = 0;
  }

  /// 0 to 1: how far star [i] is out, and the line that leads to it.
  double out(int i) => ((age - 0.10 - i * 0.15) / 0.30).clamp(0.0, 1.0);

  /// Returns whether anything is still moving.
  bool step(double dt) {
    var moving = false;
    if (age < 1.4) {
      age += dt;
      moving = true;
    }
    final a = answered;
    if (a != null && a < 1.8) {
      answered = a + dt;
      moving = true;
    }
    final s = shower;
    if (s != null && s < 4.5) {
      shower = s + dt;
      moving = true;
    }
    return moving;
  }
}

class ObservatoryPainter extends CustomPainter {
  ObservatoryPainter({required this.layout, required this.level, required this.sky});

  final SkyLayout layout;
  final int level;
  final ui.FragmentShader? sky;

  @override
  void paint(Canvas canvas, Size size) {
    final l = layout;
    final s = sky;
    if (s != null) {
      // The order of the uniforms in the shader file.
      s
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, l.floor)
        ..setFloat(3, l.unit)
        ..setFloat(4, 1 + (level * 7 % 40) * 0.5);
      canvas.drawRect(Offset.zero & size, Paint()..shader = s);
      return;
    }
    canvas.drawRect(
      Rect.fromLTRB(0, 0, size.width, l.floor),
      Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, l.floor), const [Color(0xFF04050F), Color(0xFF232450)]),
    );
    for (var k = 0; k < 90; k++) {
      canvas.drawCircle(
        Offset(size.width * pick(k, 1), l.floor * pick(k * 5, 2)),
        0.5 + pick(k, 3),
        Paint()..color = Color.fromRGBO(220, 230, 255, 0.3 + 0.6 * pick(k, 4)),
      );
    }
    canvas.drawRect(Rect.fromLTRB(0, l.floor, size.width, size.height), Paint()..color = const Color(0xFF17131F));
    canvas.drawRect(Rect.fromLTRB(0, l.floor, size.width, l.floor + 8 * l.unit), Paint()..color = const Color(0xFFB07A2C));
  }

  @override
  bool shouldRepaint(ObservatoryPainter old) => false;
}

class StarPainter extends CustomPainter {
  StarPainter({
    required this.stage,
    required this.layout,
    required this.puzzle,
    required this.results,
    required this.round,
    required this.done,
    required this.time,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final SkyStage stage;
  final SkyLayout layout;
  final SeriesPuzzle puzzle;

  /// Right or wrong, for each series answered in this level.
  final List<bool> results;
  final int round;

  /// The level is over: only the moons are left.
  final bool done;
  final double Function() time;

  @override
  void paint(Canvas canvas, Size size) {
    final now = time() % 1000;
    _moons(canvas);
    if (!done) _constellation(canvas, now);
    final s = stage.shower;
    if (s != null) _shower(canvas, s);
  }

  void _moons(Canvas canvas) {
    final l = layout;
    for (var i = 0; i < SeriesLevels.rounds; i++) {
      final at = Offset(l.size.width / 2 + (i - (SeriesLevels.rounds - 1) / 2) * 34, l.moons);
      const r = 9.5;
      final result = i < results.length ? results[i] : null;
      if (result == true) paintGlow(canvas, at, r * 2.6, _gold, 0.5);
      canvas.drawCircle(at, r, Paint()..color = const Color(0xFF1B2140));
      if (result == true) {
        canvas.drawCircle(
          at,
          r,
          Paint()..shader = ui.Gradient.radial(at - const Offset(3, 3), r * 1.5, const [Color(0xFFFFFBE0), Color(0xFFF2C25C)]),
        );
        for (final (dx, dy, size) in const [(-2.5, 1.0, 2.2), (3.0, -2.5, 1.6), (2.5, 4.0, 1.3)]) {
          canvas.drawCircle(at + Offset(dx, dy), size, Paint()..color = const Color(0x40A06A1C));
        }
      } else if (result == false) {
        // Only a thin crescent.
        canvas.save();
        canvas.clipPath(Path()..addOval(Rect.fromCircle(center: at, radius: r)));
        canvas.drawPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addOval(Rect.fromCircle(center: at, radius: r))
            ..addOval(Rect.fromCircle(center: at + const Offset(3.6, -1.4), radius: r)),
          Paint()..color = _ember,
        );
        canvas.restore();
      }
      canvas.drawCircle(
        at,
        r,
        Paint()
          ..color = i == round && result == null ? _gold : const Color(0x808FA4D8)
          ..style = PaintingStyle.stroke
          ..strokeWidth = i == round && result == null ? 2 : 1,
      );
    }
  }

  void _constellation(Canvas canvas, double now) {
    final l = layout;
    final a = stage.answered;
    final right = a != null && stage.right;
    // The whole figure turns gold once it's solved.
    final gold = a != null && right ? ((a - 0.35) / 0.5).clamp(0.0, 1.0) : 0.0;
    final color = Color.lerp(_blue, _gold, gold)!;
    for (var i = 1; i < 5; i++) {
      final t = Curves.easeOut.transform(stage.out(i));
      if (t > 0) _line(canvas, l.stars[i - 1], Offset.lerp(l.stars[i - 1], l.stars[i], t)!, color, 1);
    }
    for (var i = 0; i < 5; i++) {
      final t = stage.out(i);
      if (t <= 0) continue;
      final twinkle = 0.85 + 0.15 * math.sin(now * 2.3 + i * 1.9);
      _star(canvas, l.stars[i], (6.4 + 1.6 * pick(i, 8)) * l.unit * Curves.easeOutBack.transform(t), color, twinkle);
      _number(canvas, i, '${puzzle.shown[i]}', const Color(0xFFF6F2FF), t);
    }

    // The next one.
    final last = l.stars[5];
    if (a == null) {
      final t = stage.out(5);
      if (t <= 0) return;
      final beat = 0.65 + 0.35 * math.sin(now * 3);
      for (var d = 0; d < 8; d++) {
        final from = Offset.lerp(l.stars[4], last, 0.12 + d * 0.095)!;
        canvas.drawCircle(from, 1.4 * l.unit, Paint()..color = _blue.withValues(alpha: 0.6 * t * (0.5 + 0.5 * math.sin(now * 5 - d))));
      }
      paintGlow(canvas, last, 26 * l.unit, _blue, 0.32 * t * beat);
      for (var k = 0; k < 10; k++) {
        canvas.drawArc(
          Rect.fromCircle(center: last, radius: 12 * l.unit),
          k * math.pi / 5 + now * 0.35,
          math.pi / 9,
          false,
          Paint()
            ..color = _blue.withValues(alpha: t)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 2,
        );
      }
      _number(canvas, 5, '?', _gold, t);
      return;
    }
    final reach = Curves.easeInOut.transform((a / 0.32).clamp(0.0, 1.0));
    final tint = right ? _gold : _ember;
    _line(canvas, l.stars[4], Offset.lerp(l.stars[4], last, reach)!, tint, right ? 1.3 : 0.6);
    if (reach < 1) return;
    final after = a - 0.32;
    final pop = right ? 1 + 0.9 * math.exp(-after * 6) : 1.0;
    _star(canvas, last, (right ? 9.0 : 6.5) * l.unit * pop, tint, 1);
    _number(canvas, 5, '${puzzle.answer}', tint, (after / 0.2).clamp(0.0, 1.0));
    if (right && after < 0.9) {
      final t = after / 0.9;
      final out = Curves.easeOutCubic.transform(t);
      canvas.drawCircle(
        last,
        (12 + 46 * out) * l.unit,
        Paint()
          ..blendMode = BlendMode.plus
          ..color = _gold.withValues(alpha: 0.75 * (1 - t))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 * (1 - t) + 0.4,
      );
      for (var k = 0; k < 14; k++) {
        final dir = Offset(math.cos(k * 2.39996), math.sin(k * 2.39996));
        final far = (22 + 44 * pick(k, 1)) * l.unit * out;
        canvas.drawCircle(last + dir * far, 2.2 * (1 - t) + 0.3, Paint()..color = const Color(0xFFFFF2C4).withValues(alpha: 1 - t));
      }
    }
  }

  void _line(Canvas canvas, Offset a, Offset b, Color color, double strength) {
    for (final (w, alpha) in const [(6.0, 0.14), (1.6, 0.85)]) {
      canvas.drawLine(
        a,
        b,
        Paint()
          ..blendMode = BlendMode.plus
          ..color = color.withValues(alpha: math.min(1.0, alpha * strength))
          ..strokeCap = StrokeCap.round
          ..strokeWidth = w,
      );
    }
  }

  void _star(Canvas canvas, Offset at, double r, Color color, double strength) {
    if (r <= 0) return;
    paintGlow(canvas, at, r * 4.2, color, 0.55 * strength);
    // Four long rays and four short ones.
    final p = Path();
    for (var k = 0; k < 16; k++) {
      final far = k.isOdd ? 0.34 : (k % 4 == 0 ? 2.0 * strength : 0.85);
      final at2 = at + Offset(math.cos(k * math.pi / 8), math.sin(k * math.pi / 8)) * (r * far);
      k == 0 ? p.moveTo(at2.dx, at2.dy) : p.lineTo(at2.dx, at2.dy);
    }
    canvas.drawPath(p..close(), Paint()..color = Color.lerp(color, Colors.white, 0.45)!);
    canvas.drawCircle(at, r * 0.52, Paint()..color = Colors.white);
  }

  void _number(Canvas canvas, int i, String text, Color color, double alpha) {
    if (alpha <= 0) return;
    final l = layout;
    final t = TextPainter(
      text: TextSpan(
        text: text,
        style: ewText(25 * l.unit, 780, width: 84, color: color.withValues(alpha: alpha)).copyWith(
          shadows: [Shadow(color: Color.fromRGBO(4, 6, 20, 0.9 * alpha), blurRadius: 7)],
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    // Long numbers get narrower, so neighbours never touch.
    final room = (l.stars[5].dx - l.stars[0].dx) / 5 * 1.75;
    final k = math.min(1.0, room / t.width);
    final at = l.stars[i];
    // Always at least 8 px from the sides of the screen.
    final edge = t.width * k / 2 + 8;
    final x = math.max(edge, math.min(at.dx, l.size.width - edge));
    canvas.save();
    canvas.translate(x, at.dy + (l.up(i) ? -31 : 31) * l.unit);
    canvas.scale(k);
    t.paint(canvas, Offset(-t.width / 2, -t.height / 2));
    canvas.restore();
    t.dispose();
  }

  void _shower(Canvas canvas, double s) {
    final l = layout;
    for (var k = 0; k < 22; k++) {
      final t = (s - k * 0.15) / 0.75;
      if (t <= 0 || t >= 1) continue;
      final from = Offset(l.size.width * (0.15 + 1.05 * pick(k, 1)), l.moons + (l.floor - l.moons) * 0.62 * pick(k * 3, 2));
      final way = const Offset(-0.80, 0.60) * (l.size.width * (0.35 + 0.25 * pick(k, 3)));
      final head = from + way * t;
      final tail = from + way * math.max(0.0, t - 0.28);
      final fade = math.sin(t * math.pi);
      canvas.drawLine(
        tail,
        head,
        Paint()
          ..shader = ui.Gradient.linear(tail, head, [const Color(0x00FFFFFF), const Color(0xFFFFF4D0).withValues(alpha: fade)])
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 2.4,
      );
      paintGlow(canvas, head, 10, _gold, 0.8 * fade);
    }
  }

  @override
  bool shouldRepaint(StarPainter old) => true;
}
