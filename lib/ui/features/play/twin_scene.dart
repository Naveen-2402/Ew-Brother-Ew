import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../domain/puzzles/ice_slide.dart' show Dir;
import '../../../domain/puzzles/twin_walkers.dart';
import 'game_scene.dart';

/// The drawn side of Twin Walkers: a fire spirit in a stone courtyard and a moon spirit in the pond
/// below it. The garden with its walls (shaders/twin_garden.frag, twin_piece.frag) is a still
/// picture; the light (twin_light.frag) and everything that moves are drawn over it.
/// [TwinStage] plays the moves; the rules are in domain/puzzles/twin_walkers.dart.

const _fire = Color(0xFFFF9A3C);
const _moon = Color(0xFF9AD4FF);

/// Where the two boards stand, in px.
class TwinLayout {
  TwinLayout({required this.size, required EdgeInsets padding, required int columns, required int rows}) {
    const gap = 34.0; // the shore, with the mirror rule on it
    unit = math.min(size.width, size.height * 0.62) / 360;
    final top = padding.top + 88; // status and tip
    final bottom = size.height - padding.bottom - 130; // arrows and buttons
    cell = math.min(math.min((size.width - 32) / columns, (bottom - top - gap) / (2 * rows)), 96).floorToDouble();
    final w = cell * columns;
    final h = cell * rows;
    final y = (top + bottom - 2 * h - gap) / 2;
    upper = Rect.fromLTWH((size.width - w) / 2, y, w, h);
    lower = upper.shift(Offset(0, h + gap));
    shore = upper.bottom + gap / 2;
    horizon = math.max(padding.top + 44, upper.top - 26 * unit);
  }

  final Size size;
  late final double unit;
  late final double cell;
  late final Rect upper;
  late final Rect lower;
  late final double shore;
  late final double horizon;

  /// The middle of a cell given in cells ((0, 0) = the first cell).
  Offset at(Offset cells, {required bool garden}) =>
      (garden ? upper : lower).topLeft + (cells + const Offset(0.5, 0.5)) * cell;
}

/// One spirit: where it is (in cells) and how it moves.
class TwinSpirit {
  TwinSpirit(this.at);

  Offset at;

  /// The way its tail blows.
  Offset lean = Offset.zero;
  Offset _leanSpeed = Offset.zero;
  Offset _from = Offset.zero;
  Offset _to = Offset.zero;
  double _t = 1; // of the step being played
  Offset _bump = Offset.zero;
  double _bumpT = 1; // of being held back

  void _go(Offset to) {
    _from = at;
    _to = to;
    _t = 0;
  }

  void _hold(Dir d) {
    _bump = Offset(d.dx.toDouble(), d.dy.toDouble());
    _bumpT = 0;
  }

  /// Where to draw it: pushed against the wall while held back.
  Offset get drawn => at + _bump * (0.15 * math.sin(math.pi * _bumpT));

  /// Flattened against the wall.
  Offset get squash {
    final s = 0.22 * math.sin(math.pi * _bumpT);
    return Offset(1 + (_bump.dx != 0 ? -s : s * 0.7), 1 + (_bump.dy != 0 ? -s : s * 0.7));
  }

  bool _step(double dt) {
    var moving = false;
    var speed = Offset.zero;
    if (_t < 1) {
      moving = true;
      _t = math.min(1, _t + dt / 0.17);
      final before = at;
      at = Offset.lerp(_from, _to, Curves.easeInOut.transform(_t))!;
      if (dt > 0) speed = (at - before) / dt;
    }
    if (_bumpT < 1) {
      moving = true;
      _bumpT = math.min(1, _bumpT + dt / 0.20);
    }
    final want = Offset((-speed.dx * 0.07).clamp(-0.6, 0.6), (-speed.dy * 0.07).clamp(-0.6, 0.6));
    _leanSpeed += ((want - lean) * 190 - _leanSpeed * 10) * dt;
    lean += _leanSpeed * dt;
    if (lean.distance > 0.004 || _leanSpeed.distance > 0.05) return true;
    lean = _leanSpeed = Offset.zero;
    return moving;
  }
}

/// An ember or a drop of light a spirit leaves behind.
class _Mote {
  _Mote(this.at, this.garden, this.n);

  final Offset at;
  final bool garden;
  final int n;
  double age = 0;

  static const life = 0.9;
}

/// What the two boards look like right now.
class TwinStage {
  TwinStage(this.boards, int top, int bottom)
      : fire = TwinSpirit(spot(boards, top)),
        moon = TwinSpirit(spot(boards, bottom));

  final TwinBoards boards;
  final TwinSpirit fire;
  final TwinSpirit moon;

  static Offset spot(TwinBoards b, int cell) => Offset((cell % b.width).toDouble(), (cell ~/ b.width).toDouble());

  /// 0 to 1: the spirits lighting up at the start.
  double shown = 0;

  /// Seconds since the win, or null.
  double? won;

  final _motes = <_Mote>[];
  int _made = 0;
  double _sinceMote = 0;
  VoidCallback? _done;

  /// Plays swipe [d]. The spirits go to [top] and [bottom]; one that stays is held back.
  /// [onDone]: when both have arrived.
  void play(int top, int bottom, Dir d, {VoidCallback? onDone}) {
    _go(fire, top, d);
    _go(moon, bottom, mirrored(d, boards.mirror));
    _done = onDone;
  }

  void _go(TwinSpirit s, int cell, Dir d) {
    final to = spot(boards, cell);
    // A quick swipe can come while the last step is still playing: that one just ends.
    final was = s._t < 1 ? s._to : s.at;
    if (to == was) {
      s._hold(d);
    } else {
      s._go(to);
    }
  }

  /// A pit ahead: both shiver on the spot.
  void refuse(Dir d) {
    fire._hold(d);
    moon._hold(mirrored(d, boards.mirror));
  }

  void celebrate() => won = 0;

  /// Puts both back (undo, restart).
  void place(int top, int bottom) {
    _done = null;
    won = null;
    fire._go(spot(boards, top));
    moon._go(spot(boards, bottom));
  }

  /// Returns whether anything is still moving.
  bool step(double dt) {
    final a = fire._step(dt);
    final b = moon._step(dt);
    var moving = a || b;
    if (fire._t < 1 || moon._t < 1) {
      _sinceMote += dt;
      if (_sinceMote > 0.022) {
        _sinceMote = 0;
        for (final s in [fire, moon]) {
          if (s._t < 1 && _motes.length < 70) _motes.add(_Mote(s.at, s == fire, _made++));
        }
      }
    } else if (_done != null) {
      final done = _done;
      _done = null;
      done?.call();
      moving = true;
    }
    for (final m in _motes) {
      m.age += dt;
    }
    _motes.removeWhere((m) => m.age > _Mote.life);
    if (shown < 1) {
      moving = true;
      shown = math.min(1, shown + dt / 0.4);
    }
    final w = won;
    if (w != null && w < 3.2) {
      moving = true;
      won = w + dt;
    }
    return moving || _motes.isNotEmpty;
  }
}

/// In the order of uKind in twin_piece.frag.
enum _Kind { wall, pit, ring, spirit }

/// Draws one thing in the middle of its cell with twin_piece.frag, or plainly without it.
void _piece(
  Canvas canvas,
  ui.FragmentShader? shader,
  double cell,
  _Kind kind,
  Offset at, {
  required bool garden,
  double seed = 0,
  double time = 0,
  Offset lean = Offset.zero,
  double power = 0,
  Offset scale = const Offset(1, 1),
}) {
  canvas.save();
  canvas.translate(at.dx, at.dy);
  canvas.scale(scale.dx, scale.dy);
  if (shader != null) {
    // The order of the uniforms in the shader file.
    shader
      ..setFloat(0, cell)
      ..setFloat(1, kind.index.toDouble())
      ..setFloat(2, garden ? 0 : 1)
      ..setFloat(3, seed)
      ..setFloat(4, time)
      ..setFloat(5, lean.dx)
      ..setFloat(6, lean.dy)
      ..setFloat(7, power);
    canvas.drawRect(Rect.fromCircle(center: Offset.zero, radius: cell * 0.75), Paint()..shader = shader);
  } else {
    final own = garden ? _fire : _moon;
    final line = Paint()
      ..color = own
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(2, cell * 0.07);
    switch (kind) {
      case _Kind.wall:
        final r = RRect.fromRectAndRadius(Rect.fromCircle(center: Offset.zero, radius: cell * 0.44), Radius.circular(cell * 0.12));
        canvas.drawRRect(r, Paint()..color = garden ? const Color(0xFF4A4250) : const Color(0xFF1C4A60));
        canvas.drawRRect(
          r.deflate(cell * 0.06).shift(Offset(0, -cell * 0.07)),
          Paint()..color = garden ? const Color(0xFF8A8294) : const Color(0xFF6FB4CC),
        );
      case _Kind.pit:
        canvas.drawCircle(Offset.zero, cell * 0.36, Paint()..color = const Color(0xFF05040A));
        canvas.drawCircle(Offset.zero, cell * 0.36, line..color = const Color(0xFFE0524A));
      case _Kind.ring:
        canvas.drawCircle(Offset.zero, cell * 0.38, Paint()..color = own.withValues(alpha: 0.12 + 0.25 * power));
        canvas.drawCircle(Offset.zero, cell * 0.38, line);
      case _Kind.spirit:
        canvas.drawCircle(Offset.zero, cell * 0.28, Paint()..color = own);
        canvas.drawCircle(Offset.zero, cell * 0.14, Paint()..color = const Color(0xFFFFF8E6));
    }
  }
  canvas.restore();
}

double _seed(int cell, bool garden) => ((cell * 73 + (garden ? 11 : 47)) % 97) / 97;

/// The garden and the pond with their walls, painted once (see StillPicture).
class TwinGardenPainter extends CustomPainter {
  TwinGardenPainter({required this.layout, required this.boards, required this.garden, required this.piece});

  final TwinLayout layout;
  final TwinBoards boards;
  final ui.FragmentShader? garden;
  final ui.FragmentShader? piece;

  @override
  void paint(Canvas canvas, Size size) {
    final l = layout;
    final s = garden;
    if (s != null) {
      // The order of the uniforms in the shader file.
      s
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, l.horizon)
        ..setFloat(3, l.shore)
        ..setFloat(4, l.upper.left)
        ..setFloat(5, l.upper.top)
        ..setFloat(6, l.upper.right)
        ..setFloat(7, l.upper.bottom)
        ..setFloat(8, l.lower.left)
        ..setFloat(9, l.lower.top)
        ..setFloat(10, l.lower.right)
        ..setFloat(11, l.lower.bottom)
        ..setFloat(12, l.cell);
      canvas.drawRect(Offset.zero & size, Paint()..shader = s);
    } else {
      canvas.drawRect(
        Rect.fromLTRB(0, 0, size.width, l.horizon),
        Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, l.horizon), const [Color(0xFF070715), Color(0xFF3A2A50)]),
      );
      canvas.drawRect(Rect.fromLTRB(0, l.horizon, size.width, l.shore), Paint()..color = const Color(0xFF15251F));
      canvas.drawRect(Rect.fromLTRB(0, l.shore, size.width, size.height), Paint()..color = const Color(0xFF0A1C36));
      for (final (board, slab) in [(l.upper, const Color(0xFF4A4050)), (l.lower, const Color(0xFF1B4660))]) {
        for (var y = 0; y < boards.height; y++) {
          for (var x = 0; x < boards.width; x++) {
            final r = Rect.fromLTWH(board.left + x * l.cell, board.top + y * l.cell, l.cell, l.cell).deflate(1.5);
            canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(l.cell * 0.1)), Paint()..color = slab);
          }
        }
      }
    }
    for (final top in const [true, false]) {
      final cells = top ? boards.top : boards.bottom;
      for (var i = 0; i < cells.length; i++) {
        final kind = switch (cells[i]) {
          TwinCell.wall => _Kind.wall,
          // The pond's whirlpools turn: they're drawn live.
          TwinCell.pit => top ? _Kind.pit : null,
          TwinCell.floor => null,
        };
        if (kind == null) continue;
        _piece(canvas, piece, l.cell, kind, l.at(TwinStage.spot(boards, i), garden: top), garden: top, seed: _seed(i, top));
      }
    }
  }

  @override
  bool shouldRepaint(TwinGardenPainter old) => false;
}

class TwinPainter extends CustomPainter {
  TwinPainter({
    required this.stage,
    required this.layout,
    required this.light,
    required this.piece,
    required this.hint,
    required this.time,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final TwinStage stage;
  final TwinLayout layout;
  final ui.FragmentShader? light;
  final ui.FragmentShader? piece;
  final Dir? hint;
  final double Function() time;

  @override
  void paint(Canvas canvas, Size size) {
    final l = layout;
    final cell = l.cell;
    final boards = stage.boards;
    final now = time() % 1000;
    final won = stage.won;
    final fire = l.at(stage.fire.drawn, garden: true);
    final moon = l.at(stage.moon.drawn, garden: false);
    final glow = Curves.easeOut.transform(stage.shown);
    // Up fast, then it settles on a calm glow.
    final power = won == null ? 0.0 : (won < 0.45 ? Curves.easeOut.transform(won / 0.45) : 0.45 + 0.55 * math.exp(-(won - 0.45) * 1.1));
    _light(canvas, size, fire + Offset(0, cell * 0.1), moon, glow, power, now);

    for (var i = 0; i < boards.bottom.length; i++) {
      if (boards.bottom[i] != TwinCell.pit) continue;
      _piece(canvas, piece, cell, _Kind.pit, l.at(TwinStage.spot(boards, i), garden: false), garden: false, seed: _seed(i, false), time: now);
    }
    for (final (ring, spirit, top) in [(boards.topRing, stage.fire, true), (boards.bottomRing, stage.moon, false)]) {
      final at = TwinStage.spot(boards, ring);
      final near = (1 - (spirit.at - at).distance * 1.6).clamp(0.0, 1.0);
      _piece(canvas, piece, cell, _Kind.ring, l.at(at, garden: top), garden: top, time: now, power: won == null ? near * 0.7 : 1);
    }
    final h = hint;
    if (h != null) {
      // Both ways at once: that's the whole game.
      paintChevrons(canvas, fire, h, cell, _fire, now);
      paintChevrons(canvas, moon, mirrored(h, boards.mirror), cell, _moon, now);
    }
    for (final m in stage._motes) {
      _mote(canvas, m);
    }
    final pop = Curves.easeOutBack.transform(stage.shown) * (won == null ? 1.0 : 1 + 0.16 * math.sin(math.min(won, 0.5) * math.pi * 2).abs());
    if (pop > 0) {
      for (final (s, at, top) in [(stage.fire, fire, true), (stage.moon, moon, false)]) {
        _piece(canvas, piece, cell, _Kind.spirit, at, garden: top, time: now, lean: s.lean, scale: s.squash * pop);
      }
    }
    if (won != null) {
      _burst(canvas, fire, won, garden: true);
      _burst(canvas, moon, won, garden: false);
    }
  }

  void _light(Canvas canvas, Size size, Offset fire, Offset moon, double glow, double power, double now) {
    final s = light;
    if (s == null) {
      paintGlow(canvas, fire, layout.cell * 2.8, _fire, 0.45 * glow);
      paintGlow(canvas, moon, layout.cell * 2.8, _moon, 0.45 * glow);
      if (power > 0) {
        canvas.drawLine(
          fire,
          moon,
          Paint()
            ..strokeWidth = layout.cell * 0.12
            ..shader = ui.Gradient.linear(fire, moon, [_fire.withValues(alpha: power), _moon.withValues(alpha: power)]),
        );
      }
      return;
    }
    // The order of the uniforms in the shader file.
    s
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, layout.shore)
      ..setFloat(3, layout.cell)
      ..setFloat(4, fire.dx)
      ..setFloat(5, fire.dy)
      ..setFloat(6, glow)
      ..setFloat(7, moon.dx)
      ..setFloat(8, moon.dy)
      ..setFloat(9, glow)
      ..setFloat(10, now)
      ..setFloat(11, power);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = s,
    );
  }

  /// Embers float up; drops of moonlight sink.
  void _mote(Canvas canvas, _Mote m) {
    final cell = layout.cell;
    final t = m.age / _Mote.life;
    if (t >= 1) return;
    final way = m.garden ? -1.0 : 1.0;
    final at = layout.at(m.at, garden: m.garden) +
        Offset(
          (pick(m.n, 1) - 0.5) * 0.34 + 0.10 * math.sin(t * 5 + m.n),
          (pick(m.n, 2) - 0.5) * 0.24 + way * (0.10 + 0.50 * pick(m.n, 3)) * t,
        ) *
            cell;
    final r = cell * (0.02 + 0.035 * pick(m.n, 4)) * (1 - 0.5 * t);
    final c = m.garden ? _fire : _moon;
    paintGlow(canvas, at, r * 3.5, c, 0.5 * (1 - t));
    canvas.drawCircle(at, r, Paint()..color = Color.lerp(c, Colors.white, 0.55)!.withValues(alpha: 1 - t));
  }

  void _burst(Canvas canvas, Offset at, double age, {required bool garden}) {
    final cell = layout.cell;
    final c = garden ? _fire : _moon;
    for (final late in const [0.0, 0.18]) {
      final k = ((age - late) / 0.9).clamp(0.0, 1.0);
      if (k <= 0 || k >= 1) continue;
      final w = cell * 4.6 * Curves.easeOut.transform(k);
      canvas.drawOval(
        Rect.fromCenter(center: at, width: w, height: w * 0.8),
        Paint()
          ..blendMode = BlendMode.plus
          ..color = c.withValues(alpha: 0.6 * (1 - k))
          ..style = PaintingStyle.stroke
          ..strokeWidth = cell * 0.13 * (1 - k) + 0.6,
      );
    }
    for (var k = 0; k < 26; k++) {
      final t = (age - pick(k, 1) * 0.6) / 1.7;
      if (t <= 0 || t >= 1) continue;
      final a = pick(k, 2) * math.pi * 2;
      final d = cell * (0.4 + 1.9 * pick(k, 3)) * Curves.easeOut.transform(t);
      final p = at + Offset(math.cos(a) * d, math.sin(a) * d * 0.7 + (garden ? -1 : 1) * cell * 0.9 * t);
      final fade = math.min(1.0, 3 * (1 - t)) * (0.65 + 0.35 * math.sin(age * 16 + k));
      final r = cell * (0.022 + 0.03 * pick(k, 4));
      paintGlow(canvas, p, r * 3.6, c, 0.5 * fade);
      canvas.drawCircle(p, r, Paint()..color = Color.lerp(c, Colors.white, 0.6)!.withValues(alpha: fade.clamp(0.0, 1.0)));
    }
  }

  @override
  bool shouldRepaint(TwinPainter old) => true;
}
