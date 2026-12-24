import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../domain/puzzles/jugs.dart';

/// The drawn side of Jugs: a potion shop. The room (shaders/potion_shop.frag) is a still picture;
/// each jug is glass and liquid from shaders/potion.frag. [JugsStage] plays the moves: a jug is
/// lifted, tipped until its liquid reaches the lip, and set down again. The rules know nothing of
/// this: they change at once and the drawing catches up.

const _solvedGreen = Color(0xFF4FD65A);
const _gold = Color(0xFFFFB547);
const _blue = Color(0xFF8EC9FF);

/// The potion of a level. Green is kept for the solved jug.
Color potionColor(int level) => const [
      Color(0xFF389EFA),
      Color(0xFF9E5CFA),
      Color(0xFFFF8F29),
      Color(0xFFF2528F),
      Color(0xFF29C2CC),
    ][(level - 1) % 5];

/// Where everything stands, in px. Counter and unit as in potion_shop.frag.
class JugsLayout {
  JugsLayout({required this.size, required EdgeInsets padding, required this.caps, required this.share}) {
    unit = math.min(size.width, size.height * 0.62) / 360;
    counter = size.height - padding.bottom - 36 * unit - 170;
    seat = counter + 13 * unit;
    pitch = math.min(size.width / (caps.length + 0.15), 150 * unit);
    half = math.min(41 * unit, pitch * 0.36);
    final room = seat - padding.top - 100 - (share ? 16 : 52) * unit; // under the status and the target
    final tallest = math.max(90.0, math.min(room, 250 * unit));
    final biggest = caps.reduce(math.max);
    heights = [for (final c in caps) math.max(math.min(62 * unit, tallest), tallest * c / biggest)];
    pipe = share ? -1000 : seat - tallest - 52 * unit;
    xs = [for (var i = 0; i < caps.length; i++) size.width / 2 + (i - (caps.length - 1) / 2) * pitch];
  }

  final Size size;
  final List<int> caps;
  final bool share;
  late final double unit;

  /// Back edge of the counter, and the line the jugs stand on.
  late final double counter;
  late final double seat;

  /// Width kept for each jug, and half the width of its glass.
  late final double pitch;
  late final double half;
  late final double pipe;
  late final List<double> heights;
  late final List<double> xs;

  /// Width of the label and the buttons under a jug.
  double get plate => pitch - (caps.length == 2 ? 24 : 8);

  /// Top of the counter's front, for labels and buttons.
  double get front => counter + 36 * unit;

  /// Height of the liquid for [litres] in jug [i]. A full jug stops just under its lip.
  double level(int i, double litres) => heights[i] * 0.94 * litres / caps[i];

  /// How far a jug must lean before liquid [h] high reaches its lip.
  double lean(double h, double tall) {
    if (h < 0.5) return math.pi / 2 - 0.02;
    return h >= tall / 2 ? math.atan((tall - h) / half) : math.atan(tall * tall / (4 * half * h));
  }

  /// Height of the surface in the middle of a jug whose surface has [slope]: the same amount of
  /// liquid, also when so little is left that it lies in the lower corner.
  double middle(double h, double slope) {
    final s = slope.abs();
    if (h >= half * s) return h;
    return math.sqrt(4 * half * h * s) - s * half;
  }
}

class _Act {
  _Act(this.action, this.before, this.after, this.flow, this.onFlow, this.onDone);

  final JugAction action;
  final List<int> before;
  final List<int> after;

  /// Seconds the liquid runs.
  final double flow;
  final VoidCallback? onFlow;
  final VoidCallback? onDone;
  double t = 0;
  bool flowing = false;

  bool get tips => action.kind != JugKind.fill;
  double get start => tips ? 0.30 : 0.08;
  double get end => start + flow + (tips ? 0.32 : 0.16);

  /// 0 to 1: what has left, and (a moment later) what has arrived.
  double get gone => ((t - start) / flow).clamp(0.0, 1.0);
  double get come => ((t - start - 0.10) / flow).clamp(0.0, 1.0);
}

/// What the jugs look like right now.
class JugsStage {
  JugsStage(this.caps, List<int> start)
      : shown = List.filled(caps.length, 0),
        goal = start,
        lift = List.filled(caps.length, 0),
        green = List.filled(caps.length, 0),
        ripple = List.filled(caps.length, 0),
        slosh = List.filled(caps.length, 0),
        _speed = List.filled(caps.length, 0);

  final List<int> caps;

  /// Litres drawn in each jug, on their way to [goal].
  final List<double> shown;
  List<int> goal;
  final List<double> lift;
  final List<double> green;
  final List<double> ripple;

  /// Tilt of each surface from the liquid's own swing.
  final List<double> slosh;
  final List<double> _speed;

  int? selected;
  int? winner;

  /// Seconds since the win landed.
  double won = 0;
  _Act? _act;

  /// Plays one move. [onFlow]: the liquid starts to run. [onDone]: the jug is back. A move still
  /// playing jumps to its end.
  void play(JugAction action, List<int> before, List<int> after, {void Function(double seconds)? onFlow, VoidCallback? onDone}) {
    _finish();
    final litres = (before[action.from] - after[action.from]).abs();
    final flow = math.min(0.40 + 0.045 * litres, 0.95);
    goal = after;
    for (var i = 0; i < caps.length; i++) {
      shown[i] = before[i].toDouble();
    }
    _act = _Act(action, before, after, flow, onFlow == null ? null : () => onFlow(flow), onDone);
    if (action.kind != JugKind.fill) _speed[action.from] += 1.1;
  }

  /// Shows [state] without playing a move (undo, restart); the levels glide there.
  void settle(List<int> state) {
    _act = null;
    goal = state;
    winner = null;
    won = 0;
  }

  void celebrate(int jug) {
    winner = jug;
    won = 0;
    _speed[jug] += 1.4;
  }

  void _finish() {
    final act = _act;
    if (act == null) return;
    _act = null;
    for (var i = 0; i < caps.length; i++) {
      shown[i] = act.after[i].toDouble();
    }
    if (!act.flowing) act.onFlow?.call();
    final from = act.action.from;
    if (act.tips) _speed[from] -= 1.6;
    act.onDone?.call();
  }

  /// Returns whether anything is still moving.
  bool step(double dt) {
    var moving = false;
    double ease(double v, double to, double speed) {
      if ((v - to).abs() < 0.004) return to;
      moving = true;
      return v + (to - v) * (1 - math.exp(-dt * speed));
    }

    final act = _act;
    if (act != null) {
      moving = true;
      act.t += dt;
      if (!act.flowing && act.t >= act.start) {
        act.flowing = true;
        act.onFlow?.call();
      }
      final a = act.action;
      if (act.t >= act.end) {
        _finish();
      } else {
        double at(int i, double k) => act.before[i] + (act.after[i] - act.before[i]) * k;
        shown[a.from] = at(a.from, a.kind == JugKind.fill ? act.come : act.gone);
        final into = a.kind == JugKind.pour ? a.to : (a.kind == JugKind.fill ? a.from : -1);
        if (into >= 0) {
          if (a.kind == JugKind.pour) shown[into] = at(into, act.come);
          if (act.come > 0 && act.come < 1) {
            ripple[into] = 1;
            _speed[into] += math.sin(act.t * 23) * dt * 9;
          }
        }
      }
    }
    for (var i = 0; i < caps.length; i++) {
      if (_act == null) shown[i] = ease(shown[i], goal[i].toDouble(), 8);
      lift[i] = ease(lift[i], selected == i ? 1 : 0, 16);
      green[i] = ease(green[i], winner == i ? 1 : 0, 6);
      ripple[i] = ease(ripple[i], 0, 2.4);
      // The surface swings like a pendulum and calms down.
      _speed[i] += (-150 * slosh[i] - 4.2 * _speed[i]) * dt;
      slosh[i] += _speed[i] * dt;
      if (slosh[i].abs() > 0.002 || _speed[i].abs() > 0.03) {
        moving = true;
      } else {
        slosh[i] = 0;
        _speed[i] = 0;
      }
    }
    if (winner != null && won < 3) {
      won += dt;
      moving = true;
    }
    return moving;
  }
}

/// The room, painted once (see StillPicture).
class PotionShopPainter extends CustomPainter {
  PotionShopPainter(this.layout, this.shader);

  final JugsLayout layout;
  final ui.FragmentShader? shader;

  @override
  void paint(Canvas canvas, Size size) {
    final l = layout;
    final s = shader;
    if (s != null) {
      double x(int i) => i < l.xs.length ? l.xs[i] : -1000;
      // The order of the uniforms in the shader file.
      s
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, l.counter)
        ..setFloat(3, l.pipe)
        ..setFloat(4, x(0))
        ..setFloat(5, x(1))
        ..setFloat(6, x(2));
      canvas.drawRect(Offset.zero & size, Paint()..shader = s);
      return;
    }
    // A GPU that can't run it: plain wall, pipe and counter.
    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, l.counter), const [Color(0xFF17111F), Color(0xFF3A2A45)]),
    );
    if (!l.share) {
      canvas.drawRect(Rect.fromLTWH(0, l.pipe - 5 * l.unit, size.width, 10 * l.unit), Paint()..color = const Color(0xFF9A5233));
      for (final x in l.xs) {
        canvas.drawRect(Rect.fromLTWH(x - 5 * l.unit, l.pipe, 10 * l.unit, 23 * l.unit), Paint()..color = const Color(0xFF7D3F27));
      }
    }
    canvas.drawRect(Rect.fromLTRB(0, l.counter, size.width, l.counter + 35 * l.unit), Paint()..color = const Color(0xFF5A3324));
    canvas.drawRect(Rect.fromLTRB(0, l.counter + 35 * l.unit, size.width, size.height), Paint()..color = const Color(0xFF24141A));
  }

  @override
  bool shouldRepaint(PotionShopPainter old) => false;
}

/// A jug's place: its pouring lip, its lean (clockwise is positive) and which side the lip is on.
typedef _Pose = ({Offset lip, double turn, int side});

class JugsPainter extends CustomPainter {
  JugsPainter({
    required this.stage,
    required this.layout,
    required this.color,
    required this.shaders,
    required this.hint,
    required this.time,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final JugsStage stage;
  final JugsLayout layout;
  final Color color;

  /// One per jug (each keeps its own values), or empty: drawn plainly.
  final List<ui.FragmentShader> shaders;
  final JugAction? hint;
  final double Function() time;

  double get _u => layout.unit;

  _Pose _rest(int i) => (
        lip: Offset(layout.xs[i] + layout.half, layout.seat - layout.heights[i] - stage.lift[i] * 14 * _u),
        turn: 0,
        side: 1,
      );

  _Pose _pose(int i) {
    final act = stage._act;
    if (act == null || !act.tips || act.action.from != i) return _rest(i);
    final l = layout;
    final a = act.action;
    final tall = l.heights[i];
    final pour = a.kind == JugKind.pour;
    // Over the other jug, or out to the nearer side to empty into the gutter.
    final side = pour ? (l.xs[a.to] > l.xs[i] ? 1 : -1) : (l.xs[i] < l.size.width / 2 - 1 ? -1 : 1);
    Offset lipAt(double lean) {
      final hang = tall * math.cos(lean); // how far the foot is below the lip
      return pour
          ? Offset(l.xs[a.to] - side * l.half * 0.45, l.seat - math.max(l.heights[a.to] + 16 * _u, hang + 8 * _u))
          : Offset(l.xs[i] + side * l.half * 0.7, l.seat - hang - 14 * _u);
    }

    final first = l.lean(l.level(i, act.before[i].toDouble()), tall);
    final last = l.lean(l.level(i, act.after[i].toDouble()), tall);
    final seat = Offset(l.xs[i] + side * l.half, l.seat - tall - stage.lift[i] * 14 * _u);
    if (act.t < act.start) {
      final k = Curves.easeInOut.transform((act.t / act.start).clamp(0.0, 1.0));
      return (lip: Offset.lerp(seat, lipAt(first), k)! - Offset(0, math.sin(k * math.pi) * 12 * _u), turn: side * first * k * k, side: side);
    }
    if (act.gone < 1) {
      final lean = l.lean(l.level(i, stage.shown[i]), tall);
      return (lip: lipAt(lean), turn: side * lean, side: side);
    }
    final k = Curves.easeInOut.transform(((act.t - act.start - act.flow) / (act.end - act.start - act.flow)).clamp(0.0, 1.0));
    return (lip: Offset.lerp(lipAt(last), seat, k)! - Offset(0, math.sin(k * math.pi) * 10 * _u), turn: side * last * (1 - k), side: side);
  }

  Color _colorOf(int i) => Color.lerp(color, _solvedGreen, stage.green[i])!;

  @override
  void paint(Canvas canvas, Size size) {
    final now = time();
    final act = stage._act;
    final moving = act != null && act.tips ? act.action.from : -1;
    for (var i = 0; i < stage.caps.length; i++) {
      _light(canvas, i, i == moving);
    }
    for (var i = 0; i < stage.caps.length; i++) {
      if (i == moving) continue;
      if (act != null && act.action.kind == JugKind.fill && act.action.from == i) {
        _stream(canvas, act, Offset(layout.xs[i], layout.pipe + 23 * _u), Offset(layout.xs[i], _surface(i)), 6.5 * _u, i, now);
      } else if (act != null && act.action.kind == JugKind.pour && act.action.to == i) {
        final p = _pose(moving);
        final from = p.lip + Offset(p.side * 1.5 * _u, 0);
        _stream(canvas, act, from, Offset(from.dx + p.side * layout.half * 0.42, _surface(i)), 7.5 * _u, i, now);
      }
      _jug(canvas, i, _rest(i), now);
    }
    if (moving >= 0) {
      final p = _pose(moving);
      if (act!.action.kind == JugKind.empty) {
        final from = p.lip + Offset(p.side * 1.5 * _u, 0);
        _stream(canvas, act, from, Offset(from.dx + p.side * 12 * _u, layout.counter + 22 * _u), 8 * _u, moving, now);
      }
      _jug(canvas, moving, p, now);
    }
    final w = stage.winner;
    if (w != null) _sparks(canvas, w);
  }

  /// Top of the liquid in a jug that stands on the counter.
  double _surface(int i) => layout.seat - math.max(layout.level(i, stage.shown[i]), 4 * _u);

  /// The potion lights the wall behind it and lies on the polish in front; empty glass only shades.
  void _light(Canvas canvas, int i, bool away) {
    final x = layout.xs[i];
    final full = stage.shown[i] / stage.caps[i];
    final c = _colorOf(i);
    final near = away ? 0.25 : 1 - 0.35 * stage.lift[i];
    canvas.drawOval(
      Rect.fromCenter(center: Offset(x, layout.seat + 1.5 * _u), width: layout.half * 2.25, height: 11 * _u),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.42 * near)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 4 * _u),
    );
    if (full <= 0) return;
    final green = stage.green[i];
    void glow(Offset at, double rx, double ry, double alpha) {
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.scale(1, ry / rx);
      canvas.drawCircle(
        Offset.zero,
        rx,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(Offset.zero, rx, [c.withValues(alpha: alpha), c.withValues(alpha: 0)]),
      );
      canvas.restore();
    }

    final h = layout.level(i, stage.shown[i]);
    glow(Offset(x, layout.seat - h * 0.55), layout.half * 2.6, h * 0.5 + layout.half * 1.7, (0.17 + 0.20 * green) * near);
    glow(Offset(x, layout.seat + 8 * _u), layout.half * (1.5 + 0.5 * full), 12 * _u, (0.42 + 0.25 * green) * near);
  }

  void _jug(Canvas canvas, int i, _Pose pose, double now) {
    final a = layout.half;
    final tall = layout.heights[i];
    final h = layout.level(i, stage.shown[i]);
    final slope = math.tan(pose.turn).clamp(-14.0, 14.0) + stage.slosh[i];
    final c = _colorOf(i);
    final (edge, strength) = _edge(i, now);
    canvas.save();
    canvas.translate(pose.lip.dx, pose.lip.dy);
    canvas.rotate(pose.turn);
    canvas.translate(-pose.side * a, tall);
    final box = Rect.fromLTRB(-a - 22, -tall - 24, a + 22, 24);
    if (i < shaders.length) {
      // The order of the uniforms in the shader file.
      final values = [
        a, tall, //
        layout.middle(h, slope), slope, h,
        stage.ripple[i] * 2.6 * _u,
        now % 1000,
        c.r, c.g, c.b,
        stage.green[i],
        edge.r, edge.g, edge.b, strength,
      ];
      final s = shaders[i];
      for (var k = 0; k < values.length; k++) {
        s.setFloat(k, values[k]);
      }
      canvas.drawRect(box, Paint()..shader = s);
    } else {
      _plainJug(canvas, a, tall, layout.middle(h, slope), slope, h, c, strength > 0 ? edge : const Color(0xFFA9B4D6));
    }
    canvas.restore();
  }

  void _plainJug(Canvas canvas, double a, double tall, double mid, double slope, double h, Color c, Color edge) {
    final glass = RRect.fromLTRBAndCorners(-a, -tall, a, 0, bottomLeft: const Radius.circular(15), bottomRight: const Radius.circular(15));
    canvas.drawRRect(glass, Paint()..color = const Color(0x24A9C0FF));
    if (h > 0.2) {
      canvas.save();
      canvas.clipRRect(glass);
      canvas.drawPath(
        Path()
          ..moveTo(-a, -(mid - slope * a))
          ..lineTo(a, -(mid + slope * a))
          ..lineTo(a, 2000)
          ..lineTo(-a, 2000)
          ..close(),
        Paint()..color = c.withValues(alpha: 0.9),
      );
      canvas.restore();
    }
    canvas.drawRRect(
      glass,
      Paint()
        ..color = edge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );
  }

  /// The light around a jug and how strong it is.
  (Color, double) _edge(int i, double now) {
    if (stage.green[i] > 0) return (_solvedGreen, stage.green[i]);
    if (stage.lift[i] > 0.02) return (_gold, stage.lift[i]);
    final h = hint;
    if (h != null && (h.from == i || h.to == i)) return (_gold, 0.62 + 0.30 * math.sin(now * 4.5));
    if (stage.selected != null) return (_blue, 0.55);
    return (_gold, 0);
  }

  /// Falling liquid from [a] to [b], with drops where it lands.
  void _stream(Canvas canvas, _Act act, Offset a, Offset b, double width, int jug, double now) {
    final head = ((act.t - act.start) / 0.12).clamp(0.0, 1.0);
    final tail = ((act.t - act.start - act.flow) / 0.12).clamp(0.0, 1.0);
    if (head <= 0 || tail >= 1 || b.dy - a.dy < 2) return;
    Offset at(double s) => Offset(a.dx + (b.dx - a.dx) * s, a.dy + (b.dy - a.dy) * s * s);
    final left = <Offset>[];
    final right = <Offset>[];
    for (var i = 0; i <= 16; i++) {
      final s = tail + (head - tail) * i / 16;
      final half = width / 2 * (1 - 0.38 * s) * (1 + 0.13 * math.sin(s * 13 - now * 24));
      final p = at(s);
      left.add(p.translate(-half, 0));
      right.add(p.translate(half, 0));
    }
    final c = _colorOf(jug);
    final shape = Path()..addPolygon([...left, ...right.reversed], true);
    canvas.drawPath(
      shape,
      Paint()
        ..color = c.withValues(alpha: 0.45)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 5 * _u),
    );
    canvas.drawPath(shape, Paint()..color = Color.lerp(c, Colors.black, 0.12)!.withValues(alpha: 0.94));
    canvas.drawPath(
      Path()..addPolygon([for (var i = 0; i < left.length; i++) Offset.lerp(left[i], right[i], 0.3)!], false),
      Paint()
        ..color = Color.lerp(c, Colors.white, 0.7)!.withValues(alpha: 0.85)
        ..style = PaintingStyle.stroke
        ..strokeWidth = width * 0.17
        ..strokeCap = StrokeCap.round,
    );
    if (head < 1) return;
    canvas.drawOval(
      Rect.fromCenter(center: b, width: width * 2.6, height: width * 0.7),
      Paint()..color = Color.lerp(c, Colors.white, 0.6)!.withValues(alpha: 0.5 * (1 - tail)),
    );
    for (var k = 0; k < 8; k++) {
      final t = (now * 2.3 + k * 0.383) % 1.0;
      final dir = (k.isEven ? 1 : -1) * (0.35 + 0.65 * ((k * 47) % 10) / 10);
      canvas.drawCircle(
        b + Offset(dir * t * layout.half * 0.62, (-46 * t + 52 * t * t) * _u),
        (2.3 - 1.4 * t) * _u,
        Paint()..color = Color.lerp(c, Colors.white, 0.35)!.withValues(alpha: (1 - t) * (1 - tail)),
      );
    }
  }

  /// The solved jug: a flash, then sparks that rise out of it and go out.
  void _sparks(Canvas canvas, int i) {
    final t = stage.won;
    final mouth = Offset(layout.xs[i], layout.seat - layout.heights[i]);
    if (t < 0.7) {
      final r = layout.half * (2 + 5 * t);
      final at = Offset(mouth.dx, _surface(i));
      canvas.drawCircle(
        at,
        r,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(at, r, [
            const Color(0xFFD8FFC8).withValues(alpha: 0.55 * (1 - t / 0.7)),
            _solvedGreen.withValues(alpha: 0),
          ]),
      );
    }
    for (var k = 0; k < 34; k++) {
      double rnd(int n) => ((k * 73 + n * 151) % 97) / 97;
      final life = 1.1 + rnd(1) * 1.1;
      final p = (t - rnd(2) * 0.7) / life;
      if (p <= 0 || p >= 1) continue;
      final sway = math.sin(p * 7 + k) * 9 * _u;
      final at = mouth + Offset((rnd(3) - 0.5) * layout.half * (1.6 + 2.4 * p) + sway, 12 * _u - p * (110 + 120 * rnd(4)) * _u);
      final c = Color.lerp(_solvedGreen, const Color(0xFFFFE9A8), rnd(5))!;
      final fade = math.min(1.0, 4 * (1 - p)) * (0.6 + 0.4 * math.sin(t * 17 + k));
      final r = (1.2 + 2.0 * rnd(6)) * _u * (1 - 0.5 * p);
      canvas.drawCircle(
        at,
        r * 3.2,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(at, r * 3.2, [c.withValues(alpha: 0.4 * fade), c.withValues(alpha: 0)]),
      );
      canvas.drawCircle(at, r, Paint()..color = Color.lerp(c, Colors.white, 0.5)!.withValues(alpha: fade));
    }
  }

  @override
  bool shouldRepaint(JugsPainter old) => true;
}
