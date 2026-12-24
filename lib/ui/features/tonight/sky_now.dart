import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../domain/sky.dart';
import '../../core/theme.dart';
import '../play/game_scene.dart';
import '../today/sky_scene.dart';

/// The sky of one moment, turned to where the user stands; both looks of the Tonight page paint it.
class SkyNow {
  SkyNow(this.map, this.sky)
      : stars = [for (final s in map.stars) sky.seen(s.at)],
        middles = [for (final h in map.houses) sky.seen(h.middle)],
        lines = [
          for (final h in map.houses) [for (final l in h.lines) l.map(sky.seen).toList(growable: false)],
        ],
        wanderers = {
          for (final w in Wanderer.values) w: sky.of(w),
        },
        phase = moonPhase(sky.at);

  final StarMap map;
  final Sky sky;

  /// In the order of the map.
  final List<Vec> stars;
  final List<Vec> middles;
  final List<List<List<Vec>>> lines;
  final Map<Wanderer, Vec> wanderers;
  final ({double lit, bool growing}) phase;

  /// Lower than this the hills and houses hide it.
  static const lowest = 4.0;

  /// What there is to see tonight at this moment, the brightest first.
  late final List<Wanderer> up = [
    for (final w in Wanderer.night)
      if (wanderers[w]!.height > lowest && (w != Wanderer.moon || phase.lit > 0.01)) w,
  ];

  /// Where a [Wanderer], [Star] or [Constellation] stands.
  Vec whereabouts(Object thing) => switch (thing) {
        Wanderer() => wanderers[thing]!,
        Star() => sky.seen(thing.at),
        Constellation() => sky.seen(thing.middle),
        _ => throw ArgumentError.value(thing),
      };

  /// What was tapped at [tap], given where things are painted.
  Object? touched(Offset tap, Offset? Function(Vec v) place, {double reach = 26}) {
    double away(Vec v) {
      final at = v.z > 0 ? place(v) : null;
      return at == null ? double.infinity : (at - tap).distance;
    }

    Object? best;
    var nearest = reach * 1.3;
    for (final w in up) {
      final d = away(wanderers[w]!);
      if (d < nearest) (best, nearest) = (w, d);
    }
    if (best != null) return best;
    nearest = reach;
    for (var i = 0; i < stars.length && map.stars[i].mag <= 4; i++) {
      final s = map.stars[i];
      if (s.house.isEmpty) continue;
      // A star with a name is easier to hit.
      final d = away(stars[i]) * (s.name.isEmpty ? 1.4 : 1.0);
      if (d < nearest) (best, nearest) = (s, d);
    }
    if (best != null) return best;
    nearest = reach * 1.8;
    for (final (i, h) in map.houses.indexed) {
      final d = away(middles[i]);
      if (d < nearest) (best, nearest) = (h, d);
    }
    return best;
  }
}

const starTones = [
  Color(0xFFC4D8FF),
  Color(0xFFE2ECFF),
  Color(0xFFFFF6E4),
  Color(0xFFFFE0B4),
  Color(0xFFFFBE90),
];

const wandererTones = {
  Wanderer.moon: Color(0xFFF2ECE3),
  Wanderer.venus: Color(0xFFFFF8E0),
  Wanderer.jupiter: Color(0xFFFFE2B0),
  Wanderer.mars: Color(0xFFFF9A6A),
  Wanderer.saturn: Color(0xFFF2D9A0),
  Wanderer.mercury: Color(0xFFD8D0C8),
};

/// How big a planet is painted.
double wandererSize(Wanderer w) => switch (w) {
      Wanderer.venus => 4.2,
      Wanderer.jupiter => 3.8,
      Wanderer.mercury => 2.2,
      _ => 3.0,
    };

/// The words in the sky, laid out once.
class SkyWords {
  final _done = <(String, double, Color), TextPainter>{};

  /// With [taken], the places of the other words: left out where it would cover one of them.
  void paint(
    Canvas canvas,
    String text,
    Offset at, {
    required double size,
    required Color color,
    bool centred = false,
    double weight = 560,
    List<Rect>? taken,
  }) {
    final p = _done[(text, size, color)] ??= TextPainter(
      text: TextSpan(
        text: text,
        style: ewText(size, weight, color: color).copyWith(shadows: const [Shadow(color: Color(0xE6060820), blurRadius: 5)]),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final corner = at - Offset(centred ? p.width / 2 : 0, p.height / 2);
    if (taken != null) {
      final place = corner & p.size;
      if (taken.any(place.overlaps)) return;
      taken.add(place);
    }
    p.paint(canvas, corner);
  }

  void dispose() {
    for (final p in _done.values) {
      p.dispose();
    }
    _done.clear();
  }
}

/// The moon as it is tonight; [towards] is the way to the sun on the screen.
void paintMoon(Canvas canvas, Offset at, double r, double lit, double towards) {
  paintGlow(canvas, at, r * 3.4, const Color(0xFFFFF0D0), 0.10 + 0.32 * lit);
  canvas.drawCircle(at, r, Paint()..color = const Color(0xFF2A335C));
  canvas.save();
  canvas.translate(at.dx, at.dy);
  canvas.rotate(towards);
  final k = 1 - 2 * lit;
  final shape = Path()
    ..moveTo(0, -r)
    ..arcTo(Rect.fromCircle(center: Offset.zero, radius: r), -math.pi / 2, math.pi, false)
    ..arcTo(
      Rect.fromCenter(center: Offset.zero, width: math.max(0.01, 2 * k.abs() * r), height: 2 * r),
      math.pi / 2,
      k > 0 ? -math.pi : math.pi,
      false,
    )
    ..close();
  canvas.drawPath(
    shape,
    Paint()
      ..shader = ui.Gradient.radial(
        Offset(r * 0.3, -r * 0.3),
        r * 1.5,
        const [Color(0xFFFFFBEA), Color(0xFFEBDDB8), Color(0xFFB9A67A)],
        const [0, 0.6, 1],
      ),
  );
  canvas.clipPath(shape);
  final spot = Paint()..color = const Color(0x40786854);
  for (final (x, y, s) in const [(-0.35, -0.3, 0.25), (0.3, -0.4, 0.16), (0.4, 0.25, 0.22), (-0.1, 0.45, 0.18)]) {
    canvas.drawCircle(Offset(x * r, y * r), s * r, spot);
  }
  canvas.restore();
}

/// The way from [from] towards [to] on the screen.
double screenAngle(Vec from, Vec to, Offset? Function(Vec v) place) {
  final d = from.dot(to);
  final near = Vec(
    from.x + 0.02 * (to.x - from.x * d),
    from.y + 0.02 * (to.y - from.y * d),
    from.z + 0.02 * (to.z - from.z * d),
  ).unit;
  final a = place(from);
  final b = place(near);
  return a == null || b == null ? 0 : (b - a).direction;
}

/// A dark strip of the village, seen all around from north through east: hills, firs, some houses.
/// [px] a degree, the ground begins at [ground]. Its two ends fit together.
void paintSurroundings(Canvas canvas, double px, double ground, double bottom) {
  final l = SkyLight(22.5);
  final w = 360 * px;
  double ridge(double x, double seed) {
    final a = 2 * math.pi * x / w;
    return 0.5 + 0.25 * math.sin(5 * a + seed) + 0.15 * math.sin(11 * a + seed * 2) + 0.10 * math.sin(23 * a + seed * 3);
  }

  void range(double tall, double seed, Color top, Color low) {
    final p = Path()..moveTo(0, bottom);
    for (var i = 0; i <= 360; i++) {
      final x = w * i / 360;
      p.lineTo(x, ground - tall * ridge(x, seed));
    }
    p
      ..lineTo(w, bottom)
      ..close();
    canvas.drawPath(p, Paint()..shader = ui.Gradient.linear(Offset(0, ground - tall), Offset(0, ground), [top, low]));
  }

  range(27, 1.2, const Color(0xFF2C3260), const Color(0xFF3A3C6A));
  range(16, 3.4, const Color(0xFF1C2648), const Color(0xFF202A4C));
  final fir = Paint()..color = const Color(0xFF101936);
  for (var i = 0; i < w / 10; i++) {
    if (scatter(i, 4) < 0.35) continue;
    final x = (i + scatter(i, 5)) * 10;
    final base = ground - 16 * ridge(x, 3.4) + 4;
    final h = 8 + 9 * scatter(i, 6);
    for (var k = 0; k < 3; k++) {
      final y = base - h * k * 0.27;
      final half = h * (0.34 - 0.08 * k);
      canvas.drawPath(Path()..addPolygon([Offset(x - half, y), Offset(x, y - h * 0.52), Offset(x + half, y)], true), fir);
    }
  }
  for (final (i, (from, to)) in const [(62.0, 118.0), (150.0, 172.0), (236.0, 300.0), (338.0, 354.0)].indexed) {
    paintVillage(canvas, l, from: from * px, to: to * px, ground: (_) => ground, scale: 0.8, seed: 3 + i * 7);
  }
  canvas.drawRect(Rect.fromLTRB(0, ground, w, bottom), Paint()..color = groundTone);
}

const groundTone = Color(0xFF0C1226);
