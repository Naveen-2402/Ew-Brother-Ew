import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import 'game_scene.dart';

/// The drawn side of Make the Number: numbers are iron ingots on the racks of a forge. The first
/// one flies onto the second, a hammer blow fuses them, and the result cools from white hot.
/// The room (shaders/forge_room.frag) is a still picture; the fire (forge_fire.frag), the ingots
/// (ingot.frag) and the sparks are drawn over it. The rules are in
/// domain/puzzles/make_number.dart.

const _ember = Color(0xFFFF8A2E);
const _glowing = Color(0xFFFFC27A);

/// Where everything stands, in px.
class ForgeLayout {
  ForgeLayout({required this.size, required EdgeInsets padding, required int count}) {
    unit = math.min(size.width, size.height * 0.62) / 360;
    plate = Rect.fromLTWH(size.width / 2 - 92 * unit, padding.top + 40, 184 * unit, 58 * unit);
    controls = size.height - padding.bottom - 12 - _controlsHeight;
    bench = controls - 14;
    final w = math.min(size.width - 52 * unit, 430 * unit);
    hearth = Rect.fromLTRB((size.width - w) / 2, plate.bottom + 62, (size.width + w) / 2, bench);
    final first = count <= 4 ? 2 : 3;
    final top = hearth.top + w * 0.09 + 8 * unit; // under the arch
    final bottom = hearth.bottom - 42 * unit; // above the coals
    final pitch = math.min(math.min((bottom - top) / 2, 112 * unit), (w - 14 * unit) / first);
    half = math.min(pitch * 0.41, 41 * unit);
    final y = (top + bottom - pitch) / 2;
    slots = [
      for (var i = 0; i < count; i++)
        i < first
            ? Offset(size.width / 2 + (i - (first - 1) / 2) * pitch, y)
            : Offset(size.width / 2 + (i - first - (count - first - 1) / 2) * pitch, y + pitch),
    ];
    racks = [y + half + 1.5 * unit, y + pitch + half + 1.5 * unit];
  }

  /// Steps so far, the four operations, then Undo / Restart / Hint.
  static const _controlsHeight = 20.0 + 8 + 56 + 10 + 48;

  final Size size;
  late final double unit;
  late final Rect plate;
  late final Rect hearth;
  late final double bench;

  /// Top of the buttons.
  late final double controls;

  /// Half the side of an ingot.
  late final double half;
  late final List<Offset> slots;
  late final List<double> racks;
}

/// A number on a rack.
class _Ingot {
  _Ingot(this.id, this.slot, this.value);

  final int id;
  final int slot;
  int value;
  double heat = 0;
  double pick = 0;
  double shown = 0;
}

/// The blow being played: [from] flies onto [onto], which then becomes [result].
class _Blow {
  _Blow(this.from, this.onto, this.result, this.done);

  final _Ingot from;
  final _Ingot onto;
  final _Ingot result;
  final VoidCallback done;
  double t = 0;
}

class _Sparks {
  _Sparks(this.slot, this.big);

  final int slot;
  final bool big;
  double age = 0;

  double get life => big ? 2.4 : 0.85;
}

/// What the forge looks like right now.
class ForgeStage {
  final _ingots = <_Ingot>[];
  final _sparks = <_Sparks>[];
  _Blow? _blow;

  /// The chosen ingot, and values a hint points at.
  int? picked;
  Set<int> hinted = const {};

  /// 0 to 1: how hard the fire burns.
  double fire = 0;

  /// 0 to 1: the last ingot turning to gold, and the plate lighting up.
  double gold = 0;

  /// Seconds since the win, or null.
  double? won;

  /// Shows exactly these numbers (a new level, undo, restart).
  void set(List<({int id, int slot, int value})> tiles) {
    _blow = null;
    won = null;
    _ingots.removeWhere((i) => !tiles.any((t) => t.id == i.id));
    for (final t in tiles) {
      if (!_ingots.any((i) => i.id == t.id)) _ingots.add(_Ingot(t.id, t.slot, t.value));
    }
  }

  /// Fuses [a] into [b]'s place as [id] with [value]. [onHit]: when the hammer lands.
  void fuse(int a, int b, {required int id, required int value, required VoidCallback onHit}) {
    _finish();
    final onto = _ingots.firstWhere((i) => i.id == b);
    _blow = _Blow(_ingots.firstWhere((i) => i.id == a), onto, _Ingot(id, onto.slot, value)..shown = 1, onHit);
  }

  /// Lets the hammer land now (the next step started before it did).
  void _finish() {
    final b = _blow;
    if (b == null) return;
    _blow = null;
    _ingots
      ..remove(b.from)
      ..remove(b.onto)
      ..add(b.result..heat = 1);
    fire = 1;
    _sparks.add(_Sparks(b.result.slot, false));
    b.done();
  }

  void celebrate() {
    won = 0;
    if (_ingots.isNotEmpty) _sparks.add(_Sparks(_ingots.first.slot, true));
  }

  /// Returns whether anything is still moving.
  bool step(double dt) {
    var moving = false;
    double to(double v, double goal, double seconds) {
      if (v == goal) return v;
      moving = true;
      return goal > v ? math.min(goal, v + dt / seconds) : math.max(goal, v - dt / seconds);
    }

    final b = _blow;
    if (b != null) {
      moving = true;
      b.t += dt / 0.30;
      if (b.t >= 1) _finish();
    }
    for (final i in _ingots) {
      i.shown = to(i.shown, 1, 0.28);
      i.heat = to(i.heat, 0, 1.5);
      i.pick = to(i.pick, i.id == picked ? 1 : (hinted.contains(i.value) ? 0.6 : 0), 0.14);
    }
    final w = won;
    gold = to(gold, w == null ? 0 : 1, 0.45);
    fire = to(fire, w == null ? 0 : (w < 1.6 ? 1 : 0.45), 1.3);
    for (final s in _sparks) {
      s.age += dt;
    }
    _sparks.removeWhere((s) => s.age > s.life);
    if (w != null && w < 3) {
      moving = true;
      won = w + dt;
    }
    return moving || _sparks.isNotEmpty;
  }
}

/// The smithy, painted once (see StillPicture).
class ForgeRoomPainter extends CustomPainter {
  ForgeRoomPainter({required this.layout, required this.room});

  final ForgeLayout layout;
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
        ..setFloat(2, l.hearth.left)
        ..setFloat(3, l.hearth.top)
        ..setFloat(4, l.hearth.right)
        ..setFloat(5, l.hearth.bottom)
        ..setFloat(6, l.plate.left)
        ..setFloat(7, l.plate.top)
        ..setFloat(8, l.plate.right)
        ..setFloat(9, l.plate.bottom)
        ..setFloat(10, l.bench)
        ..setFloat(11, l.racks[0])
        ..setFloat(12, l.racks[1])
        ..setFloat(13, 0);
      canvas.drawRect(Offset.zero & size, Paint()..shader = s);
      return;
    }
    final u = l.unit;
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF2A2024));
    canvas.drawRRect(
      RRect.fromRectAndCorners(l.hearth.inflate(16 * u), topLeft: Radius.circular(60 * u), topRight: Radius.circular(60 * u)),
      Paint()..color = const Color(0xFF5E463C),
    );
    canvas.drawRRect(
      RRect.fromRectAndCorners(l.hearth, topLeft: Radius.circular(48 * u), topRight: Radius.circular(48 * u)),
      Paint()..shader = ui.Gradient.linear(l.hearth.topCenter, l.hearth.bottomCenter, const [Color(0xFF120908), Color(0xFF8A2A0C)]),
    );
    for (final y in l.racks) {
      canvas.drawRect(Rect.fromLTRB(l.hearth.left, y - 2 * u, l.hearth.right, y + 2 * u), Paint()..color = const Color(0xFF8A5648));
    }
    canvas.drawRRect(RRect.fromRectAndRadius(l.plate, Radius.circular(13 * u)), Paint()..color = const Color(0xFF3A3A44));
    canvas.drawRect(Rect.fromLTRB(0, l.bench, size.width, size.height), Paint()..color = const Color(0xFF35200F));
  }

  @override
  bool shouldRepaint(ForgeRoomPainter old) => false;
}

class ForgePainter extends CustomPainter {
  ForgePainter({
    required this.stage,
    required this.layout,
    required this.target,
    required this.fire,
    required this.ingot,
    required this.time,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final ForgeStage stage;
  final ForgeLayout layout;
  final int target;
  final ui.FragmentShader? fire;
  final ui.FragmentShader? ingot;
  final double Function() time;

  @override
  void paint(Canvas canvas, Size size) {
    final l = layout;
    final now = time() % 1000;
    _fire(canvas, size, now);

    // The target, glowing on its plate; brighter once it's made.
    final lit = stage.gold;
    paintGlow(canvas, l.plate.center, l.plate.width * 0.62, _ember, 0.20 + 0.45 * lit);
    _text(
      canvas,
      'Make $target',
      l.plate.center,
      30 * l.unit,
      l.plate.width - 34 * l.unit,
      Color.lerp(_glowing, const Color(0xFFFFF3CC), lit)!,
      _ember,
    );

    final blow = stage._blow;
    for (final i in stage._ingots) {
      if (blow != null && i == blow.from) continue;
      final squeeze = blow != null && i == blow.onto ? 1 - 0.06 * Curves.easeIn.transform(blow.t.clamp(0.0, 1.0)) : 1.0;
      _ingot(canvas, i, l.slots[i.slot] - Offset(0, 6 * l.unit * i.pick), now, squeeze);
    }
    if (blow != null) {
      // Up in an arc, then down hard.
      final t = blow.t.clamp(0.0, 1.0);
      final a = l.slots[blow.from.slot];
      final b = l.slots[blow.onto.slot];
      final at = Offset.lerp(a, b, Curves.easeInOut.transform(t))! - Offset(0, l.half * 1.3 * math.sin(math.pi * math.pow(t, 0.8)));
      _ingot(canvas, blow.from, at, now, 1 + 0.12 * math.sin(math.pi * t), heat: 0.55 * t);
    }
    for (final s in stage._sparks) {
      _spark(canvas, s);
    }
  }

  void _fire(Canvas canvas, Size size, double now) {
    final l = layout;
    final s = fire;
    if (s == null) {
      paintGlow(canvas, l.hearth.bottomCenter, l.hearth.width * 0.6, _ember, 0.45 + 0.3 * stage.fire);
      return;
    }
    // The order of the uniforms in the shader file.
    s
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, l.hearth.left)
      ..setFloat(3, l.hearth.top)
      ..setFloat(4, l.hearth.right)
      ..setFloat(5, l.hearth.bottom)
      ..setFloat(6, now)
      ..setFloat(7, Curves.easeOut.transform(stage.fire));
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..blendMode = BlendMode.plus
        ..shader = s,
    );
  }

  void _ingot(Canvas canvas, _Ingot i, Offset at, double now, double scale, {double heat = 0}) {
    final h = layout.half;
    final hot = math.max(heat, i.heat * i.heat);
    final gold = stage.gold;
    final k = scale * Curves.easeOutBack.transform(i.shown) * (1 + 0.16 * gold);
    if (k <= 0) return;
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.scale(k);
    final s = ingot;
    if (s != null) {
      // The order of the uniforms in the shader file.
      s
        ..setFloat(0, h)
        ..setFloat(1, hot)
        ..setFloat(2, i.pick)
        ..setFloat(3, gold)
        ..setFloat(4, pick(i.id, 3))
        ..setFloat(5, now);
      canvas.drawRect(Rect.fromCircle(center: Offset.zero, radius: h * 1.7), Paint()..shader = s);
    } else {
      final r = RRect.fromRectAndRadius(Rect.fromCircle(center: Offset.zero, radius: h * 0.93), Radius.circular(h * 0.3));
      final body = Color.lerp(Color.lerp(const Color(0xFF34343E), const Color(0xFFB8862E), gold), const Color(0xFFFFB04A), hot)!;
      canvas.drawRRect(r, Paint()..color = body);
      canvas.drawRRect(
        r,
        Paint()
          ..color = Color.lerp(const Color(0xFF7A5A4C), _ember, i.pick)!
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 + 2 * i.pick,
      );
    }
    // Bright on cold iron; cut in dark when it's hot or gold.
    final dark = math.max(((hot - 0.35) * 4).clamp(0.0, 1.0), gold);
    _text(
      canvas,
      '${i.value}',
      Offset.zero,
      h * 0.92,
      h * 1.5,
      Color.lerp(Color.lerp(_glowing, const Color(0xFFFFF0D0), i.pick), const Color(0xFF2E0B02), dark)!,
      _ember.withValues(alpha: 1 - dark),
    );
    canvas.restore();
  }

  void _text(Canvas canvas, String text, Offset at, double size, double maxWidth, Color color, Color glow) {
    final t = TextPainter(
      text: TextSpan(
        text: text,
        style: ewText(size, 800, width: 88, color: color).copyWith(shadows: [Shadow(color: glow, blurRadius: size * 0.45)]),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas.save();
    canvas.translate(at.dx, at.dy);
    if (t.width > maxWidth) canvas.scale(maxWidth / t.width);
    t.paint(canvas, Offset(-t.width / 2, -t.height / 2));
    canvas.restore();
    t.dispose();
  }

  /// Hot metal thrown off by the hammer: short bright lines that fall.
  void _spark(Canvas canvas, _Sparks s) {
    final h = layout.half;
    final at = layout.slots[s.slot];
    final t = s.age / s.life;
    if (t >= 1) return;
    if (s.age < 0.16) paintGlow(canvas, at, h * 3.6, const Color(0xFFFFE0A8), 0.85 * (1 - s.age / 0.16));
    final ring = Curves.easeOut.transform((s.age / 0.4).clamp(0.0, 1.0));
    if (ring < 1) {
      canvas.drawCircle(
        at,
        h * (0.9 + 1.6 * ring),
        Paint()
          ..blendMode = BlendMode.plus
          ..color = const Color(0xFFFFB45C).withValues(alpha: 0.55 * (1 - ring))
          ..style = PaintingStyle.stroke
          ..strokeWidth = h * 0.12 * (1 - ring) + 0.5,
      );
    }
    final n = s.big ? 70 : 34;
    for (var k = 0; k < n; k++) {
      final own = s.big ? s.age - pick(k, 7) * 0.9 : s.age;
      final life = (s.big ? 1.3 : 0.45) * (0.55 + 0.45 * pick(k, 6));
      if (own <= 0 || own >= life) continue;
      final a = -math.pi * (0.06 + 0.88 * pick(k, 1)) + (k.isOdd ? 0 : 0.12);
      final speed = h * (s.big ? 5.2 : 6.4) * (0.35 + 0.65 * pick(k, 2));
      Offset where(double time) => at + Offset(math.cos(a) * speed * time, math.sin(a) * speed * time + h * 7.5 * time * time);
      final p = where(own);
      final tail = where(math.max(0, own - 0.035));
      final fade = 1 - own / life;
      final c = Color.lerp(const Color(0xFFFF6A1E), const Color(0xFFFFF2C4), fade)!;
      canvas.drawLine(
        tail,
        p,
        Paint()
          ..blendMode = BlendMode.plus
          ..color = c.withValues(alpha: math.min(1.0, fade * 1.6))
          ..strokeCap = StrokeCap.round
          ..strokeWidth = h * (0.035 + 0.04 * pick(k, 4)),
      );
      if (k % 4 == 0) paintGlow(canvas, p, h * 0.24, _ember, 0.55 * fade);
    }
  }

  @override
  bool shouldRepaint(ForgePainter old) => true;
}
