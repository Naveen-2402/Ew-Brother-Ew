import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';

import '../../../domain/models.dart';
import '../../core/theme.dart';
import '../play/game_scene.dart';
import '../today/lake_scene.dart';
import '../today/sky_scene.dart';

/// The Tasks page is a picture; one of three, picked in Settings. Every open task is a paper boat on
/// a lake that sails off when it's done, a signal on a railway line whose train moves up with every
/// task, or a cloth on a washing line that is taken down and folded. The lake follows the clock, the
/// train always runs at night and the washing always dries in the evening.

/// Starred tasks are golden, tasks open for a week or more red.
enum TaskMood { plain, starred, old }

TaskMood taskMood(Task t, String today, int resetHour) => t.isTop3
    ? TaskMood.starred
    : !t.repeatDaily && t.daysOpen(today, resetHour) >= Task.oldAfterDays
        ? TaskMood.old
        : TaskMood.plain;

/// The light on the page.
SkyLight lightOf(TasksLook look) => switch (look) {
      TasksLook.boats => SkyLight.now(),
      TasksLook.train => SkyLight(22),
      TasksLook.washing => SkyLight(18.1),
    };

/// The colour behind the words, [t] of the way from the horizon (0) to the bottom (1).
Color lakeColor(SkyLight l, double t) {
  final stops = [
    (0.0, l.tint(const Color(0xFF26305A), const Color(0xFF8C5670), const Color(0xFF2B6A8C))),
    (0.035, l.tint(const Color(0xFF1C2750), const Color(0xFF63426C), const Color(0xFF1F5C7C))),
    (0.22, l.tint(const Color(0xFF162146), const Color(0xFF443C6C), const Color(0xFF184F6E))),
    (0.6, l.tint(const Color(0xFF101A38), const Color(0xFF2A2F58), const Color(0xFF14435F))),
    (1.0, l.tint(const Color(0xFF0B1430), const Color(0xFF1A2142), const Color(0xFF10364F))),
  ];
  for (var i = 1; i < stops.length; i++) {
    if (t <= stops[i].$1) return mixColor(stops[i - 1].$2, stops[i].$2, (t - stops[i - 1].$1) / (stops[i].$1 - stops[i - 1].$1));
  }
  return stops.last.$2;
}

const _field = [Color(0xFF22444C), Color(0xFF193640), Color(0xFF122833)];

/// The colours of the words on the water, the field and the evening sky.
const sceneWords = EwColors(
  bg: Color(0xFF14203C),
  surface: Color(0x2EDCE8FF),
  surfaceHigh: Color(0x47DCE8FF),
  text: Color(0xFFF6F0E8),
  muted: Color(0xFFDDD6E8),
  good: Color(0xFFB4EE9C),
  warn: Color(0xFFFFCB7A),
  bad: Color(0xFFFFA09A),
  insta: Color(0xFFF58BB0),
  shorts: Color(0xFF8EC9FF),
  onAccent: Color(0xFF1C1524),
);

/// The colours of the words on a cloth.
const clothWords = EwColors(
  bg: Color(0xFFF6E0C0),
  surface: Color(0x1F4A2A48),
  surfaceHigh: Color(0x2E4A2A48),
  text: Color(0xFF2E1830),
  muted: Color(0xFF543650),
  good: Color(0xFF144A20),
  warn: Color(0xFF7A2A10),
  bad: Color(0xFF8E1E16),
  insta: Color(0xFF7A1F42),
  shorts: Color(0xFF1F4A7C),
  onAccent: Color(0xFFFFFFFF),
);

/// Cloth of a task: it keeps its colour, whatever its place on the line.
Color clothColor(TaskMood mood, int id) => switch (mood) {
      TaskMood.starred => const Color(0xFFFFD67A),
      TaskMood.old => const Color(0xFFF0C0A8),
      TaskMood.plain => const [Color(0xFFBFE0D4), Color(0xFFD4D0F4), Color(0xFFF6D4DC)][id % 3],
    };

/// Shade at the foot of a cloth.
const clothShade = Color(0x265A285A);

Color _paper(TaskMood mood, int id) => switch (mood) {
      TaskMood.starred => const Color(0xFFFFE6B0),
      TaskMood.old => const Color(0xFFF29A80),
      TaskMood.plain => id.isEven ? const Color(0xFFF4EEE2) : const Color(0xFFD8E6F8),
    };

/// A task that was just ticked, on its way out of the list.
class SentTask {
  SentTask(this.id, this.mood, this.from);

  final int id;
  final TaskMood mood;

  /// Where its row was: the middle of its mark, on the page.
  final Offset from;
  double age = 0;
}

/// What moves on the page: the tasks just ticked, and the train.
class TaskStage {
  final sent = <SentTask>[];

  /// The front of the train, px from the top of the page. null before it is placed.
  double? train;

  /// Seconds until a ticked task is out of sight.
  static double lasting(TasksLook look) => switch (look) {
        TasksLook.boats => 2.8,
        TasksLook.train => 0.8,
        TasksLook.washing => 1.1,
      };

  /// Moves everything by [dt] seconds; the train towards [station]. Returns whether anything moves.
  bool step(double dt, TasksLook look, double? station) {
    for (final s in sent) {
      s.age += dt;
    }
    sent.removeWhere((s) => s.age >= lasting(look));
    var moving = sent.isNotEmpty;
    if (look == TasksLook.train && station != null) {
      final at = train ?? station + 260; // comes in from below at first
      final away = station - at;
      if (away.abs() < 0.5) {
        train = station;
      } else {
        train = at + away * math.min(1.0, dt * 2.6);
        moving = true;
      }
    }
    return moving;
  }
}

/// Behind the list: the still parts painted once into a picture, the moving ones on top.
class TasksBackdrop extends StatelessWidget {
  const TasksBackdrop({
    super.key,
    required this.look,
    required this.stage,
    required this.head,
    required this.busy,
    required this.done,
    required this.scroll,
    required this.time,
    required this.repaint,
  });

  final TasksLook look;
  final TaskStage stage;

  /// Height of the title over the picture; the lake and the field begin below it.
  final double head;

  /// About how far down the list reaches: nothing stands behind the words there.
  final double busy;

  /// Tasks done today, by id.
  final List<int> done;
  final ScrollController scroll;
  final double Function() time;
  final Listenable repaint;

  static const _town = 130.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final h = box.maxHeight;
          final safe = MediaQuery.paddingOf(context);
          final foot = safe.bottom; // behind the floating bar
          final land = look == TasksLook.washing ? math.min(_town + foot, h * 0.4) : math.max(1.0, h - head);
          final top = safe.top;
          final path = switch (look) {
            TasksLook.boats => SkyPath(from: 0.44, span: 0.30, top: top * 0.4),
            TasksLook.train => SkyPath(from: 0.40, span: 0.38, top: top * 0.4),
            TasksLook.washing => const SkyPath(from: 0.30, span: 0.40),
          };
          final room = (busy / 40).ceil() * 40.0; // not a new picture for every pixel
          return SkyScene(
            hour: switch (look) { TasksLook.boats => null, TasksLook.train => 22, TasksLook.washing => 18.1 },
            land: land,
            path: path,
            front: (light, _, _) => Stack(
              fit: StackFit.expand,
              children: [
                ValueListenableBuilder<SkyLight>(
                  valueListenable: light,
                  builder: (context, l, _) => StillPicture(
                    painter: switch (look) {
                      TasksLook.boats => _LakeStill(l, h - land, room, foot),
                      TasksLook.train => _FieldStill(l, h - land, room),
                      TasksLook.washing => _RoofsStill(l, h - land, head),
                    },
                    id: (look, l, land, foot, look == TasksLook.washing ? head : room),
                    color: const Color(0x00000000),
                  ),
                ),
                RepaintBoundary(
                  child: CustomPaint(
                    painter: switch (look) {
                      TasksLook.boats => _LakeMoves(this, light, path, h - land),
                      TasksLook.train => _TrainMoves(this, h - land),
                      TasksLook.washing => _RoofsMove(this, h - land),
                    },
                  ),
                ),
              ],
            ),
          );
        },
      );
}

double _smooth(double t) {
  final x = t.clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}

Paint _down(double from, double to, List<Color> colors, [List<double>? stops]) =>
    Paint()..shader = ui.Gradient.linear(Offset(0, from), Offset(0, to), colors, stops);

Paint _across(double from, double to, List<Color> colors, [List<double>? stops]) =>
    Paint()..shader = ui.Gradient.linear(Offset(from, 0), Offset(to, 0), colors, stops);

// ---- Paper boats.

class _LakeStill extends CustomPainter {
  _LakeStill(this.l, this.hz, this.busy, this.foot);

  final SkyLight l;
  final double hz;
  final double busy;

  /// What the bar at the bottom covers: only water there.
  final double foot;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, w, hz + 1));
    paintFarHills(canvas, l, Size(w, hz + 8), hz - 3);
    paintFirs(canvas, l, w, hz - 6);
    canvas.restore();
    const stops = [0.0, 0.035, 0.22, 0.6, 1.0];
    canvas.drawRect(Rect.fromLTRB(0, hz, w, h), _down(hz, h, [for (final t in stops) lakeColor(l, t)], stops));

    for (final (x, up, r, flower) in const [
      (0.79, 78.0, 34.0, true),
      (0.64, 50.0, 24.0, false),
      (0.93, 108.0, 20.0, false),
      (0.26, 36.0, 26.0, false),
      (0.19, 270.0, 22.0, true),
      (0.33, 248.0, 17.0, false),
      (0.83, 360.0, 18.0, false),
    ]) {
      if (h - foot - up - 40 > busy) _lily(canvas, Offset(w * x, h - foot - up), r, flower);
    }
    if (h - foot - 150 > busy) paintReeds(canvas, l, Offset(6, h + 6), 13, 116 + foot);
  }

  void _lily(Canvas canvas, Offset at, double r, bool flower) {
    Color c(Color day) => l.tint(mixColor(day, const Color(0xFF0E1838), 0.42), mixColor(day, const Color(0xFF3A2A50), 0.30), day);
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.scale(1, 0.36);
    canvas.drawCircle(const Offset(2, 9), r, Paint()..color = const Color(0x590A0E28));
    canvas.drawPath(
      Path()
        ..moveTo(0, 0)
        ..arcTo(Rect.fromCircle(center: Offset.zero, radius: r), 0.35, 5.65, false)
        ..close(),
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(-r * 0.3, -r * 0.4),
          r * 1.5,
          [c(const Color(0xFF93C89A)), c(const Color(0xFF4A8A72)), c(const Color(0xFF2A5E58))],
          const [0, 0.6, 1],
        ),
    );
    final vein = Paint()
      ..color = const Color(0x40C8F0C8)
      ..strokeWidth = 1;
    for (var k = 0; k < 8; k++) {
      canvas.drawLine(Offset.zero, Offset.fromDirection(0.7 + k * 0.66, r * 0.86), vein);
    }
    canvas.restore();
    if (!flower) return;
    for (final (n, long, color) in const [(9, 12.0, Color(0xFFE88AB0)), (7, 9.0, Color(0xFFFFC4D8))]) {
      final petal = Path()
        ..moveTo(0, 1)
        ..quadraticBezierTo(-3.6, -long * 0.6, 0, -long)
        ..quadraticBezierTo(3.6, -long * 0.6, 0, 1);
      final paint = _down(0, -long, [const Color(0xFFFFF0DC), color]);
      for (var k = 0; k < n; k++) {
        canvas.save();
        canvas.translate(at.dx, at.dy - 2);
        canvas.rotate(-math.pi / 2 + math.pi * (k + 0.5) / n);
        canvas.drawPath(petal, paint);
        canvas.restore();
      }
    }
    paintGlow(canvas, at + const Offset(0, -5), 18, const Color(0xFFFFB0C8), 0.3);
  }

  @override
  bool shouldRepaint(_LakeStill old) => true;
}

class _LakeMoves extends CustomPainter {
  _LakeMoves(this.page, this.light, this.path, this.hz) : super(repaint: Listenable.merge([page.repaint, light]));

  final TasksBackdrop page;
  final ValueListenable<SkyLight> light;
  final SkyPath path;
  final double hz;

  /// Boats sent off today that are still in sight; there is no room for more.
  static const _most = 5;

  /// Where the boats wait on the horizon: x (share of the width) and px below it.
  static const _harbour = [(0.72, 14.0), (0.84, 9.0), (0.62, 9.0), (0.77, 7.0), (0.55, 13.0)];

  @override
  void paint(Canvas canvas, Size size) {
    final l = light.value;
    final w = size.width;
    final h = size.height;
    final now = page.time() % 1000;
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, hz, w, h));
    final sun = l.sun(w, hz, path);
    final moon = l.moon(w, hz, path);
    final sunny = l.day > 0.3 || l.glow > 0.3;
    final x0 = sunny ? sun.dx : moon.dx;
    final spark = sunny ? mixColor(const Color(0xFFFFFBE0), const Color(0xFFFFC890), l.glow) : const Color(0xFFFFF0C8);
    for (var i = 0; i < 90; i++) {
      final t = math.pow(scatter(i, 311), 1.4).toDouble();
      final long = (9 + 30 * t) * (0.4 + scatter(i, 312));
      final twinkle = 0.6 + 0.4 * math.sin(now * (1 + 1.6 * scatter(i, 314)) + i);
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(x0 + (scatter(i, 313) - 0.5) * (20 + 150 * t) + 3 * math.sin(now * 0.6 + i), hz + 4 + t * (h - hz)),
          width: long,
          height: 1.4 + 1.4 * t,
        ),
        Paint()..color = spark.withValues(alpha: (0.38 * (1 - t) + 0.05) * twinkle),
      );
    }
    final wave = Paint()..style = PaintingStyle.stroke;
    for (var i = 0; i < 90; i++) {
      final t = scatter(i, 321);
      final x = scatter(i, 322) * w + 9 * math.sin(now * 0.22 + i * 1.7);
      final y = hz + t * (h - hz);
      final long = 12 + 42 * t;
      wave
        ..color = const Color(0xFFC8B8F0).withValues(alpha: 0.07 + 0.08 * scatter(i, 323))
        ..strokeWidth = 0.8 + 0.8 * t;
      canvas.drawPath(
        Path()
          ..moveTo(x - long / 2, y)
          ..quadraticBezierTo(x - long / 4, y - 2.4, x, y)
          ..quadraticBezierTo(x + long / 4, y + 2.4, x + long / 2, y),
        wave,
      );
    }
    canvas.restore();

    final sent = page.stage.sent;
    final there = math.min(_most, page.done.where((id) => sent.every((s) => s.id != id)).length);
    for (var i = there - 1; i >= 0; i--) {
      _far(canvas, l, _place(i, w), 0.34 - 0.03 * i, i, now);
    }
    for (final (k, s) in sent.indexed) {
      final to = _place(math.min(_most - 1, there + k), w);
      final t = _smooth(s.age / TaskStage.lasting(TasksLook.boats));
      final side = Offset(math.sin(t * math.pi) * 60, 0);
      final at = Offset.lerp(s.from + const Offset(0, 4), to, t)! + side;
      paintPaperBoat(
        canvas,
        l,
        at,
        ui.lerpDouble(0.94, 0.30, t)!,
        _paper(s.mood, s.id),
        flag: s.mood == TaskMood.starred,
        tilt: 0.10 * math.sin(s.age * 6) * (1 - t) + 0.08,
      );
      // Its wake.
      final ring = Paint()
        ..color = const Color(0xFFFFEBD7).withValues(alpha: 0.5 * (1 - t))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1;
      final r = 10 + s.age * 16;
      canvas.drawOval(Rect.fromCenter(center: s.from + const Offset(0, 12), width: 2 * r, height: r * 0.56), ring);
    }
  }

  Offset _place(int i, double w) => Offset(w * _harbour[i].$1, hz + _harbour[i].$2);

  void _far(Canvas canvas, SkyLight l, Offset at, double s, int i, double now) {
    if (l.lamps > 0.1) {
      canvas.drawRect(
        Rect.fromLTWH(at.dx - 1.4, at.dy + 2, 2.8, 26),
        _down(at.dy, at.dy + 28, [const Color(0xFFFFBE5A).withValues(alpha: 0.5 * l.lamps), const Color(0x00FFBE5A)]),
      );
    }
    paintPaperBoat(canvas, l, at, s, const Color(0xFFF4EEE2), tilt: 0.05 * math.sin(now + i * 2));
  }

  @override
  bool shouldRepaint(_LakeMoves old) => true;
}

/// A folded paper boat, a candle in it after dark. About 40 wide at [s] = 1.
void paintPaperBoat(Canvas canvas, SkyLight l, Offset at, double s, Color paper, {bool flag = false, double tilt = 0}) {
  Color c(Color x) => l.tint(mixColor(x, const Color(0xFF2A2C5C), 0.16), mixColor(x, const Color(0xFFFFB08A), 0.10), x);
  Color mix(Color x, double t) => c(mixColor(paper, x, t));
  void shape(List<Offset> points, Paint paint) => canvas.drawPath(Path()..addPolygon(points, true), paint);
  canvas.save();
  canvas.translate(at.dx, at.dy);
  canvas.scale(s);
  canvas.rotate(tilt);
  // Upside down in the water.
  canvas.save();
  canvas.scale(1, -0.55);
  shape(
    const [Offset(-17, -10), Offset(17, -10), Offset(9, -22), Offset(-9, -22)],
    Paint()..color = c(paper).withValues(alpha: 0.22),
  );
  canvas.restore();
  paintGlow(canvas, const Offset(0, 3), 26, const Color(0xFFFFB040), 0.30 * l.lamps);
  shape(const [Offset(0, -22), Offset(-9, 1), Offset(0, 3)], _across(-9, 0, [mix(const Color(0xFFFFB870), 0.18), mix(const Color(0xFFFFC880), 0.38)]));
  shape(const [Offset(0, -22), Offset(9, 1), Offset(0, 3)], _across(0, 9, [mix(const Color(0xFF6A4A80), 0.20), mix(const Color(0xFF4A3A78), 0.42)]));
  const hull = [Offset(-20, -6), Offset(-11, 9), Offset(11, 9), Offset(20, -6), Offset(0, 4)];
  shape(hull, _across(-20, 20, [mix(const Color(0xFFFFFFFF), 0.3), c(paper), mix(const Color(0xFF5A4A80), 0.42)], const [0, 0.5, 1]));
  shape(const [Offset(-20, -6), Offset(-11, 9), Offset(0, 9), Offset(0, 4)], Paint()..color = const Color(0x38FFDCAA));
  final fold = Paint()
    ..color = const Color(0x595A466E)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.6;
  canvas.drawPath(
    Path()
      ..moveTo(0, 4)
      ..lineTo(0, 9)
      ..moveTo(-20, -6)
      ..lineTo(0, 4)
      ..lineTo(20, -6),
    fold,
  );
  if (flag) {
    canvas.drawLine(
      const Offset(0, -21),
      const Offset(0, -31),
      Paint()
        ..color = const Color(0xFF8A5A30)
        ..strokeWidth = 1,
    );
    shape(const [Offset(0, -31), Offset(10, -28), Offset(0, -25)], Paint()..color = const Color(0xFFFFB547));
  }
  canvas.drawPath(
    Path()
      ..moveTo(-17, 10.5)
      ..quadraticBezierTo(0, 13, 17, 10.5),
    fold
      ..color = const Color(0x8CFFEBD7)
      ..strokeWidth = 1,
  );
  canvas.restore();
}

// ---- Night train.

/// The middle of the track, under the marks of the list.
const trackX = 32.0;

class _FieldStill extends CustomPainter {
  _FieldStill(this.l, this.hz, this.busy);

  final SkyLight l;
  final double hz;
  final double busy;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, w, hz + 8));
    paintFarHills(canvas, l, Size(w, hz + 20), hz - 2);
    paintFirs(canvas, l, w, hz - 4);
    canvas.restore();
    paintVillage(canvas, l, from: w * 0.15, to: w * 0.74, ground: (x) => hz + 5 - 2 * math.sin(x / 40), scale: 0.66, seed: 4);
    final field = Path()..moveTo(0, h);
    for (var i = 0; i <= 40; i++) {
      field.lineTo(w * i / 40, hz + 4 - 3 * math.sin(i / 7));
    }
    field
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(field, _down(hz, h, _field, const [0, 0.5, 1]));
    paintGrass(canvas, l, w, hz + 14, h, (w * (h - hz) / 900).round(), seed: 5, even: true);

    // A wood on the empty side, below the words.
    final free = h - 20 - busy - 60;
    if (free < 40) return;
    final firs = [
      for (var i = 0; i < math.min(20, (free / 16).round()); i++)
        (Offset(78 + scatter(i, 91) * (w - 100), busy + 60 + scatter(i, 92) * free), 44 + 34 * scatter(i, 93), scatter(i, 94)),
    ]..sort((a, b) => a.$1.dy.compareTo(b.$1.dy));
    for (final (at, tall, tone) in firs) {
      canvas.drawOval(
        Rect.fromCenter(center: at + const Offset(4, 1), width: tall * 0.68, height: 8),
        Paint()..color = const Color(0x59040C12),
      );
      final dark = mixColor(const Color(0xFF1C5048), const Color(0xFF123440), tone);
      _fir(canvas, at, tall, dark);
      canvas.save();
      canvas.clipRect(Rect.fromLTRB(at.dx - 40, at.dy - 90, at.dx, at.dy + 2));
      _fir(canvas, at, tall, mixColor(dark, const Color(0xFF9AC8D8), 0.16));
      canvas.restore();
    }
  }

  static void _fir(Canvas canvas, Offset at, double tall, Color color) {
    final paint = Paint()..color = color;
    for (var k = 0; k < 3; k++) {
      final y = at.dy - tall * k * 0.27;
      final half = tall * (0.34 - 0.08 * k);
      canvas.drawPath(
        Path()..addPolygon([Offset(at.dx - half, y), Offset(at.dx, y - tall * 0.52), Offset(at.dx + half, y)], true),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_FieldStill old) => true;
}

class _TrainMoves extends CustomPainter {
  _TrainMoves(this.page, this.hz) : super(repaint: Listenable.merge([page.repaint, page.scroll]));

  final TasksBackdrop page;
  final double hz;

  /// One carriage for each task done today: the engine is beside the title, a carriage beside each row.
  static const _pitch = 58.0;
  static const _most = 8;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    final now = page.time() % 1000;
    final moved = page.scroll.hasClients ? page.scroll.offset : 0.0;
    final y0 = hz + 3;
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, y0, size.width, h));
    _track(canvas, y0, h, moved);

    // The lamp of a ticked task turns green before it goes.
    for (final s in page.stage.sent) {
      final t = s.age / TaskStage.lasting(TasksLook.train);
      paintSignal(canvas, s.from, const Color(0xFF6EE07A), glow: 1 - t, there: 1 - _smooth((t - 0.5) * 2));
    }

    final at = page.stage.train;
    if (at != null && at < h + 40) _train(canvas, at, math.min(_most, math.max(3, 1 + page.done.length)));

    for (var i = 0; i < 9; i++) {
      final on = math.pow(math.max(0.0, math.sin(now * 0.8 + i * 2.1)), 2).toDouble();
      if (on < 0.03) continue;
      final fly = Offset(
        70 + scatter(i, 140) * (size.width - 90) + 16 * math.sin(now * 0.31 + i * 1.7),
        hz + 60 + scatter(i, 141) * (h - hz - 80) + 8 * math.sin(now * 0.47 + i * 2.3),
      );
      paintGlow(canvas, fly, 10, const Color(0xFFE6FF8A), 0.5 * on);
      canvas.drawCircle(fly, 1.2, Paint()..color = const Color(0xFFF6FFD0).withValues(alpha: on));
    }
    canvas.restore();
  }

  void _track(Canvas canvas, double y0, double h, double moved) {
    const x = trackX;
    canvas.drawRect(
      Rect.fromLTRB(x - 19, y0, x + 19, h),
      _across(
        x - 19,
        x + 19,
        const [Color(0x005A5460), Color(0xFF474656), Color(0xFF525060), Color(0xFF474656), Color(0x005A5460)],
        const [0, 0.18, 0.5, 0.82, 1],
      ),
    );
    final tall = h - y0;
    if (tall <= 0) return;
    for (var i = 0; i < 110; i++) {
      canvas.drawCircle(
        Offset(x + (scatter(i, 81) - 0.5) * 32, y0 + (scatter(i, 82) * tall - moved) % tall),
        0.6 + 1.1 * scatter(i, 83),
        Paint()..color = i.isOdd ? const Color(0x479692A4) : const Color(0x66121422),
      );
    }
    final wood = _across(x - 14.5, x + 14.5, const [Color(0xFF5E4232), Color(0xFF8A6448), Color(0xFF5E4232)], const [0, 0.5, 1]);
    for (var y = y0 + 5 - moved % 11 - 11; y < h; y += 11) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x - 14.5, y, 29, 4.6), const Radius.circular(1)), wood);
    }
    for (final d in const [-9.5, 9.5]) {
      canvas.drawRect(Rect.fromLTRB(x + d - 1.8, y0, x + d + 2, h), Paint()..color = const Color(0xFF2A2C3C));
      canvas.drawRect(
        Rect.fromLTRB(x + d - 1.2, y0, x + d + 1.2, h),
        _across(x + d - 1.4, x + d + 1.4, const [Color(0xFF8E98B4), Color(0xFFE0E8FA), Color(0xFF7884A4)], const [0, 0.5, 1]),
      );
    }
  }

  void _train(Canvas canvas, double top, int cars) {
    const x = trackX;
    // Headlights.
    canvas.drawPath(
      Path()..addPolygon([Offset(x - 7, top), Offset(x - 30, top - 62), Offset(x + 30, top - 62), Offset(x + 7, top)], true),
      _down(top, top - 62, const [Color(0x8CFFE8A0), Color(0x00FFE8A0)])..blendMode = BlendMode.plus,
    );
    for (var i = 0; i < cars; i++) {
      final y = top + i * _pitch;
      if (i > 0) canvas.drawRect(Rect.fromLTWH(x - 2, y - 5, 4, 7), Paint()..color = const Color(0xFF1A1E2C));
      final color = i == 0 ? const Color(0xFF4E9A58) : (i.isOdd ? const Color(0xFF3E7CB0) : const Color(0xFFC8553C));
      _car(canvas, y, _pitch - 4, color, engine: i == 0);
    }
  }

  void _car(Canvas canvas, double y, double tall, Color c, {required bool engine}) {
    const x = trackX;
    for (var k = 0; k < 3; k++) {
      for (final side in const [-16.0, 16.0]) {
        paintGlow(canvas, Offset(x + side, y + tall * (k + 0.5) / 3), 17, const Color(0xFFFFB050), 0.30);
      }
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(x - 13, y + 3, 29, tall), const Radius.circular(6)),
      Paint()..color = const Color(0x73040810),
    );
    final front = Radius.circular(engine ? 13 : 4);
    const back = Radius.circular(4);
    canvas.drawRRect(
      RRect.fromRectAndCorners(Rect.fromLTWH(x - 14, y, 28, tall), topLeft: front, topRight: front, bottomLeft: back, bottomRight: back),
      _across(
        x - 14,
        x + 14,
        [
          mixColor(c, const Color(0xFF000000), 0.45),
          c,
          mixColor(c, const Color(0xFFFFFFFF), 0.34),
          c,
          mixColor(c, const Color(0xFF000000), 0.5),
        ],
        const [0, 0.16, 0.5, 0.84, 1],
      ),
    );
    final lit = Paint()..color = const Color(0xFFFFE29A);
    for (var k = 0; k < 3; k++) {
      for (final side in const [-13.2, 13.2]) {
        canvas.drawRect(Rect.fromCenter(center: Offset(x + side, y + tall * (k + 0.5) / 3), width: 2.4, height: 9), lit);
      }
    }
    final line = Paint()
      ..color = const Color(0x59FFF0D2)
      ..strokeWidth = 1;
    for (final side in const [-8.0, 8.0]) {
      canvas.drawLine(Offset(x + side, y + (engine ? 20 : 4)), Offset(x + side, y + tall - 4), line);
    }
    if (!engine) return;
    canvas.drawPath(
      Path()
        ..moveTo(x - 9, y + 9)
        ..quadraticBezierTo(x, y + 6, x + 9, y + 9)
        ..lineTo(x + 8, y + 17)
        ..lineTo(x - 8, y + 17)
        ..close(),
      Paint()..color = const Color(0xFF26324A),
    );
    canvas.drawPath(
      Path()..addPolygon([Offset(x - 7, y + 10), Offset(x - 1, y + 9), Offset(x - 4, y + 16), Offset(x - 7, y + 16)], true),
      Paint()..color = const Color(0x59BED7FF),
    );
    final lamp = Paint()..color = const Color(0xFFFFF6D0);
    canvas.drawCircle(Offset(x - 6, y + 3.2), 2, lamp);
    canvas.drawCircle(Offset(x + 6, y + 3.2), 2, lamp);
    canvas.drawRect(Rect.fromLTWH(x - 13, y + tall * 0.55, 26, 2.4), Paint()..color = const Color(0xFFFFC43C));
  }

  @override
  bool shouldRepaint(_TrainMoves old) => true;
}

/// A round signal on the track, [there] 1 to 0 as it goes.
void paintSignal(Canvas canvas, Offset at, Color c, {double glow = 1, double there = 1}) {
  if (there <= 0) return;
  paintGlow(canvas, at, 28, c, 0.40 * glow * there);
  canvas.drawCircle(at, 13, Paint()..color = const Color(0xFF181C2C).withValues(alpha: there));
  canvas.drawCircle(
    at,
    13,
    Paint()
      ..color = const Color(0xFF6A7290).withValues(alpha: there)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6,
  );
  canvas.drawRect(Rect.fromLTWH(at.dx + 13, at.dy - 1, 7, 2), Paint()..color = const Color(0xFF8A94B4).withValues(alpha: there));
  canvas.drawCircle(
    at,
    8,
    Paint()
      ..shader = ui.Gradient.radial(
        at + const Offset(-2.5, -3),
        12,
        [
          mixColor(c, const Color(0xFFFFFFFF), 0.7).withValues(alpha: there),
          c.withValues(alpha: there),
          mixColor(c, const Color(0xFF301018), 0.55).withValues(alpha: there),
        ],
        const [0, 0.5, 1],
      ),
  );
}

// ---- Washing line.

class _RoofsStill extends CustomPainter {
  _RoofsStill(this.l, this.hz, this.head);

  final SkyLight l;
  final double hz;
  final double head;

  static const wall = Color(0xFF2A1D38);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    paintFarHills(canvas, l, size, hz);
    paintVillage(canvas, l, from: -10, to: w + 40, ground: (_) => hz + 34, scale: 1.7, seed: 21);
    canvas.drawRect(Rect.fromLTRB(0, hz + 34, w, h), Paint()..color = wall);
    _roof(canvas, h, Rect.fromLTRB(-70, hz + 48, w * 0.5, hz + 110), const Color(0xFF8A4450));
    _roof(canvas, h, Rect.fromLTRB(w * 0.47, hz + 52, w * 1.22, hz + 122), const Color(0xFF5A4078));
    canvas.drawRect(Rect.fromLTWH(w * 0.18, hz + 40, 16, 34), Paint()..color = const Color(0xFF5A3A44));
    canvas.drawRect(Rect.fromLTWH(w * 0.18 - 3, hz + 37, 22, 5), Paint()..color = const Color(0xFF7A5058));

    // The poles the lines hang on.
    for (final x in [5.0, w - 5]) {
      canvas.drawRect(
        Rect.fromLTRB(x - 2.6, head - 6, x + 2.6, h),
        _across(x - 3, x + 3, const [Color(0xFF8A6050), Color(0xFF3E2834)]),
      );
    }
  }

  /// A roof with its ridge in the middle of the top of [r], covered in round tiles down to [bottom].
  void _roof(Canvas canvas, double bottom, Rect r, Color c) {
    final shape = Path()
      ..addPolygon([r.bottomLeft, r.topCenter, r.bottomRight, Offset(r.right, bottom), Offset(r.left, bottom)], true);
    canvas.save();
    canvas.clipPath(shape);
    canvas.drawPath(
      shape,
      Paint()
        ..shader = ui.Gradient.linear(
          r.topLeft,
          r.bottomRight + const Offset(0, 40),
          [mixColor(c, const Color(0xFFFFB890), 0.28), mixColor(c, const Color(0xFF140A20), 0.45)],
        ),
    );
    final tile = Paint()
      ..color = const Color(0x6B140818)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var row = 0; r.top + row * 9 < bottom + 6; row++) {
      for (var x = r.left - (row.isOdd ? 5.5 : 0); x < r.right + 6; x += 11) {
        canvas.drawArc(Rect.fromCircle(center: Offset(x, r.top + row * 9), radius: 5.5), 0, math.pi, false, tile);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RoofsStill old) => true;
}

class _RoofsMove extends CustomPainter {
  _RoofsMove(this.page, this.hz) : super(repaint: page.repaint);

  final TasksBackdrop page;
  final double hz;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final now = page.time() % 1000;
    // Smoke.
    for (var i = 0; i < 6; i++) {
      final t = (now * 0.10 + i / 6) % 1;
      canvas.drawCircle(
        Offset(w * 0.18 + 8 + 26 * t + 4 * math.sin(t * 7 + i), hz + 32 - 84 * t),
        5 + 15 * t,
        Paint()..color = const Color(0xFFF0DCEB).withValues(alpha: 0.16 * (1 - t) * math.min(1.0, t * 8)),
      );
    }
    _cat(canvas, Offset(w * 0.845, hz + 53), now);
    if (page.busy > hz) {
      // A long list: quieter behind the words.
      canvas.drawRect(Rect.fromLTRB(0, hz - 60, w, size.height), _down(hz - 60, hz + 20, const [Color(0x00201430), Color(0xA6201430)]));
    }

    // A cloth taken down: folded twice while it falls.
    for (final s in page.stage.sent) {
      final t = s.age / TaskStage.lasting(TasksLook.washing);
      final fold = _smooth(t * 1.4);
      final wide = ui.lerpDouble(w - 32, 40, fold)!;
      final tall = ui.lerpDouble(46, 14, fold)!;
      final at = Offset.lerp(Offset(w / 2, s.from.dy), Offset(36, s.from.dy + 90), _smooth(t))!;
      final there = 1 - _smooth((t - 0.6) / 0.4);
      final c = clothColor(s.mood, s.id);
      final r = RRect.fromRectAndRadius(Rect.fromCenter(center: at, width: wide, height: tall), const Radius.circular(3));
      canvas.drawRRect(r, Paint()..color = c.withValues(alpha: there));
      final crease = Paint()
        ..color = clothWords.text.withValues(alpha: 0.18 * there)
        ..strokeWidth = 1;
      for (var k = 1; k < 4; k++) {
        final x = r.left + r.width * k / 4;
        canvas.drawLine(Offset(x, r.top), Offset(x, r.bottom), crease);
      }
    }
  }

  /// A cat on the ridge, [at] its seat. Only the tail moves.
  void _cat(Canvas canvas, Offset at, double now) {
    final fur = Paint()..color = const Color(0xFF1A1024);
    canvas.drawOval(Rect.fromCenter(center: at + const Offset(0, -8), width: 16, height: 22), fur);
    canvas.drawCircle(at + const Offset(0, -22), 6.4, fur);
    for (final side in const [-1.0, 1.0]) {
      canvas.drawPath(
        Path()
          ..addPolygon([
            at + Offset(5.6 * side, -24),
            at + Offset(4.6 * side, -32),
            at + Offset(0.5 * side, -27),
          ], true),
        fur,
      );
    }
    final swing = 4 * math.sin(now * 1.1);
    canvas.drawPath(
      Path()
        ..moveTo(at.dx + 6, at.dy)
        ..quadraticBezierTo(at.dx + 23, at.dy + 3, at.dx + 19 + swing, at.dy - 13),
      Paint()
        ..color = fur.color
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_RoofsMove old) => true;
}

/// A cloth pegged on its line, behind the words of a task.
class ClothPainter extends CustomPainter {
  ClothPainter({required this.id, required this.mood, required this.time, required Listenable repaint}) : super(repaint: repaint);

  final int id;
  final TaskMood mood;
  final double Function() time;

  /// The line is this far below the top of the row.
  static const line = 8.0;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    const y = line;
    const left = 16.0;
    final right = w - 16;
    final foot = size.height - 6;
    final tall = foot - y;
    final sway = 2.2 * math.sin(time() * 0.9 + id * 2.3);

    final rope = Path()
      ..moveTo(5, y)
      ..quadraticBezierTo(w / 2, y + 5, w - 5, y);
    final cord = Paint()
      ..color = const Color(0xFF2A1830)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawPath(rope, cord);
    canvas.drawPath(
      rope.shift(const Offset(0, -0.5)),
      cord
        ..color = const Color(0xFFE8D0B8)
        ..strokeWidth = 1,
    );

    final cloth = Path()
      ..moveTo(left, y + 1)
      ..quadraticBezierTo(w / 2, y + 6, right, y + 1)
      ..cubicTo(right - 2, y + tall * 0.4, right + 2 + sway, y + tall * 0.7, right - 1 + sway, foot);
    for (var k = 0; k <= 24; k++) {
      final t = 1 - k / 24;
      cloth.lineTo(left + (right - left) * t + sway, foot + 2.2 * math.sin(t * 9 + id * 1.7 + time() * 0.9));
    }
    cloth
      ..cubicTo(left + 2 + sway, y + tall * 0.7, left - 2, y + tall * 0.4, left, y + 1)
      ..close();
    final c = clothColor(mood, id);
    canvas.drawPath(cloth.shift(const Offset(0, 4)), Paint()..color = const Color(0x4D1E0A28));
    canvas.drawPath(cloth, Paint()..color = c);
    canvas.save();
    canvas.clipPath(cloth);
    final all = Rect.fromLTRB(0, y, w, foot + 4);
    canvas.drawRect(all, _down(y, foot, const [Color(0x52FFFFFF), Color(0x00FFFFFF), clothShade], const [0, 0.4, 1]));
    for (var k = 0; k < 9; k++) {
      final x = left + (right - left) * (k + scatter(k, id % 50 + 60)) / 9;
      canvas.drawRect(
        Rect.fromLTRB(x - 13, y, x + 13, foot + 4),
        _across(
          x - 13,
          x + 13,
          const [Color(0x0050285A), Color(0x1450285A), Color(0x2EFFFFFF), Color(0x00FFFFFF)],
          const [0, 0.45, 0.6, 1],
        ),
      );
    }
    final seam = Paint()
      ..color = mixColor(c, const Color(0xFF6A3050), 0.4).withValues(alpha: 0.5)
      ..strokeWidth = 1;
    for (var x = left; x < right + 3; x += 7) {
      canvas.drawLine(Offset(x, foot - 4), Offset(x + 4, foot - 4), seam);
    }
    canvas.restore();

    for (final x in [left + 16, right - 16]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x - 2.8, y - 6, 5.6, 15), const Radius.circular(1.6)),
        _across(x - 3, x + 3, const [Color(0xFFE8B878), Color(0xFF8A5A34)]),
      );
      canvas.drawRect(Rect.fromLTWH(x - 2.8, y + 0.5, 5.6, 1.4), Paint()..color = const Color(0xB33C1E14));
    }
  }

  @override
  bool shouldRepaint(ClothPainter old) => old.id != id || old.mood != mood || old.time != time;
}

// ---- The mark in front of a task: a tap ticks it (or opens it again).

class TaskMark extends StatelessWidget {
  const TaskMark({
    super.key,
    required this.look,
    required this.id,
    required this.mood,
    required this.done,
    required this.light,
    required this.time,
    required this.repaint,
    required this.onTap,
  });

  final TasksLook look;
  final int id;
  final TaskMood mood;
  final bool done;
  final ValueListenable<SkyLight> light;
  final double Function() time;
  final Listenable repaint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        checked: done,
        label: done ? 'Done. Tap to open again' : 'Mark as done',
        excludeSemantics: true,
        child: SizedBox.square(
          dimension: 48,
          child: InkResponse(
            onTap: onTap,
            radius: 24,
            child: CustomPaint(painter: _MarkPainter(this)),
          ),
        ),
      );
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.m) : super(repaint: Listenable.merge([m.repaint, m.light]));

  final TaskMark m;

  @override
  void paint(Canvas canvas, Size size) {
    final at = size.center(Offset.zero);
    final now = m.time();
    if (m.done) {
      switch (m.look) {
        case TasksLook.boats:
          // Rings where the boat was.
          for (var k = 0; k < 2; k++) {
            canvas.drawOval(
              Rect.fromCenter(center: at + const Offset(0, 5), width: 18 + 12.0 * k, height: 5.2 + 3.2 * k),
              Paint()
                ..color = const Color(0xFFFFE6D2).withValues(alpha: 0.42 - 0.18 * k)
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1.2,
            );
          }
          _check(canvas, at + const Offset(0, -2), const Color(0xFFC6F0A8));
        case TasksLook.train:
          _check(canvas, at, const Color(0xFFFFFFFF)); // on the roof of its carriage
        case TasksLook.washing:
          final c = clothColor(m.mood, m.id);
          for (var k = 0; k < 3; k++) {
            final y = at.dy - 8 + k * 5.0;
            canvas.drawRRect(
              RRect.fromRectAndRadius(Rect.fromLTWH(at.dx - 12, y, 24, 4.8), const Radius.circular(2.2)),
              _down(y, y + 4.8, [mixColor(c, const Color(0xFFFFFFFF), 0.2), mixColor(c, const Color(0xFF5A3060), 0.35)]),
            );
          }
      }
      return;
    }
    switch (m.look) {
      case TasksLook.boats:
        paintPaperBoat(
          canvas,
          m.light.value,
          at + Offset(0, 6 + 1.2 * math.sin(now * 1.5 + m.id)),
          0.92,
          _paper(m.mood, m.id),
          flag: m.mood == TaskMood.starred,
          tilt: 0.05 * math.sin(now * 1.1 + m.id * 2),
        );
      case TasksLook.train:
        paintSignal(
          canvas,
          at,
          switch (m.mood) {
            TaskMood.starred => const Color(0xFFFFC43C),
            TaskMood.old => const Color(0xFFFF5A46),
            TaskMood.plain => const Color(0xFFF4F0E4),
          },
          glow: 0.85 + 0.15 * math.sin(now * 2 + m.id),
        );
      case TasksLook.washing:
        canvas.drawCircle(
          at,
          10,
          Paint()
            ..color = const Color(0xFF4A2A48)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
    }
  }

  static void _check(Canvas canvas, Offset at, Color c) => canvas.drawPath(
        Path()
          ..moveTo(at.dx - 6, at.dy)
          ..lineTo(at.dx - 1.5, at.dy + 4.5)
          ..lineTo(at.dx + 7, at.dy - 5),
        Paint()
          ..color = c
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 2.2,
      );

  @override
  bool shouldRepaint(_MarkPainter old) => true;
}
