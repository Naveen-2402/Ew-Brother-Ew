import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import 'game_scene.dart';

/// The drawn side of Towers: building lots at the edge of town in the blue hour. Buildings rise out
/// of the ground when you place them; when the town is right, its windows light up in a wave.
/// The ground (shaders/town_ground.frag) is a still picture; buildings (tower.frag), signs and
/// pencil marks are drawn over it. The rules are in domain/puzzles/towers.dart.

const _gold = Color(0xFFFFC95C);
const _cream = Color(0xFFFFF6E6);

/// Where the lots and the signs stand, in px.
class TownLayout {
  TownLayout({required this.size, required EdgeInsets padding, required this.n}) {
    unit = math.min(size.width, size.height * 0.62) / 360;
    final top = padding.top + 84; // status and tip
    final bottom = size.height - padding.bottom - 130; // number keys and buttons
    // The lots, a sign on every side, and room above for the roofs of the back row.
    cell = math.min(math.min((size.width - 12) / (n + 1.75), (bottom - top) / (n + 2.3)), 96).floorToDouble();
    final w = cell * n;
    lots = Rect.fromLTWH((size.width - w) / 2, top + (bottom - top - cell * (n + 2.3)) / 2 + cell * 1.4, w, w);
    horizon = math.max(padding.top + 40, lots.top - cell * 1.35);
  }

  final Size size;
  final int n;
  late final double unit;
  late final double cell;
  late final Rect lots;
  late final double horizon;

  /// The middle of lot [i].
  Offset lot(int i) => lots.topLeft + Offset(i % n + 0.5, i ~/ n + 0.5) * cell;

  /// The middle of sign [i], in the order of TowersPuzzle.clues.
  Offset sign(int i) {
    final k = (i % n + 0.5) * cell;
    return switch (i ~/ n) {
      0 => Offset(lots.left + k, lots.top - cell * 0.92),
      1 => Offset(lots.right + cell * 0.5, lots.top + k),
      2 => Offset(lots.left + k, lots.bottom + cell * 0.5),
      _ => Offset(lots.left - cell * 0.5, lots.top + k),
    };
  }

  /// How high the front of a building with [floors] is, in cells.
  static double rise(int floors) => floors == 0 ? 0 : 0.10 + 0.085 * floors;

  /// Middle of a roof above the middle of its lot, in cells (matches tower.frag).
  static double roof(double rise) => 0.365 - rise - 0.275;

  /// What a finger can hit for lot [i] with [floors] on it: the lot and the whole building.
  Rect touch(int i, int floors) {
    final m = lot(i);
    final up = floors == 0 ? 0.5 : math.max(0.5, 0.275 - roof(rise(floors)));
    return Rect.fromLTRB(m.dx - cell / 2, m.dy - cell * up, m.dx + cell / 2, m.dy + cell / 2);
  }
}

/// One lot.
class _Lot {
  int floors = 0; // what stands there now
  int next = 0; // what should
  double grown = 0; // 0 in the ground, 1 complete
  double lit = 0;
  double pick = 0;
  double bad = 0;
  double dust = 1; // 0 to 1: the cloud of a building landing
}

/// What the town looks like right now.
class TownStage {
  TownStage(this.n) : _lots = [for (var i = 0; i < n * n; i++) _Lot()];

  final int n;
  final List<_Lot> _lots;

  int? selected;
  Set<int> clashes = const {};

  /// Seconds since the win, or null.
  double? won;

  /// Shows [grid]; changed lots sink and rise again. [atOnce]: a new level, all rise together.
  void set(List<int> grid, {bool atOnce = false}) {
    won = null;
    for (var i = 0; i < _lots.length; i++) {
      final l = _lots[i]..next = grid[i];
      if (!atOnce) continue;
      l
        ..floors = grid[i]
        ..grown = 0;
    }
  }

  void celebrate() => won = 0;

  /// When the lights reach lot [i]: they start in the middle of town.
  double _delay(int i) {
    final m = (n - 1) / 2;
    return 0.35 + 0.17 * Offset(i % n - m, i ~/ n - m).distance;
  }

  /// Returns whether anything is still moving.
  bool step(double dt) {
    var moving = false;
    double to(double v, double goal, double seconds) {
      if (v == goal) return v;
      moving = true;
      return goal > v ? math.min(goal, v + dt / seconds) : math.max(goal, v - dt / seconds);
    }

    final w = won;
    for (var i = 0; i < _lots.length; i++) {
      final l = _lots[i];
      if (l.floors != l.next) {
        l.grown = to(l.grown, 0, 0.12);
        if (l.grown == 0 || l.floors == 0) {
          l
            ..floors = l.next
            ..grown = 0
            ..dust = l.next == 0 ? 1 : 0;
          moving = true;
        }
      } else if (l.floors != 0) {
        l.grown = to(l.grown, 1, 0.20 + 0.03 * l.floors);
      }
      l.dust = to(l.dust, 1, 0.6);
      l.pick = to(l.pick, selected == i ? 1 : 0, 0.12);
      l.bad = to(l.bad, clashes.contains(i) ? 1 : 0, 0.18);
      l.lit = to(l.lit, w != null && w > _delay(i) ? 1 : 0, 0.7);
    }
    if (w != null && w < 6) {
      moving = true;
      won = w + dt;
    }
    return moving;
  }
}

/// The square and the sky, painted once (see StillPicture).
class TownGroundPainter extends CustomPainter {
  TownGroundPainter({required this.layout, required this.ground});

  final TownLayout layout;
  final ui.FragmentShader? ground;

  @override
  void paint(Canvas canvas, Size size) {
    final l = layout;
    final s = ground;
    if (s != null) {
      // The order of the uniforms in the shader file.
      s
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, l.horizon)
        ..setFloat(3, l.lots.left)
        ..setFloat(4, l.lots.top)
        ..setFloat(5, l.lots.right)
        ..setFloat(6, l.lots.bottom)
        ..setFloat(7, l.cell);
      canvas.drawRect(Offset.zero & size, Paint()..shader = s);
      return;
    }
    canvas.drawRect(
      Rect.fromLTRB(0, 0, size.width, l.horizon),
      Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, l.horizon), const [Color(0xFF0A0F2A), Color(0xFF9A5468)]),
    );
    canvas.drawRect(Rect.fromLTRB(0, l.horizon, size.width, size.height), Paint()..color = const Color(0xFF16232A));
    canvas.drawRRect(
      RRect.fromRectAndRadius(l.lots.inflate(l.cell * 0.93), Radius.circular(l.cell * 0.34)),
      Paint()..color = const Color(0xFF2C2A3C),
    );
    for (var i = 0; i < l.n * l.n; i++) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCircle(center: l.lot(i), radius: l.cell * 0.44), Radius.circular(l.cell * 0.1)),
        Paint()..color = const Color(0xFF263834),
      );
    }
  }

  @override
  bool shouldRepaint(TownGroundPainter old) => false;
}

class TownPainter extends CustomPainter {
  TownPainter({
    required this.stage,
    required this.layout,
    required this.clues,
    required this.clueState,
    required this.givens,
    required this.notes,
    required this.tower,
    required this.time,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final TownStage stage;
  final TownLayout layout;
  final List<int> clues;

  /// Per sign: null while its line isn't full, else whether it's right.
  final List<bool?> clueState;
  final List<int> givens;
  final List<int> notes;
  final ui.FragmentShader? tower;
  final double Function() time;

  @override
  void paint(Canvas canvas, Size size) {
    final l = layout;
    final cell = l.cell;
    final now = time() % 1000;
    final won = stage.won;
    _line(canvas);
    for (var i = 0; i < clues.length; i++) {
      if (clues[i] != 0) _sign(canvas, i);
    }
    // Back row first, so a tall building stands in front of what's behind it.
    for (var i = 0; i < stage._lots.length; i++) {
      final lot = stage._lots[i];
      final at = l.lot(i);
      if (lot.lit > 0) {
        final flicker = 0.92 + 0.08 * math.sin(now * 3 + i * 1.7);
        paintGlow(canvas, at + Offset(0, cell * 0.32), cell * 1.15, const Color(0xFFFFA646), 0.42 * lot.lit * flicker);
      }
      if (lot.floors == 0) {
        _empty(canvas, i, lot, at);
      } else {
        _building(canvas, i, lot, at);
      }
      if (lot.dust < 1) _dust(canvas, at, lot.dust);
    }
    if (won != null) _lanterns(canvas, won);
  }

  /// The row and column of the chosen lot, lit on the ground.
  void _line(Canvas canvas) {
    final s = stage.selected;
    if (s == null) return;
    final l = layout;
    final paint = Paint()
      ..blendMode = BlendMode.plus
      ..color = _gold.withValues(alpha: 0.13);
    final m = l.lot(s);
    final row = Rect.fromLTRB(l.lots.left, m.dy - l.cell / 2, l.lots.right, m.dy + l.cell / 2);
    final column = Rect.fromLTRB(m.dx - l.cell / 2, l.lots.top, m.dx + l.cell / 2, l.lots.bottom);
    canvas.drawPath(
      Path.combine(PathOperation.union, Path()..addRect(row), Path()..addRect(column)),
      paint,
    );
  }

  /// A round enamel sign. It lights up green or red once its line is full.
  void _sign(Canvas canvas, int i) {
    final cell = layout.cell;
    final at = layout.sign(i);
    final ok = clueState[i];
    final r = cell * 0.275;
    final edge = switch (ok) { null => const Color(0xFF9C94C4), true => const Color(0xFF7CEB88), false => const Color(0xFFFF6B5E) };
    final face = switch (ok) { null => const Color(0xF01B1A30), true => const Color(0xF0123A26), false => const Color(0xF04A1518) };
    canvas.drawCircle(at + Offset(0, cell * 0.05), r * 1.06, Paint()..color = const Color(0x80000010));
    if (ok != null) paintGlow(canvas, at, r * 2.3, edge, 0.42);
    canvas.drawCircle(at, r, Paint()..color = face);
    canvas.drawCircle(
      at,
      r - cell * 0.02,
      Paint()
        ..color = edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.4, cell * 0.032),
    );
    _text(canvas, '${clues[i]}', at, cell * 0.33, 760, ok == null ? const Color(0xFFF0E6D8) : Color.lerp(edge, Colors.white, 0.45)!);
  }

  void _empty(Canvas canvas, int i, _Lot lot, Offset at) {
    final cell = layout.cell;
    if (lot.pick > 0) {
      final r = RRect.fromRectAndRadius(Rect.fromCircle(center: at, radius: cell * 0.43), Radius.circular(cell * 0.10));
      paintGlow(canvas, at, cell * 0.85, _gold, 0.30 * lot.pick);
      canvas.drawRRect(r, Paint()..color = _gold.withValues(alpha: 0.12 * lot.pick));
      canvas.drawRRect(
        r,
        Paint()
          ..color = _gold.withValues(alpha: lot.pick)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(2, cell * 0.045),
      );
    }
    final mask = notes[i];
    if (mask == 0) return;
    // Pencil marks sit high on the lot: a tall building in front can hide its lower half.
    final n = layout.n;
    final per = n <= 4 ? 2 : 3;
    for (var v = 1; v <= n; v++) {
      if ((mask & (1 << v)) == 0) continue;
      final x = ((v - 1) % per - (per - 1) / 2) * cell * 0.76 / per;
      final y = -0.29 * cell + ((v - 1) ~/ per) * cell * 0.25;
      _text(canvas, '$v', at + Offset(x, y), cell * 0.225, 720, const Color(0xFFE8E2F6));
    }
  }

  void _building(Canvas canvas, int i, _Lot lot, Offset at) {
    final cell = layout.cell;
    final rise = TownLayout.rise(lot.floors) * Curves.easeOutBack.transform(lot.grown);
    final given = givens[i] != 0;
    final s = tower;
    canvas.save();
    canvas.translate(at.dx, at.dy);
    final roof = Offset(0, TownLayout.roof(rise) * cell);
    if (s != null) {
      // The order of the uniforms in the shader file.
      s
        ..setFloat(0, cell)
        ..setFloat(1, math.max(0, rise))
        ..setFloat(2, lot.floors.toDouble())
        ..setFloat(3, pick(i, 5))
        ..setFloat(4, lot.lit)
        ..setFloat(5, lot.pick)
        ..setFloat(6, lot.bad)
        ..setFloat(7, given ? 1 : 0);
      canvas.drawRect(Rect.fromLTRB(-cell * 0.66, roof.dy - cell * 0.56, cell * 0.66, cell * 0.62), Paint()..shader = s);
    } else {
      const walls = [Color(0xFFD4A36E), Color(0xFFCC7857), Color(0xFFB05763), Color(0xFF805C99), Color(0xFF4D66AD), Color(0xFF2B7D8F)];
      final wall = walls[(lot.floors - 1) % walls.length];
      canvas.drawRect(Rect.fromLTRB(-cell * 0.375, roof.dy, cell * 0.375, cell * 0.365), Paint()..color = Color.lerp(wall, Colors.black, 0.35)!);
      final top = RRect.fromRectAndRadius(Rect.fromCenter(center: roof, width: cell * 0.78, height: cell * 0.55), Radius.circular(cell * 0.03));
      canvas.drawRRect(top, Paint()..color = Color.lerp(Color.lerp(wall, Colors.black, 0.72), const Color(0xFF7A1A20), lot.bad)!);
      canvas.drawRRect(
        top,
        Paint()
          ..color = lot.pick > 0 || given ? _gold : wall
          ..style = PaintingStyle.stroke
          ..strokeWidth = cell * (0.05 + 0.03 * lot.pick),
      );
    }
    if (lot.grown > 0.35) {
      final show = ((lot.grown - 0.35) / 0.4).clamp(0.0, 1.0);
      // The puzzle's own numbers are heavier and golden; yours are white.
      final color = lot.bad > 0.5 ? const Color(0xFFFFD8D2) : (given ? const Color(0xFFFFE3A3) : _cream);
      _text(canvas, '${lot.floors}', roof, cell * 0.40, given ? 840 : 680, color.withValues(alpha: show));
    }
    canvas.restore();
  }

  void _dust(Canvas canvas, Offset at, double t) {
    final cell = layout.cell;
    for (var k = 0; k < 10; k++) {
      final side = k.isEven ? -1.0 : 1.0;
      final x = side * (0.30 + (0.12 + 0.24 * pick(k, 2)) * Curves.easeOut.transform(t));
      final p = at + Offset(x, 0.36 - (0.05 + 0.14 * pick(k, 3)) * t) * cell;
      canvas.drawCircle(p, cell * (0.05 + 0.08 * pick(k, 4)) * (0.6 + 0.8 * t), Paint()..color = const Color(0xFFCFC2C8).withValues(alpha: 0.34 * (1 - t)));
    }
  }

  /// Paper lanterns let go over the lit town.
  void _lanterns(Canvas canvas, double age) {
    final u = layout.unit;
    for (var k = 0; k < 16; k++) {
      final t = (age - 0.7 - pick(k, 1) * 1.6) / 3.6;
      if (t <= 0 || t >= 1) continue;
      final from = Offset(layout.lots.left + layout.lots.width * pick(k, 2), layout.lots.bottom - layout.lots.height * 0.8 * pick(k, 3));
      final at = from + Offset(math.sin(age * 0.9 + k) * 12 * u, -(from.dy + 40 * u) * Curves.easeIn.transform(t));
      final s = (7 + 6 * pick(k, 4)) * u;
      final fade = math.min(1.0, t * 8) * math.min(1.0, (1 - t) * 4);
      paintGlow(canvas, at, s * 3.4, const Color(0xFFFFA040), 0.50 * fade);
      final body = Path()
        ..moveTo(at.dx - s * 0.62, at.dy + s)
        ..quadraticBezierTo(at.dx - s * 1.15, at.dy - s * 0.9, at.dx, at.dy - s * 1.1)
        ..quadraticBezierTo(at.dx + s * 1.15, at.dy - s * 0.9, at.dx + s * 0.62, at.dy + s)
        ..close();
      canvas.drawPath(
        body,
        Paint()
          ..shader = ui.Gradient.linear(at + Offset(0, s), at - Offset(0, s * 1.1), [
            const Color(0xFFFFF0B8).withValues(alpha: fade),
            const Color(0xFFE8602C).withValues(alpha: fade),
          ]),
      );
    }
  }

  void _text(Canvas canvas, String text, Offset at, double size, double weight, Color color) {
    final t = TextPainter(
      text: TextSpan(
        text: text,
        style: ewText(size, weight, color: color).copyWith(shadows: [Shadow(color: Color.fromRGBO(0, 0, 12, 0.7 * color.a), blurRadius: size * 0.16)]),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    t.paint(canvas, at - Offset(t.width / 2, t.height / 2));
    t.dispose();
  }

  @override
  bool shouldRepaint(TownPainter old) => true;
}
