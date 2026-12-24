import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../domain/puzzles/ice_slide.dart';

/// The drawn side of Ice Slide: a lantern on runners gliding over a frozen lake at night. The lake
/// with its boulders and snow (shaders/frozen_lake.frag, ice_piece.frag) is a still picture; the
/// aurora and the lantern's light (ice_light.frag) and everything that moves are drawn over it.
/// [IceStage] plays the moves; the rules are in domain/puzzles/ice_slide.dart.

const _warm = Color(0xFFFFB547);

/// Where the board stands, in px.
class IceLayout {
  IceLayout({required this.size, required EdgeInsets padding, required int columns, required int rows}) {
    unit = math.min(size.width, size.height * 0.62) / 360;
    final top = padding.top + 88; // status and tip
    final bottom = size.height - padding.bottom - 130; // arrows and buttons
    cell = math.min(math.min((size.width - 32) / columns, (bottom - top) / rows), 96).floorToDouble();
    board = Rect.fromCenter(
      center: Offset(size.width / 2, (top + bottom) / 2),
      width: cell * columns,
      height: cell * rows,
    );
    horizon = math.max(padding.top + 44, board.top - 26 * unit);
  }

  final Size size;
  late final double unit;
  late final double cell;
  late final Rect board;

  /// The far shore.
  late final double horizon;

  /// The middle of a cell given in cells ((0, 0) = the first cell).
  Offset at(Offset cells) => board.topLeft + (cells + const Offset(0.5, 0.5)) * cell;
}

/// A puff of snow, a splash or the sparks of a win, at a place in cells.
class _Burst {
  _Burst(this.kind, this.at, this.dir);

  final _BurstKind kind;
  final Offset at;
  final Offset dir;
  double age = 0;
}

enum _BurstKind {
  snow(0.6),
  water(0.9),
  win(2.6);

  const _BurstKind(this.life);

  final double life;
}

/// What the board looks like right now.
class IceStage {
  IceStage(this.board, this.start) : at = _spot(board, start);

  final IceBoard board;
  final int start;

  static Offset _spot(IceBoard b, int cell) => Offset((cell % b.width).toDouble(), (cell ~/ b.width).toDouble());

  /// The lantern, in cells, and how its top leans.
  Offset at;
  Offset lean = Offset.zero;
  Offset _leanSpeed = Offset.zero;

  /// 0 to 1: the lantern fading in at its place, and sinking into a hole.
  double shown = 0;
  double sunk = 0;

  /// Seconds since the win, or null.
  double? won;

  /// Lines the runners left, oldest first.
  final scratches = <List<Offset>>[];

  /// How far each cracked cell has broken open, 0 to 1 (index as in [IceBoard.cracks]).
  late final List<double> open = List.filled(board.cracks.length, 0);
  int _broken = 0;

  final _bursts = <_Burst>[];

  // The slide being played: every cell on the way, seconds, and the cracks that give way.
  List<Offset> _path = const [];
  double _t = 0;
  double _length = 1;
  Dir _last = Dir.up;
  final _breaks = <(double, int)>[];
  VoidCallback? _done;
  VoidCallback? _onCrack;

  /// Seconds a slide over [cells] cells takes.
  static double seconds(int cells) => (0.075 * cells).clamp(0.14, 0.90);

  /// Plays a slide from [from] to [end] with the cracks in [broken] already gone.
  void slide(int from, SlideEnd end, Dir dir, int broken, {VoidCallback? onCrack, required VoidCallback onDone}) {
    final stops = [from, ...end.via, end.cell];
    final path = [_spot(board, from)];
    for (var i = 1; i < stops.length; i++) {
      final to = _spot(board, stops[i]);
      while ((path.last - to).distance > 0.5) {
        final d = to - path.last;
        path.add(path.last + Offset(d.dx.sign, d.dy.sign));
      }
    }
    _path = path;
    _t = 0;
    _length = seconds(path.length - 1);
    if (path.length > 1) {
      final d = path.last - path[path.length - 2];
      _last = Dir.values.firstWhere((e) => e.dx == d.dx && e.dy == d.dy, orElse: () => dir);
    }
    _breaks.clear();
    for (var i = 0; i < board.cracks.length; i++) {
      if ((end.broken & ~broken & (1 << i)) == 0) continue;
      final on = path.indexOf(_spot(board, board.cracks[i]));
      _breaks.add((math.max(on, 0) + 0.6, i));
    }
    _breaks.sort((a, b) => a.$1.compareTo(b.$1));
    _onCrack = onCrack;
    _done = onDone;
    scratches.add([path.first]);
    if (scratches.length > 14) scratches.removeAt(0);
  }

  /// The lantern sinks where it is; [onDone] once it's gone.
  void fall(VoidCallback onDone) {
    sunk = 0.001;
    _done = onDone;
    _bursts.add(_Burst(_BurstKind.water, at, Offset.zero));
  }

  void celebrate() {
    won = 0;
    _bursts.add(_Burst(_BurstKind.win, at, Offset.zero));
  }

  /// Puts the lantern on [cell]: glides there (undo), or appears there fresh ([clean]: with the
  /// scratches gone too).
  void place(int cell, int broken, {bool glide = false, bool clean = false}) {
    _done = null;
    _broken = broken;
    _breaks.clear();
    won = null;
    sunk = 0;
    if (scratches.isNotEmpty) scratches.removeLast();
    if (clean) scratches.clear();
    if (glide) {
      _path = [at, _spot(board, cell)];
      _t = 0;
      _length = 0.18;
      return;
    }
    _path = const [];
    at = _spot(board, cell);
    lean = _leanSpeed = Offset.zero;
    shown = 0;
  }

  /// Returns whether anything is still moving.
  bool step(double dt) {
    var moving = false;
    var speed = Offset.zero;
    if (_path.isNotEmpty) {
      moving = true;
      _t += dt;
      final n = _path.length - 1;
      final k = (_t / _length).clamp(0.0, 1.0);
      final s = const Cubic(0.30, 0.20, 0.62, 1).transform(k) * n;
      final i = math.min(s.floor(), n - 1);
      final before = at;
      at = n == 0 ? _path.first : Offset.lerp(_path[i], _path[i + 1], s - i)!;
      if (dt > 0) speed = (at - before) / dt;
      if (_done != null && scratches.isNotEmpty) {
        final line = scratches.last;
        // Corners first, so a turn stays sharp.
        for (var c = line.length; c <= i; c++) {
          line.add(_path[c]);
        }
      }
      while (_breaks.isNotEmpty && s >= _breaks.first.$1) {
        final (_, crack) = _breaks.removeAt(0);
        _broken |= 1 << crack;
        _bursts.add(_Burst(_BurstKind.water, _spot(board, board.cracks[crack]), Offset.zero));
        _onCrack?.call();
      }
      if (k >= 1) {
        for (final (_, crack) in _breaks) {
          _broken |= 1 << crack;
        }
        _breaks.clear();
        final slid = _done != null;
        if (slid && scratches.isNotEmpty) scratches.last.add(_path.last);
        _path = const [];
        if (slid) {
          _bursts.add(_Burst(_BurstKind.snow, at, Offset(_last.dx.toDouble(), _last.dy.toDouble())));
          final done = _done;
          _done = null;
          done?.call();
        }
      }
    } else if (sunk > 0 && sunk < 1) {
      moving = true;
      sunk = math.min(1, sunk + dt / 0.55);
      if (sunk >= 1) {
        final done = _done;
        _done = null;
        done?.call();
      }
    }
    if (shown < 1) {
      moving = true;
      shown = math.min(1, shown + dt / 0.35);
    }
    // The body lags behind the runners and swings when they stop.
    final want = Offset((-speed.dx * 0.05).clamp(-0.65, 0.65), (-speed.dy * 0.05).clamp(-0.65, 0.65));
    _leanSpeed += ((want - lean) * 210 - _leanSpeed * 9) * dt;
    lean += _leanSpeed * dt;
    if (lean.distance > 0.004 || _leanSpeed.distance > 0.05) {
      moving = true;
    } else {
      lean = _leanSpeed = Offset.zero;
    }
    for (var i = 0; i < open.length; i++) {
      final to = (_broken & (1 << i)) != 0 ? 1.0 : 0.0;
      if (open[i] == to) continue;
      moving = true;
      open[i] = to > open[i] ? math.min(1, open[i] + dt / 0.22) : math.max(0, open[i] - dt / 0.35);
    }
    for (final b in _bursts) {
      b.age += dt;
    }
    _bursts.removeWhere((b) => b.age > b.kind.life);
    final w = won;
    if (w != null && w < 3) {
      moving = true;
      won = w + dt;
    }
    return moving || _bursts.isNotEmpty;
  }
}

/// In the order of uKind in ice_piece.frag.
enum _Kind { rock, snow, hole, crack, arrow, lantern, flag }

/// Draws one thing in the middle of its cell with ice_piece.frag, or plainly without it.
void _piece(
  Canvas canvas,
  ui.FragmentShader? shader,
  double cell,
  _Kind kind,
  Offset at, {
  double seed = 0,
  double time = 0,
  Offset dir = Offset.zero,
  double open = 1,
  double scale = 1,
}) {
  canvas.save();
  canvas.translate(at.dx, at.dy);
  if (scale != 1) canvas.scale(scale);
  if (shader != null) {
    // The order of the uniforms in the shader file.
    shader
      ..setFloat(0, cell)
      ..setFloat(1, kind.index.toDouble())
      ..setFloat(2, seed)
      ..setFloat(3, time)
      ..setFloat(4, dir.dx)
      ..setFloat(5, dir.dy)
      ..setFloat(6, open);
    canvas.drawRect(Rect.fromCircle(center: Offset.zero, radius: cell * 0.8), Paint()..shader = shader);
  } else {
    _plain(canvas, cell, kind, dir, open);
  }
  canvas.restore();
}

void _plain(Canvas canvas, double cell, _Kind kind, Offset dir, double open) {
  Paint fill(int c) => Paint()..color = Color(c);
  Paint line(int c, double w) => Paint()
    ..color = Color(c)
    ..style = PaintingStyle.stroke
    ..strokeWidth = math.max(1.5, cell * w)
    ..strokeCap = StrokeCap.round;
  Offset p(double x, double y) => Offset(x, y) * cell;
  final box = RRect.fromRectAndRadius(Rect.fromCircle(center: Offset.zero, radius: cell * 0.42), Radius.circular(cell * 0.2));
  switch (kind) {
    case _Kind.rock:
      canvas.drawRRect(box, fill(0xFF6C7288));
      canvas.drawRRect(box.deflate(cell * 0.1).shift(p(0, -0.06)), fill(0xFFD5DEEE));
    case _Kind.snow:
      canvas.drawRRect(box, fill(0xFFE6EEF9));
    case _Kind.hole:
      canvas.drawCircle(Offset.zero, cell * 0.36 * open, fill(0xFF030B16));
      canvas.drawCircle(Offset.zero, cell * 0.36 * open, line(0xFF9BD8EA, 0.05));
    case _Kind.crack:
      for (final a in const [0.4, 1.7, 2.6, 4.0, 5.3]) {
        canvas.drawLine(Offset.zero, p(math.cos(a) * 0.4, math.sin(a) * 0.4), line(0xFFE4F4FF, 0.04));
      }
    case _Kind.arrow:
      canvas.rotate(math.atan2(dir.dy, dir.dx));
      for (final x in const [-0.15, 0.1]) {
        canvas.drawPath(
          Path()
            ..moveTo(cell * (x - 0.1), -cell * 0.22)
            ..lineTo(cell * (x + 0.12), 0)
            ..lineTo(cell * (x - 0.1), cell * 0.22),
          line(0xFFF58BB0, 0.09),
        );
      }
    case _Kind.lantern:
      canvas.drawCircle(Offset.zero, cell * 0.3, fill(0xFFFFB547));
      canvas.drawCircle(Offset.zero, cell * 0.14, fill(0xFFFFF3D0));
    case _Kind.flag:
      canvas.drawCircle(p(0, 0.1), cell * 0.38, line(0xFF8CF29A, 0.05));
      canvas.drawLine(p(-0.14, 0.24), p(-0.14, -0.42), line(0xFFE8D2A8, 0.05));
      canvas.drawPath(Path()..addPolygon([p(-0.12, -0.42), p(0.32, -0.27), p(-0.12, -0.12)], true), fill(0xFF7CEB88));
  }
}

double _seed(int cell) => ((cell * 73 + 11) % 97) / 97;

/// The lake, its boulders and its snow, painted once (see StillPicture).
class FrozenLakePainter extends CustomPainter {
  FrozenLakePainter({required this.layout, required this.board, required this.lake, required this.piece});

  final IceLayout layout;
  final IceBoard board;
  final ui.FragmentShader? lake;
  final ui.FragmentShader? piece;

  @override
  void paint(Canvas canvas, Size size) {
    final l = layout;
    final s = lake;
    if (s != null) {
      // The order of the uniforms in the shader file.
      s
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, l.horizon)
        ..setFloat(3, l.board.left)
        ..setFloat(4, l.board.top)
        ..setFloat(5, l.board.right)
        ..setFloat(6, l.board.bottom)
        ..setFloat(7, l.cell);
      canvas.drawRect(Offset.zero & size, Paint()..shader = s);
    } else {
      canvas.drawRect(
        Offset.zero & size,
        Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, l.horizon), const [Color(0xFF060A18), Color(0xFF17324A)]),
      );
      canvas.drawRect(Rect.fromLTRB(0, l.horizon, size.width, size.height), Paint()..color = const Color(0xFF33466A));
      canvas.drawRRect(RRect.fromRectAndRadius(l.board.inflate(4), const Radius.circular(12)), Paint()..color = const Color(0xFF12374E));
      final grid = Paint()..color = const Color(0x40A8D4E8);
      for (var x = 1; x < board.width; x++) {
        canvas.drawLine(l.board.topLeft + Offset(x * l.cell, 0), l.board.bottomLeft + Offset(x * l.cell, 0), grid);
      }
      for (var y = 1; y < board.height; y++) {
        canvas.drawLine(l.board.topLeft + Offset(0, y * l.cell), l.board.topRight + Offset(0, y * l.cell), grid);
      }
    }
    for (var i = 0; i < board.tiles.length; i++) {
      final kind = switch (board.tiles[i]) { Tile.rock => _Kind.rock, Tile.snow => _Kind.snow, _ => null };
      if (kind != null) _piece(canvas, piece, l.cell, kind, l.at(IceStage._spot(board, i)), seed: _seed(i));
    }
  }

  @override
  bool shouldRepaint(FrozenLakePainter old) => false;
}

class IcePainter extends CustomPainter {
  IcePainter({
    required this.stage,
    required this.layout,
    required this.light,
    required this.piece,
    required this.hint,
    required this.time,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final IceStage stage;
  final IceLayout layout;
  final ui.FragmentShader? light;
  final ui.FragmentShader? piece;
  final Dir? hint;
  final double Function() time;

  @override
  void paint(Canvas canvas, Size size) {
    final l = layout;
    final cell = l.cell;
    final board = stage.board;
    final now = time() % 1000;
    final lamp = l.at(stage.at);
    final glow = stage.shown * (1 - stage.sunk);
    final won = stage.won;
    _light(canvas, size, lamp + Offset(0, cell * 0.12), glow, won == null ? 0 : _surge(won), now);
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(l.board.inflate(2), Radius.circular(7 * l.unit)));
    _shadows(canvas, glow);
    _scratches(canvas);
    canvas.restore();
    for (var i = 0; i < board.tiles.length; i++) {
      final t = board.tiles[i];
      final at = l.at(IceStage._spot(board, i));
      final dir = arrowDir(t);
      if (t == Tile.hole) _piece(canvas, piece, cell, _Kind.hole, at, seed: _seed(i), time: now);
      if (dir != null) {
        _piece(canvas, piece, cell, _Kind.arrow, at, time: now, dir: Offset(dir.dx.toDouble(), dir.dy.toDouble()));
      }
    }
    for (var i = 0; i < board.cracks.length; i++) {
      final at = l.at(IceStage._spot(board, board.cracks[i]));
      final open = stage.open[i];
      if (open < 1) _piece(canvas, piece, cell, _Kind.crack, at, seed: _seed(board.cracks[i]));
      if (open > 0) _piece(canvas, piece, cell, _Kind.hole, at, seed: _seed(board.cracks[i]), time: now, open: open);
    }
    final goal = IceStage._spot(board, board.goal);
    _piece(canvas, piece, cell, _Kind.flag, l.at(goal), time: now, open: won == null ? 0 : 1);
    final h = hint;
    if (h != null) _hint(canvas, lamp, h, now);
    if (glow > 0) {
      final pop = Curves.easeOutBack.transform(stage.shown);
      _piece(
        canvas,
        piece,
        cell,
        _Kind.lantern,
        // On the flag it stands beside the pole.
        lamp + Offset(won == null ? 0 : cell * 0.10, cell * 0.16 * stage.sunk),
        time: now,
        dir: stage.lean,
        scale: pop * (1 - 0.75 * Curves.easeIn.transform(stage.sunk)),
      );
    }
    for (final b in stage._bursts) {
      _burst(canvas, b);
    }
  }

  /// The aurora flares up on a win and settles a little brighter than before.
  static double _surge(double t) => t < 0.5 ? Curves.easeOut.transform(t / 0.5) : 0.35 + 0.65 * math.exp(-(t - 0.5) * 1.3);

  void _light(Canvas canvas, Size size, Offset lamp, double glow, double power, double now) {
    final s = light;
    if (s == null) {
      canvas.drawCircle(
        lamp,
        layout.cell * 2.6,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(lamp, layout.cell * 2.6, [_warm.withValues(alpha: 0.38 * glow), _warm.withValues(alpha: 0)]),
      );
      return;
    }
    // The order of the uniforms in the shader file.
    s
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, layout.horizon)
      ..setFloat(3, layout.board.left)
      ..setFloat(4, layout.board.top)
      ..setFloat(5, layout.board.right)
      ..setFloat(6, layout.board.bottom)
      ..setFloat(7, layout.cell)
      ..setFloat(8, now)
      ..setFloat(9, power)
      ..setFloat(10, lamp.dx)
      ..setFloat(11, lamp.dy)
      ..setFloat(12, glow);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = s,
    );
  }

  /// Boulders near the lantern throw a shadow away from it, and it swings round as it passes.
  void _shadows(Canvas canvas, double glow) {
    final cell = layout.cell;
    final board = stage.board;
    for (var i = 0; i < board.tiles.length; i++) {
      if (board.tiles[i] != Tile.rock) continue;
      final rock = IceStage._spot(board, i);
      final v = rock - stage.at;
      final far = v.distance;
      if (far > 4 || far < 0.3) continue;
      final dir = v / far;
      final side = Offset(-dir.dy, dir.dx);
      final foot = layout.at(rock) + Offset(0, cell * 0.10);
      final reach = 0.75 + 0.35 * far;
      final a = foot + dir * cell * 0.18;
      final b = foot + dir * cell * reach;
      canvas.drawPath(
        Path()..addPolygon([a - side * cell * 0.30, b - side * cell * 0.44, b + side * cell * 0.44, a + side * cell * 0.30], true),
        Paint()
          ..shader = ui.Gradient.linear(a, b, [
            const Color(0xFF020914).withValues(alpha: 0.50 * (1 - far / 4) * glow),
            const Color(0x00020914),
          ])
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, cell * 0.06),
      );
    }
  }

  void _scratches(Canvas canvas) {
    final cell = layout.cell;
    final n = stage.scratches.length;
    for (var i = 0; i < n; i++) {
      final sliding = i == n - 1 && stage._path.isNotEmpty && stage._done != null;
      final cells = [...stage.scratches[i], if (sliding) stage.at];
      if (cells.length < 2) continue;
      final fresh = 0.16 + 0.44 * (i + 1) / n;
      for (final x in const [-0.15, 0.15]) {
        final line = Path()..addPolygon([for (final p in cells) layout.at(p) + Offset(x, 0.31) * cell], false);
        canvas.drawPath(
          line.shift(const Offset(0, 1)),
          Paint()
            ..color = const Color(0xFF021019).withValues(alpha: fresh * 0.6)
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = math.max(1, cell * 0.035),
        );
        canvas.drawPath(
          line,
          Paint()
            ..color = const Color(0xFFDDF3FF).withValues(alpha: fresh)
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = math.max(0.8, cell * 0.022),
        );
      }
    }
  }

  /// Three chevrons running ahead of the lantern.
  void _hint(Canvas canvas, Offset from, Dir d, double now) {
    final cell = layout.cell;
    canvas.save();
    canvas.translate(from.dx, from.dy);
    canvas.rotate(math.atan2(d.dy.toDouble(), d.dx.toDouble()));
    for (var i = 0; i < 3; i++) {
      final x = cell * (0.62 + 0.26 * i);
      final on = 0.35 + 0.65 * math.max(0, math.sin(now * 5 - i * 0.9));
      final p = Path()
        ..moveTo(x - cell * 0.09, -cell * 0.17)
        ..lineTo(x + cell * 0.09, 0)
        ..lineTo(x - cell * 0.09, cell * 0.17);
      for (final (w, a) in const [(0.20, 0.35), (0.075, 1.0)]) {
        canvas.drawPath(
          p,
          Paint()
            ..color = _warm.withValues(alpha: a * on)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = cell * w,
        );
      }
    }
    canvas.restore();
  }

  void _burst(Canvas canvas, _Burst b) {
    final cell = layout.cell;
    final t = b.age / b.kind.life;
    if (t >= 1) return;
    final at = layout.at(b.at);
    double rnd(int k, int n) => ((k * 73 + n * 151) % 97) / 97;
    void dot(Offset p, double r, Color c, double alpha) =>
        canvas.drawCircle(p, r, Paint()..color = c.withValues(alpha: alpha.clamp(0.0, 1.0)));

    switch (b.kind) {
      case _BurstKind.snow:
        // Powder thrown forward off whatever stopped it.
        final foot = at + Offset(b.dir.dx * 0.34, 0.26 + b.dir.dy * 0.14) * cell;
        for (var k = 0; k < 16; k++) {
          final a = (rnd(k, 1) - 0.5) * 2.6 + math.atan2(b.dir.dy, b.dir.dx);
          final d = cell * (0.15 + 0.50 * rnd(k, 2)) * Curves.easeOut.transform(t);
          final up = cell * (0.55 * t - 0.75 * t * t) * (0.4 + rnd(k, 3));
          dot(foot + Offset(math.cos(a) * d, math.sin(a) * d * 0.6 - up), cell * (0.022 + 0.045 * rnd(k, 4)) * (1 - 0.4 * t), const Color(0xFFF0F8FF), 0.9 * (1 - t));
        }
      case _BurstKind.water:
        for (final late in const [0.0, 0.18]) {
          final k = ((t - late) / (1 - late)).clamp(0.0, 1.0);
          if (k <= 0) continue;
          canvas.drawOval(
            Rect.fromCenter(center: at, width: cell * (0.4 + 0.9 * k), height: cell * (0.3 + 0.65 * k)),
            Paint()
              ..color = const Color(0xFFB8EFFF).withValues(alpha: 0.7 * (1 - k))
              ..style = PaintingStyle.stroke
              ..strokeWidth = cell * 0.05 * (1 - k) + 0.5,
          );
        }
        for (var k = 0; k < 18; k++) {
          final a = rnd(k, 1) * math.pi * 2;
          final d = cell * (0.20 + 0.45 * rnd(k, 2)) * t;
          final up = cell * (2.2 * t - 2.5 * t * t) * (0.35 + 0.65 * rnd(k, 3));
          dot(at + Offset(math.cos(a) * d, math.sin(a) * d * 0.7 - up), cell * (0.02 + 0.04 * rnd(k, 4)), const Color(0xFFC9F4FF), 1 - t * t);
        }
      case _BurstKind.win:
        // Rings of light over the ice, and sparks that float up towards the aurora.
        for (final late in const [0.0, 0.10, 0.20]) {
          final k = ((t - late) / 0.55).clamp(0.0, 1.0);
          if (k <= 0 || k >= 1) continue;
          canvas.drawOval(
            Rect.fromCenter(center: at + Offset(0, cell * 0.12), width: cell * 9 * Curves.easeOut.transform(k), height: cell * 7 * Curves.easeOut.transform(k)),
            Paint()
              ..blendMode = BlendMode.plus
              ..color = const Color(0xFF7DFFB0).withValues(alpha: 0.55 * (1 - k))
              ..style = PaintingStyle.stroke
              ..strokeWidth = cell * 0.16 * (1 - k) + 1,
          );
        }
        for (var k = 0; k < 40; k++) {
          final own = ((t - rnd(k, 1) * 0.35) / 0.65).clamp(0.0, 1.0);
          if (own <= 0 || own >= 1) continue;
          final x = (rnd(k, 2) - 0.5) * cell * (1 + 5 * own) + math.sin(own * 6 + k) * cell * 0.15;
          final p = at + Offset(x, -own * cell * (2.5 + 4.5 * rnd(k, 3)));
          final c = Color.lerp(const Color(0xFF8CFFC0), const Color(0xFFFFE7A6), rnd(k, 4))!;
          final fade = math.min(1.0, 5 * (1 - own)) * (0.6 + 0.4 * math.sin(b.age * 15 + k));
          final r = cell * (0.025 + 0.035 * rnd(k, 5));
          canvas.drawCircle(
            p,
            r * 3.4,
            Paint()
              ..blendMode = BlendMode.plus
              ..shader = ui.Gradient.radial(p, r * 3.4, [c.withValues(alpha: 0.45 * fade), c.withValues(alpha: 0)]),
          );
          dot(p, r, Color.lerp(c, Colors.white, 0.5)!, fade);
        }
    }
  }

  @override
  bool shouldRepaint(IcePainter old) => true;
}
