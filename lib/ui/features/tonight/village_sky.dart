import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../domain/sky.dart';
import '../play/game_scene.dart';
import 'sky_now.dart';

/// Where the user looks: [compass] and [height] in degrees.
class SkyCamera {
  double compass = 90;
  double height = 40;
  double zoom = 1;

  static const _rad = math.pi / 180;

  /// Lower, and the ground fills the screen.
  static const lowest = 30.0;
  static const highest = 88.0;

  void clamp() {
    compass = (compass + 360) % 360;
    height = height.clamp(lowest, highest);
    zoom = zoom.clamp(0.75, 2.4);
  }

  /// px for one degree in the middle of a screen [width] wide.
  double pace(double width) => width * 0.96 * zoom * _rad;

  /// Where a direction is on a screen of [size]; null behind the user.
  Offset? Function(Vec v) lens(Size size) {
    final a = compass * _rad;
    final h = height * _rad;
    final (ca, sa, ch, sh) = (math.cos(a), math.sin(a), math.cos(h), math.sin(h));
    final ahead = Vec(sa * ch, ca * ch, sh);
    final right = Vec(ca, -sa, 0);
    final over = Vec(-sa * sh, -ca * sh, ch);
    final far = size.width * 0.96 * zoom;
    final mid = middle(size);
    return (v) {
      final z = v.dot(ahead);
      if (z < -0.2) return null;
      final k = 2 / (1 + z) * far;
      return Offset(mid.dx + k * v.dot(right), mid.dy - k * v.dot(over));
    };
  }

  static Offset middle(Size size) => Offset(size.width / 2, size.height * 0.42);
}

/// The village all around as two pictures (north to south by the east, and back by the west).
class Surroundings {
  Surroundings._(this._halves);

  final List<ui.Image> _halves;

  static const _px = 6.0;
  static const _ground = 62.0;
  static const _tall = 76.0;
  static const _sharp = 3.0;

  static Surroundings paint() {
    final halves = <ui.Image>[];
    for (var i = 0; i < 2; i++) {
      final recorder = ui.PictureRecorder();
      paintSurroundings(
        Canvas(recorder)
          ..scale(_sharp)
          ..translate(-180 * _px * i, 0),
        _px,
        _ground,
        _tall,
      );
      final picture = recorder.endRecording();
      halves.add(picture.toImageSync((180 * _px * _sharp).round(), (_tall * _sharp).round()));
      picture.dispose();
    }
    return Surroundings._(halves);
  }

  /// Along the horizon, piece by piece, bent as the horizon is.
  void draw(Canvas canvas, Size size, Offset? Function(Vec v) place) {
    const step = 5;
    final brush = Paint()..filterQuality = FilterQuality.medium;
    for (var a = 0; a < 360; a += step) {
      final from = place(_horizon(a.toDouble()));
      final to = place(_horizon(a + step.toDouble()));
      if (from == null || to == null) continue;
      if (math.max(from.dx, to.dx) < -20 || math.min(from.dx, to.dx) > size.width + 20) continue;
      if (math.min(from.dy, to.dy) > size.height + 80) continue;
      final way = to - from;
      canvas.save();
      canvas.translate(from.dx, from.dy);
      canvas.rotate(way.direction);
      canvas.scale(way.distance / (step * _px));
      final x = a % 180 * _px * _sharp;
      canvas.drawImageRect(
        _halves[a ~/ 180],
        Rect.fromLTWH(x, 0, step * _px * _sharp, _tall * _sharp),
        const Rect.fromLTWH(0, -_ground, step * _px + 0.4, _tall),
        brush,
      );
      canvas.restore();
    }
  }

  void dispose() {
    for (final i in _halves) {
      i.dispose();
    }
  }
}

Vec _horizon(double compass) => Vec(math.sin(compass * math.pi / 180), math.cos(compass * math.pi / 180), 0);

/// The band of the Milky Way: directions among the stars and how bright it is there.
final _milky = () {
  final heart = Vec.at(266.405, -28.936);
  final pole = Vec.at(192.859, 27.128);
  final side = Vec(
    pole.y * heart.z - pole.z * heart.y,
    pole.z * heart.x - pole.x * heart.z,
    pole.x * heart.y - pole.y * heart.x,
  );
  return [
    for (var l = 0; l < 360; l += 9)
      (
        Vec(
          heart.x * math.cos(l * math.pi / 180) + side.x * math.sin(l * math.pi / 180),
          heart.y * math.cos(l * math.pi / 180) + side.y * math.sin(l * math.pi / 180),
          heart.z * math.cos(l * math.pi / 180) + side.z * math.sin(l * math.pi / 180),
        ),
        0.11 + 0.10 * math.max(0.0, math.cos(l * math.pi / 180)),
      ),
  ];
}();

/// Look one: the sky as it stands over the village, in the direction the user turns to.
class VillageSkyPainter extends CustomPainter {
  VillageSkyPainter({
    required this.now,
    required this.camera,
    required this.around,
    required this.words,
    required this.chosen,
    required this.time,
    required this.top,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final SkyNow now;
  final SkyCamera camera;
  final Surroundings around;
  final SkyWords words;

  /// A [Wanderer], [Star] or [Constellation], or null.
  final Object? chosen;
  final double Function() time;

  /// Down to here stands the page's title.
  final double top;

  static final _faint = Float32List(2 * 6000);
  static final _small = Float32List(2 * 2000);
  static final _middle = Float32List(2 * 800);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final place = camera.lens(size);
    final t = time() % 1000;
    final edge = (Offset.zero & size).inflate(30);
    Offset? on(Vec v, [double low = -0.03]) {
      if (v.z < low) return null;
      final p = place(v);
      return p != null && edge.contains(p) ? p : null;
    }

    final ground = place(_horizon(camera.compass))?.dy ?? size.height * 2;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, math.min(0.0, ground - size.height)),
          Offset(0, ground),
          const [Color(0xFF060A20), Color(0xFF141C48), Color(0xFF3A3A72), Color(0xFF6A4E80)],
          const [0, 0.55, 0.85, 1],
        ),
    );
    final wide = camera.pace(size.width) * 15;
    for (final (i, (v, strength)) in _milky.indexed) {
      final seen = now.sky.seen(v);
      final p = seen.z < -0.2 ? null : place(seen);
      if (p == null || !edge.inflate(wide).contains(p)) continue;
      paintGlow(canvas, p, wide * (0.85 + 0.3 * pick(i, 3)), i.isOdd ? const Color(0xFF6A5CC0) : const Color(0xFF3E6CB8), strength);
    }

    // The figures.
    final line = Paint()
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round;
    for (final (i, h) in now.map.houses.indexed) {
      final picked = chosen is Constellation && (chosen! as Constellation).id == h.id;
      line.color = const Color(0xFF9AB4FF).withValues(alpha: picked ? 0.95 : const [0.36, 0.26, 0.15][h.rank - 1]);
      for (final l in now.lines[i]) {
        for (var k = 1; k < l.length; k++) {
          if (l[k].z < -0.1 && l[k - 1].z < -0.1) continue;
          final a = place(l[k - 1]);
          final b = place(l[k]);
          if (a == null || b == null || !edge.overlaps(Rect.fromPoints(a, b).inflate(1))) continue;
          final way = b - a;
          final gap = way * math.min(0.2, 5 / math.max(1.0, way.distance));
          canvas.drawLine(a + gap, b - gap, line);
        }
      }
    }

    // The stars: the faint ones in one go, the bright ones with a shine.
    var (faint, small, mid) = (0, 0, 0);
    final dot = Paint();
    for (var i = now.stars.length - 1; i >= 0; i--) {
      final p = on(now.stars[i]);
      if (p == null) continue;
      final s = now.map.stars[i];
      if (s.mag > 4.9) {
        if (faint + 1 < _faint.length) {
          _faint[faint++] = p.dx;
          _faint[faint++] = p.dy;
        }
      } else if (s.mag > 3.9) {
        if (small + 1 < _small.length) {
          _small[small++] = p.dx;
          _small[small++] = p.dy;
        }
      } else if (s.mag > 2.9) {
        if (mid + 1 < _middle.length) {
          _middle[mid++] = p.dx;
          _middle[mid++] = p.dy;
        }
      } else {
        final r = math.max(1.1, 2.9 - 0.62 * s.mag);
        final shine = 0.82 + 0.18 * math.sin(t * (1.4 + 1.6 * pick(i, 5)) + i);
        final tone = starTones[s.tone];
        canvas.drawCircle(p, r * 4, dot..color = tone.withValues(alpha: 0.07 * shine));
        canvas.drawCircle(p, r * 2.2, dot..color = tone.withValues(alpha: 0.20 * shine));
        canvas.drawCircle(p, r, dot..color = tone);
      }
    }
    void points(Float32List all, int n, double wide, double alpha) => canvas.drawRawPoints(
          ui.PointMode.points,
          Float32List.sublistView(all, 0, n),
          Paint()
            ..strokeCap = StrokeCap.round
            ..strokeWidth = wide
            ..color = const Color(0xFFDCE8FF).withValues(alpha: alpha),
        );
    points(_faint, faint, 1.1, 0.42);
    points(_small, small, 1.6, 0.70);
    points(_middle, mid, 2.4, 0.92);

    for (final w in now.up.reversed) {
      final v = now.wanderers[w]!;
      final p = on(v);
      if (p == null) continue;
      if (w == Wanderer.moon) {
        paintMoon(canvas, p, 15, now.phase.lit, screenAngle(v, now.wanderers[Wanderer.sun]!, place));
        continue;
      }
      final r = wandererSize(w);
      final tone = wandererTones[w]!;
      paintGlow(canvas, p, r * 7, tone, 0.6);
      canvas.drawCircle(p, r, dot..color = tone);
    }

    around.draw(canvas, size, place);
    _ground(canvas, size, place);
    _names(canvas, size, on);

    final it = chosen;
    if (it != null && it is! Constellation) {
      final p = on(now.whereabouts(it), 0);
      if (p != null) {
        canvas.drawCircle(
          p,
          (it == Wanderer.moon ? 23 : 17) + 1.2 * math.sin(t * 2.4),
          Paint()
            ..color = const Color(0xFFA6E38E)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.7,
        );
      }
    }
  }

  /// Dark land from the foot of the village down, with the compass on it.
  void _ground(Canvas canvas, Size size, Offset? Function(Vec v) place) {
    final edge = <Offset>[];
    for (var a = -70; a <= 70; a += 5) {
      final p = place(_horizon(camera.compass + a));
      if (p != null) edge.add(p + const Offset(0, 8));
    }
    if (edge.length > 1 && edge.any((p) => p.dy < size.height)) {
      final foot = size.height + 200;
      canvas.drawPath(
        Path()..addPolygon([Offset(edge.first.dx, foot), ...edge, Offset(edge.last.dx, foot)], true),
        Paint()..color = groundTone,
      );
    }
    for (var i = 0; i < 8; i++) {
      final p = place(_horizon(i * 45.0));
      if (p == null || p.dx < -40 || p.dx > size.width + 40) continue;
      final name = compassName(i * 45.0);
      words.paint(
        canvas,
        '${name[0].toUpperCase()}${name.substring(1)}',
        p + const Offset(0, 28),
        size: i.isEven ? 13 : 11,
        weight: i.isEven ? 680 : 520,
        color: i.isEven ? const Color(0xFFD8D0E8) : const Color(0xFF9A94B8),
        centred: true,
      );
    }
  }

  /// The brightest things first; what finds no room stays without a name.
  void _names(Canvas canvas, Size size, Offset? Function(Vec v, [double low]) on) {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, top + 24),
      Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, top + 24), const [Color(0xD9060A20), Color(0x00060A20)]),
    );
    const low = 0.09;
    final taken = [Rect.fromLTRB(-100, -100, size.width + 100, top)];
    for (final w in now.up) {
      final p = on(now.wanderers[w]!, 0.05);
      if (p == null) continue;
      final r = w == Wanderer.moon ? 16.0 : 6.0;
      words.paint(canvas, w.label, p + Offset(r + 7, 1), size: 12, weight: 680, color: wandererTones[w]!, taken: taken);
      taken.add(Rect.fromCircle(center: p, radius: r));
    }
    final rank = camera.zoom > 1.5 ? 3 : (camera.zoom > 1.15 ? 2 : 1);
    for (final (i, h) in now.map.houses.indexed) {
      final picked = chosen is Constellation && (chosen! as Constellation).id == h.id;
      if (h.rank > rank && !picked) continue;
      final p = on(now.middles[i], low);
      if (p != null) words.paint(canvas, h.name, p, size: 11.5, color: const Color(0xFFBECDFF), centred: true, taken: taken);
    }
    for (var i = 0; i < now.stars.length && now.map.stars[i].mag < 1.7; i++) {
      final s = now.map.stars[i];
      final p = s.name.isEmpty ? null : on(now.stars[i], low);
      if (p == null) continue;
      words.paint(canvas, s.name, p + const Offset(9, 1), size: 10, weight: 500, color: const Color(0xFFDDE2F6), taken: taken);
    }
  }

  @override
  bool shouldRepaint(VillageSkyPainter old) => old.now != now || old.chosen != chosen || old.top != top;
}
