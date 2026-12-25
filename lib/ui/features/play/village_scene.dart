import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import 'game_scene.dart';

/// The Play tab as a village at night: a path winds past one place per game, and stars light the
/// windows. The land and the places (shaders/village_map.frag, village_place.frag) are one still
/// picture; smoke, firelight and fireflies are drawn over it. Each game's name stands in the
/// meadow as letters made of what the game is made of (village_name.frag).

/// How many places there are, in the order of uKind in village_place.frag.
const villagePlaces = 8;

/// How lit a place is (0 to 1) with [earned] of the [full] stars that light all of it. The first
/// star already lights something, and early ones count most.
double villageLight(int earned, int full) => earned <= 0 ? 0 : 0.12 + 0.88 * math.sqrt(math.min(1, earned / full));

/// Where everything stands, in px.
class VillageLayout {
  /// [top]: height of the status bar. [text]: the text scale, for taller rows. [foot]: what the bar
  /// at the bottom covers; the land goes on behind it.
  VillageLayout({required this.width, required double top, required double text, double foot = 0}) {
    unit = math.min(width, 480) / 360;
    head = top + 132 * math.max(unit, text);
    row = math.max(212 * text, 198 * unit);
    swing = width * 0.24;
    gap = 124 * unit;
    river = head + 4.70 * row + 74 * unit;
    height = head + villagePlaces * row + gap + 10 + foot;
  }

  final double width;
  late final double unit;

  /// Where the sky ends.
  late final double head;
  late final double row;
  late final double swing;
  late final double river;

  /// Extra land for the river, between the puzzles and the quick games.
  late final double gap;
  late final double height;

  double get scale => 62 * unit;

  bool left(int place) => place.isEven;

  /// The middle of a place.
  Offset at(int place) =>
      Offset(width / 2 + (left(place) ? -swing : swing), head + (place + 0.42) * row + (place < 5 ? 0 : gap));

  /// The name and the words beside it, level with the building (it stands a little below [at]).
  Rect sign(int place) {
    final middle = at(place);
    final far = scale * 1.24;
    final w = math.min(340.0, width / 2 + swing - far - 12);
    return Rect.fromLTWH(
      left(place) ? middle.dx + far : middle.dx - far - w,
      middle.dy + scale * 0.14 - row * 0.36,
      w,
      row * 0.72,
    );
  }
}

class VillagePainter extends CustomPainter {
  VillagePainter({required this.layout, required this.lights, required this.map, required this.place});

  final VillageLayout layout;

  /// 0 to 1 per place.
  final List<double> lights;
  final ui.FragmentShader? map;
  final ui.FragmentShader? place;

  @override
  void paint(Canvas canvas, Size size) {
    final l = layout;
    final m = map;
    final s = place;
    if (m != null) {
      // The order of the uniforms in the shader file.
      m
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, l.head)
        ..setFloat(3, l.row)
        ..setFloat(4, l.unit)
        ..setFloat(5, l.swing)
        ..setFloat(6, l.river)
        ..setFloat(7, l.gap);
      canvas.drawRect(Offset.zero & size, Paint()..shader = m);
    } else {
      canvas.drawRect(
        Rect.fromLTRB(0, 0, size.width, l.head),
        Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, l.head), const [Color(0xFF060A1C), Color(0xFF2A2C50)]),
      );
      canvas.drawRect(Rect.fromLTRB(0, l.head, size.width, size.height), Paint()..color = const Color(0xFF14272A));
      canvas.drawRect(Rect.fromLTRB(0, l.river - 18, size.width, l.river + 18), Paint()..color = const Color(0xFF123350));
      final path = Path()..moveTo(size.width / 2, l.head);
      var from = Offset(size.width / 2, l.head);
      for (var i = 0; i < villagePlaces; i++) {
        final roof = l.at(i) - Offset(0, l.scale * 0.7);
        if (i == 5) {
          from += Offset(0, l.gap); // straight over the river first
          path.lineTo(from.dx, from.dy);
        }
        final half = (from.dy + roof.dy) / 2;
        path.cubicTo(from.dx, half, roof.dx, half, roof.dx, roof.dy);
        from = l.at(i) + Offset(0, l.scale * 0.8);
        path.lineTo(from.dx, from.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = const Color(0xFF6A6470)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 24 * l.unit,
      );
    }
    for (var i = 0; i < villagePlaces; i++) {
      // The meadow is darker under the words, so they stay easy to read.
      final words = l.sign(i);
      canvas.save();
      canvas.translate(words.center.dx, words.center.dy);
      canvas.scale(words.width * 0.66, words.height * 0.68);
      canvas.drawCircle(
        Offset.zero,
        1,
        Paint()
          ..shader = ui.Gradient.radial(
            Offset.zero,
            1,
            const [Color(0xA6060E18), Color(0x73060E18), Color(0x00060E18)],
            const [0, 0.6, 1],
          ),
      );
      canvas.restore();
    }
    for (var i = 0; i < villagePlaces; i++) {
      final at = l.at(i);
      canvas.save();
      canvas.translate(at.dx, at.dy);
      if (s != null) {
        s
          ..setFloat(0, l.scale)
          ..setFloat(1, i.toDouble())
          ..setFloat(2, lights[i]);
        canvas.drawRect(Rect.fromLTRB(-l.scale * 1.25, -l.scale * 1.35, l.scale * 1.25, l.scale * 1.25), Paint()..shader = s);
      } else {
        final k = l.scale;
        canvas.drawRect(Rect.fromLTRB(-k * 0.5, -k * 0.1, k * 0.5, k * 0.8), Paint()..color = const Color(0xFF7A6A66));
        canvas.drawPath(Path()..addPolygon([Offset(-k * 0.65, -k * 0.1), Offset(0, -k * 0.8), Offset(k * 0.65, -k * 0.1)], true), Paint()..color = const Color(0xFF4E3F5E));
        canvas.drawRect(
          Rect.fromCircle(center: Offset(0, k * 0.3), radius: k * 0.16),
          Paint()..color = Color.lerp(const Color(0xFF1A2236), const Color(0xFFFFC266), lights[i])!,
        );
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(VillagePainter old) => false;
}

/// Smoke, firelight and fireflies.
class VillageLifePainter extends CustomPainter {
  VillageLifePainter({required this.layout, required this.lights, required this.time, required Listenable repaint})
      : super(repaint: repaint);

  final VillageLayout layout;
  final List<double> lights;
  final double Function() time;

  /// Chimneys: which place, and where on it.
  static const _chimneys = [(1, Offset(0.31, -0.88)), (3, Offset(0.40, -1.04)), (7, Offset(-0.37, -0.76))];

  /// Things that burn: which place, where, how wide, colour.
  static const _fires = [
    (0, Offset(-0.40, 0.40), 0.55, Color(0xFFFFB050)),
    (3, Offset(0.16, 0.62), 0.85, Color(0xFFFF7A2A)),
    (4, Offset(0, -0.10), 0.70, Color(0xFFFF8A34)),
    (5, Offset(0, -0.31), 0.50, Color(0xFFFFD890)),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final now = time() % 1000;
    final l = layout;
    for (final (place, at, radius, color) in _fires) {
      final lit = lights[place];
      final strength = (0.10 + 0.22 * math.min(1, lit * 2)) * (0.75 + 0.25 * math.sin(now * 5.3 + place) * math.sin(now * 3.1 + place * 2));
      paintGlow(canvas, l.at(place) + at * l.scale, l.scale * radius, color, strength);
    }
    for (final (place, at) in _chimneys) {
      if (lights[place] == 0) continue; // nobody home yet
      final top = l.at(place) + at * l.scale;
      for (var k = 0; k < 7; k++) {
        final t = (now * 0.13 + k / 7) % 1;
        final p = top + Offset((0.10 * math.sin(t * 5 + k) + 0.34 * t * t) * l.scale, -0.95 * t * l.scale);
        final tint = place == 1 ? const Color(0xFF9CE0A8) : const Color(0xFFC8CCE0);
        canvas.drawCircle(
          p,
          l.scale * (0.045 + 0.13 * t),
          Paint()..color = tint.withValues(alpha: 0.20 * math.min(1.0, t * 6) * (1 - t)),
        );
      }
    }
    for (var k = 0; k < 34; k++) {
      final y = l.head + 20 + (size.height - l.head - 40) * ((k + pick(k, 1)) / 34);
      final home = Offset(size.width * (0.06 + 0.88 * pick(k, 2)), y);
      final p = home + Offset(math.sin(now * 0.31 + k * 1.7) * 26, math.sin(now * 0.47 + k * 2.3) * 13) * l.unit;
      final on = math.pow(math.max(0.0, math.sin(now * 0.9 + k * 2.1)), 3).toDouble();
      if (on < 0.02) continue;
      paintGlow(canvas, p, 9 * l.unit, const Color(0xFFE6FF8A), 0.55 * on);
      canvas.drawCircle(p, 1.3 * l.unit, Paint()..color = const Color(0xFFF6FFD0).withValues(alpha: on));
    }
  }

  @override
  bool shouldRepaint(VillageLifePainter old) => true;
}

/// How the letters of a name are built, per place: their sides, their lit top edge, the light they
/// give off, and a plain face for phones without shaders.
const _letters = [
  (side: Color(0xFF1D5F94), lip: Color(0xFFFFFFFF), glow: Color(0xFF59D6FF), face: Color(0xFFA6E4FF)),
  (side: Color(0xFF1D5A3A), lip: Color(0xFFD9F5E6), glow: Color(0xFF6DFF8A), face: Color(0xFF7BE06A)),
  (side: Color(0xFF6B4038), lip: Color(0xFFFFE8CC), glow: Color(0xFFFFB45C), face: Color(0xFFF0C090)),
  (side: Color(0xFF5A1608), lip: Color(0xFFFFC070), glow: Color(0xFFFF6A1E), face: Color(0xFFFF8A2E)),
  (side: Color(0xFF7A2A18), lip: Color(0xFFFFE3A0), glow: Color(0xFFFF9A5C), face: Color(0xFFFFA04A)),
  (side: Color(0xFF6B3C0C), lip: Color(0xFFFFF3C4), glow: Color(0xFFFFC75C), face: Color(0xFFF0B848)),
  (side: Color(0xFF241C66), lip: Color(0xFFC3CCFF), glow: Color(0xFF8D8DFF), face: Color(0xFFA29CF0)),
  (side: Color(0xFF8D6F4C), lip: Color(0xFFFFFAF0), glow: Color(0xFFFFD9A0), face: Color(0xFFF7EAD0)),
];

/// A game's name as solid letters standing in the meadow.
class NamePainter extends CustomPainter {
  NamePainter({required this.place, required this.name, required this.fontSize, required this.light, required this.shader, this.align = TextAlign.left});

  final int place;

  /// With its line breaks.
  final String name;
  final double fontSize;

  /// 0 to 1: the stars earned.
  final double light;
  final ui.FragmentShader? shader;

  /// Toward the building the name belongs to.
  final TextAlign align;

  /// Height of one line, in font sizes.
  static const _tall = 0.94;

  static TextPainter _text(String name, double fontSize, Color color, {List<Shadow>? shadows, TextAlign align = TextAlign.left}) =>
      TextPainter(
        text: TextSpan(
          text: name,
          style: ewText(fontSize, 800, width: 75, color: color, height: _tall).copyWith(shadows: shadows),
        ),
        textAlign: align,
        textDirection: TextDirection.ltr,
      )..layout();

  /// The biggest letters up to [most] px that fit in [width], and the size they take.
  static (double fontSize, Size size) fit(String name, double most, double width) {
    final t = _text(name, most, const Color(0xFFFFFFFF));
    final k = math.min(1.0, width / t.width);
    final size = Size(t.width * k, t.height * k);
    t.dispose();
    return (most * k, size);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final look = _letters[place];
    final deep = fontSize * 0.13;
    void draw(Color color, Offset at, [List<Shadow>? shadows]) {
      final t = _text(name, fontSize, color, shadows: shadows, align: align);
      t.paint(canvas, at);
      t.dispose();
    }

    // The sides, one copy per half px, with the shadow on the grass and the glow around it.
    draw(look.side, Offset(0, deep), [
      Shadow(color: look.glow.withValues(alpha: 0.30 + 0.35 * light), blurRadius: fontSize * 0.55),
      Shadow(color: const Color(0xCC000000), blurRadius: fontSize * 0.14, offset: Offset(fontSize * 0.08, fontSize * 0.12)),
    ]);
    for (var y = deep - 0.5; y > 0; y -= 0.5) {
      draw(look.side, Offset(0, y));
    }
    draw(look.lip, const Offset(0, -1));
    final s = shader;
    if (s == null) {
      draw(look.face, Offset.zero);
      return;
    }
    final all = (Offset.zero & size).inflate(fontSize * 0.2);
    canvas.saveLayer(all, Paint());
    draw(const Color(0xFFFFFFFF), Offset.zero);
    // The order of the uniforms in the shader file.
    s
      ..setFloat(0, fontSize * _tall)
      ..setFloat(1, place.toDouble())
      ..setFloat(2, light);
    canvas.drawRect(
      all,
      Paint()
        ..blendMode = BlendMode.srcIn
        ..shader = s,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(NamePainter old) =>
      old.name != name || old.fontSize != fontSize || old.light != light || old.shader != shader;
}

/// The lantern beside a game's level: dark until the first level is solved.
class LanternPainter extends CustomPainter {
  LanternPainter({required this.lit});

  final bool lit;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 14, size.height / 20);
    if (lit) paintGlow(canvas, const Offset(7, 12), 21, const Color(0xFFFFB450), 0.60);
    canvas.drawArc(
      const Rect.fromLTWH(3.8, 1, 6.4, 6.4),
      math.pi,
      math.pi,
      false,
      Paint()
        ..color = const Color(0xFFB98A4A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
    canvas.drawRect(const Rect.fromLTWH(3, 6.4, 8, 10.8), Paint()..color = lit ? const Color(0xFFFFD27A) : const Color(0xFF26344A));
    if (lit) canvas.drawOval(const Rect.fromLTWH(5, 8.2, 4, 7.4), Paint()..color = const Color(0xFFFFF6D8));
    final iron = Paint()..color = const Color(0xFF7A5530);
    canvas.drawRect(const Rect.fromLTWH(2, 4.2, 10, 2.4), iron);
    canvas.drawRect(const Rect.fromLTWH(2, 17, 10, 2.4), iron);
    canvas.restore();
  }

  @override
  bool shouldRepaint(LanternPainter old) => old.lit != lit;
}
