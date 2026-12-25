import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../../../domain/library.dart';
import '../../../../domain/puzzles/level_rng.dart';
import '../../today/sky_scene.dart' show SkyLight;
import '../scene_tools.dart';
import 'book_art.dart';

/// Colours and light of a room, handed to shaders/library_room.frag.
class _RoomLook {
  const _RoomLook(this.sky, this.wall, this.dado, this.tileA, this.tileB, this.tileC, {required this.rows});

  /// Light from an open roof instead of the windows.
  final bool sky;
  final Color wall;
  final Color dado;
  final Color tileA;
  final Color tileB;
  final Color tileC;

  /// Shelves in the bookcase: smaller rooms have fewer, with larger books.
  final int rows;
}

const _looks = {
  LibraryRoom.hall: _RoomLook(
    false, Color(0xFFD9C9A6), Color(0xFF1F6B5E), Color(0xFFE3D3A8), Color(0xFF8E2F2A), Color(0xFF1F5C54), rows: 2),
  LibraryRoom.courtyard: _RoomLook(
    true, Color(0xFFC9D3C0), Color(0xFF8A3B2C), Color(0xFFC9A24A), Color(0xFF23635A), Color(0xFFEADFC0), rows: 3),
  LibraryRoom.swing: _RoomLook(
    false, Color(0xFFC5CFDD), Color(0xFF2C4F86), Color(0xFFE6E2D2), Color(0xFF2E5C94), Color(0xFFB8452F), rows: 3),
  LibraryRoom.leaves: _RoomLook(
    false, Color(0xFFC98F5A), Color(0xFF5A2438), Color(0xFF6E2B2B), Color(0xFFD9A441), Color(0xFF2B2130), rows: 4),
  LibraryRoom.stars: _RoomLook(
    true, Color(0xFF8C86B8), Color(0xFF2B2658), Color(0xFF2F2A5E), Color(0xFFC9B8E8), Color(0xFFE0A63C), rows: 4),
};

/// Where the readers sit (metres across, metres away), in the order they arrive.
const _seats = {
  LibraryRoom.hall: [Offset(-0.8, 4), Offset(0.7, 3.7), Offset(-0.05, 4.9)],
  LibraryRoom.courtyard: [Offset(0.45, 3.8), Offset(1.3, 4.7), Offset(-0.4, 4.7)],
  LibraryRoom.swing: [Offset(0.15, 4.2), Offset(-1.2, 3.7), Offset(1.2, 3.9)], // the first one swings
  LibraryRoom.leaves: [Offset(-0.2, 3.7), Offset(0.75, 3.5), Offset(-0.85, 4.1)],
  LibraryRoom.stars: [Offset(-0.6, 3.7), Offset(0.25, 4.5), Offset(-1.3, 4.4)],
};

/// The camera of the shader (same numbers): metres in the room to pixels.
class _Camera {
  const _Camera(this.size);

  final Size size;

  static const depth = 7.2;

  /// Pixels per metre, [z] metres away.
  double scale(double z) => 0.83 / z * size.width;

  Offset at(double x, double y, double z) =>
      Offset(size.width / 2 + x * scale(z), size.height * 0.44 + (1.55 - y) * scale(z));
}

/// One room of the library: traced walls, floor and light (shaders/library_room.frag), with the
/// user's [books] in the case and [readers] children reading. A locked room lies in the dark.
class RoomScene extends StatefulWidget {
  const RoomScene({super.key, required this.room, required this.open, required this.books, required this.readers});

  final LibraryRoom room;
  final bool open;
  final List<Book> books;
  final int readers;

  @override
  State<RoomScene> createState() => _RoomSceneState();
}

class _RoomSceneState extends State<RoomScene> with SceneClock {
  ui.FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    loadShader('shaders/library_room.frag').then((s) {
      if (mounted) setState(() => _shader = s);
    });
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final day = SkyLight.held == null ? daylight(DateTime.now()) : SkyLight.now().day;
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: CustomPaint(
            painter: _WallsPainter(shader: _shader, room: widget.room, open: widget.open, day: day, clock: clock),
          ),
        ),
        RepaintBoundary(
          child: CustomPaint(
            painter: _FurniturePainter(room: widget.room, open: widget.open, day: day, books: widget.books),
          ),
        ),
        RepaintBoundary(
          child: CustomPaint(
            painter: _ReadersPainter(room: widget.room, open: widget.open, day: day, readers: widget.readers, clock: clock),
          ),
        ),
      ],
    );
  }
}

class _WallsPainter extends CustomPainter {
  _WallsPainter({
    required this.shader,
    required this.room,
    required this.open,
    required this.day,
    required this.clock,
  }) : super(repaint: clock);

  final ui.FragmentShader? shader;
  final LibraryRoom room;
  final bool open;
  final double day;
  final ValueNotifier<double> clock;

  @override
  void paint(Canvas canvas, Size size) {
    final look = _looks[room]!;
    final s = shader;
    if (s == null) {
      // Until the shader is there, or on a GPU that can't run it: wall, dado and floor.
      final cam = _Camera(size);
      final dim = open ? -0.35 + 0.2 * day : -0.85;
      final skirting = cam.at(0, 0, _Camera.depth).dy;
      final dado = cam.at(0, 1.02, _Camera.depth).dy;
      canvas.drawRect(Offset.zero & size, Paint()..color = shade(look.wall, dim));
      canvas.drawRect(Rect.fromLTRB(0, dado, size.width, skirting), Paint()..color = shade(look.dado, dim));
      canvas.drawRect(Rect.fromLTRB(0, skirting, size.width, size.height), Paint()..color = shade(look.tileB, dim));
      return;
    }
    // The order of the uniforms in the shader file.
    final values = [
      size.width, size.height, clock.value, day, open ? 1.0 : 0.0, look.sky ? 1.0 : 0.0, room.index.toDouble(),
      for (final c in [look.wall, look.dado, look.tileA, look.tileB, look.tileC]) ...[c.r, c.g, c.b],
    ];
    for (final (i, v) in values.indexed) {
      s.setFloat(i, v);
    }
    canvas.drawRect(Offset.zero & size, Paint()..shader = s);
  }

  @override
  bool shouldRepaint(_WallsPainter old) => old.shader != shader || old.open != open || old.day != day;
}

/// Paints [draw] in the light of the room: warm by day, dusky at night, nearly gone when locked.
void _lit(Canvas canvas, Size size, {required bool open, required double day, required VoidCallback draw}) {
  final tint = open
      ? Color.lerp(const Color(0x42281032), const Color(0x1F462814), day)!
      : const Color(0xDB0E0C22);
  canvas.saveLayer(Offset.zero & size, Paint()..colorFilter = ColorFilter.mode(tint, BlendMode.srcATop));
  draw();
  canvas.restore();
}

/// Paints [draw] and its reflection in the polished floor; [y] is where it stands.
void _mirrored(Canvas canvas, double y, VoidCallback draw) {
  canvas.saveLayer(null, Paint()..color = const Color(0x33FFFFFF));
  canvas.translate(0, 2 * y);
  canvas.scale(1, -1);
  draw();
  canvas.restore();
  draw();
}

/// Moves the canvas to a spot on the floor, 100 units to the metre.
void _standing(Canvas canvas, _Camera cam, Offset spot, VoidCallback draw, {double size = 1, bool flip = false}) {
  final p = cam.at(spot.dx, 0, spot.dy);
  final u = cam.scale(spot.dy) / 100 * size;
  canvas.save();
  canvas.translate(p.dx, p.dy);
  canvas.scale(flip ? -u : u, u);
  draw();
  canvas.restore();
}

Paint _fill(Color c) => Paint()..color = c;

Paint _pen(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round;

Paint _across(double from, double to, List<Color> colors, [List<double>? stops]) =>
    Paint()..shader = ui.Gradient.linear(Offset(from, 0), Offset(to, 0), colors, stops);

void _oval(Canvas canvas, double x, double y, double rx, double ry, Paint p) =>
    canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2), p);

void _shadow(Canvas canvas, double rx, double ry) => _oval(canvas, 0, 1, rx, ry, _fill(const Color(0x59000000)));

void _glow(Canvas canvas, Offset at, double r, double alpha) => canvas.drawCircle(
      at,
      r,
      Paint()
        ..shader = ui.Gradient.radial(
          at,
          r,
          [
            const Color(0xFFFFC86E).withValues(alpha: 0.75 * alpha),
            const Color(0xFFFFAA46).withValues(alpha: 0.25 * alpha),
            const Color(0x00FF963C),
          ],
          const [0, 0.25, 1],
        ),
    );

const _teak = Color(0xFF7A4423);
const _teakLight = Color(0xFFA8682F);
const _brass = [Color(0xFF6E4A16), Color(0xFFF6D27C), Color(0xFF6E4A16)];

/// What stands still: the bookcase with the user's books, and the room's own things.
class _FurniturePainter extends CustomPainter {
  _FurniturePainter({required this.room, required this.open, required this.day, required this.books});

  final LibraryRoom room;
  final bool open;
  final double day;
  final List<Book> books;

  @override
  void paint(Canvas canvas, Size size) {
    final cam = _Camera(size);
    void stand(double x, double z, void Function(Canvas) draw) => _mirrored(
          canvas,
          cam.at(0, 0, z).dy,
          () => _standing(canvas, cam, Offset(x, z), () => draw(canvas)),
        );
    _lit(canvas, size, open: open, day: day, draw: () {
      _mirrored(canvas, cam.at(0, 0, _Camera.depth).dy, () => _bookcase(canvas, cam));
      switch (room) {
        case LibraryRoom.hall:
          stand(1.35, 5.2, _pot);
        case LibraryRoom.courtyard:
          stand(-1.25, 4.9, _tulasi);
        case LibraryRoom.swing:
          break; // the swing moves: _ReadersPainter
        case LibraryRoom.leaves:
          stand(1, 4.9, _palmLeaves);
          stand(-1.35, 5, (c) => _standLamp(c, open));
        case LibraryRoom.stars:
          stand(1.05, 4.7, _telescope);
      }
    });
  }

  void _bookcase(Canvas canvas, _Camera cam) {
    final box = Rect.fromPoints(cam.at(-1.75, 3.02, _Camera.depth), cam.at(1.75, 0, _Camera.depth));
    canvas.drawRect(Rect.fromLTRB(box.left - 3, box.top - 4, box.right + 3, box.bottom), _fill(const Color(0xFF6B3A1E)));
    canvas.drawRect(Rect.fromLTRB(box.left, box.top, box.right, box.bottom - 3), _fill(const Color(0xFF160B09)));
    canvas.drawPath(
      Path()
        ..moveTo(box.left - 7, box.top - 3)
        ..lineTo(box.right + 7, box.top - 3)
        ..lineTo(box.right + 4, box.top - 8)
        ..quadraticBezierTo(box.center.dx, box.top - 17, box.left - 4, box.top - 8)
        ..close(),
      _fill(const Color(0xFF6B3A1E)),
    );
    canvas.drawRect(Rect.fromLTRB(box.left - 7, box.top - 4, box.right + 7, box.top - 2.4), _fill(const Color(0xFF8A5128)));
    final rows = _looks[room]!.rows;
    final high = (box.height - 3) / rows;
    final shelf = high * 0.86;
    // Its newest books, should it ever hold more than fit.
    var i = 0;
    final total = books.fold<double>(0, (s, b) => s + spineWidth(b, shelf) + 0.4);
    var over = total - rows * (box.width - 24);
    while (over > 0 && i < books.length) {
      over -= spineWidth(books[i++], shelf) + 0.4;
    }
    for (var r = 0; r < rows; r++) {
      final base = box.top + high * (r + 1) - 2.5;
      var x = box.left + 3;
      while (i < books.length && x + spineWidth(books[i], shelf) <= box.right - 3) {
        paintSpine(canvas, x, base, shelf, books[i]);
        x += spineWidth(books[i++], shelf) + 0.4;
      }
      canvas.drawRect(Rect.fromLTWH(box.left, base, box.width, 2.6), _fill(_teak));
      canvas.drawRect(Rect.fromLTWH(box.left, base, box.width, 0.7), _fill(_teakLight));
      canvas.drawRect(Rect.fromLTWH(box.left, base + 2.6, box.width, 1.6), _fill(const Color(0x73000000)));
    }
  }

  /// A brass water pot.
  static void _pot(Canvas canvas) {
    _shadow(canvas, 32, 6);
    canvas.drawPath(
      Path()
        ..moveTo(-14, 0)
        ..cubicTo(-44, -14, -36, -46, -11, -48)
        ..lineTo(-11, -56)
        ..lineTo(-17, -60)
        ..lineTo(17, -60)
        ..lineTo(11, -56)
        ..lineTo(11, -48)
        ..cubicTo(36, -46, 44, -14, 14, 0)
        ..close(),
      _across(
        -30, 30,
        const [Color(0xFF5E3A12), Color(0xFFF3CB74), Color(0xFFB07A2A), Color(0xFF4E2F10)],
        const [0, 0.35, 0.6, 1],
      ),
    );
    canvas.drawPath(
      Path()
        ..moveTo(-34, -26)
        ..quadraticBezierTo(0, -18, 34, -26),
      _pen(const Color(0x9946280A), 1.4),
    );
  }

  /// The tulasi plant on its painted pedestal, a small lamp in the niche.
  static void _tulasi(Canvas canvas) {
    _shadow(canvas, 40, 7);
    void block(double w, double y, double h, Color c) => canvas.drawRect(
          Rect.fromLTWH(-w / 2, y, w, h),
          _across(-w / 2, w / 2, [shade(c, 0.18), shade(c, -0.45)]),
        );
    block(68, -12, 12, const Color(0xFFB4552D));
    block(48, -62, 50, const Color(0xFFD9C08C));
    block(60, -72, 11, const Color(0xFFB4552D));
    for (var i = -1; i < 2; i++) {
      canvas.drawRect(Rect.fromLTWH(i * 16.0 - 3, -62, 6, 50), _fill(const Color(0xFF8F2F2A)));
    }
    canvas.drawRRect(
      RRect.fromRectAndCorners(
        const Rect.fromLTRB(-6, -42, 6, -22),
        topLeft: const Radius.circular(6),
        topRight: const Radius.circular(6),
      ),
      _fill(const Color(0xFF2A150D)),
    );
    _oval(canvas, 0, -28, 2, 4, _fill(const Color(0xFFFFD27F)));
    const greens = [Color(0xFF2F6B35), Color(0xFF417F3E), Color(0xFF5C9A48), Color(0xFF234F2D)];
    final r = LevelRng(7, 3);
    for (var i = 0; i < 46; i++) {
      final a = r.nextDouble() * 2 * math.pi;
      final d = math.sqrt(r.nextDouble());
      canvas.save();
      canvas.translate(math.cos(a) * d * 26, -100 + math.sin(a) * d * 28);
      canvas.rotate(a);
      _oval(canvas, 0, 0, 6.5, 3.8, _fill(greens[r.nextInt(4)]));
      canvas.restore();
    }
  }

  /// Palm-leaf books, tied with red thread, on a low table.
  static void _palmLeaves(Canvas canvas) {
    _shadow(canvas, 60, 8);
    for (final x in const [-50.0, 44.0]) {
      canvas.drawRect(Rect.fromLTWH(x, -14, 6, 14), _fill(const Color(0xFF4A2814)));
    }
    canvas.drawRect(const Rect.fromLTWH(-56, -20, 112, 7), _fill(_teak));
    canvas.drawRect(const Rect.fromLTWH(-56, -20, 112, 1.8), _fill(_teakLight));
    for (final (x, y, w) in const [(-48.0, -20.0, 58.0), (14.0, -20.0, 38.0), (-40.0, -34.0, 60.0), (-30.0, -48.0, 46.0)]) {
      canvas.drawRect(Rect.fromLTWH(x, y - 14, w, 14), _fill(const Color(0xFF4A2C16)));
      canvas.drawRect(Rect.fromLTWH(x + 1, y - 11.5, w - 2, 9), _fill(const Color(0xFFD3B171)));
      for (var i = 1; i < 6; i++) {
        canvas.drawLine(
            Offset(x + 1, y - 11.5 + i * 1.5), Offset(x + w - 1, y - 11.5 + i * 1.5), _pen(const Color(0xFF9A7A40), 0.6));
      }
      for (final f in const [0.3, 0.7]) {
        canvas.drawLine(Offset(x + w * f, y - 14), Offset(x + w * f, y), _pen(const Color(0xFFB4412F), 1.8));
      }
    }
  }

  /// The tall brass lamp (kuthu vilakku).
  static void _standLamp(Canvas canvas, bool burning) {
    if (burning) _glow(canvas, const Offset(0, -102), 80, 0.9);
    final brass = _across(-20, 20, _brass, const [0, 0.4, 1]);
    canvas.drawPath(
      Path()
        ..moveTo(-22, 0)
        ..quadraticBezierTo(-18, -10, -5, -12)
        ..lineTo(-3.5, -88)
        ..lineTo(3.5, -88)
        ..lineTo(5, -12)
        ..quadraticBezierTo(18, -10, 22, 0)
        ..close(),
      brass,
    );
    for (final y in const [-24.0, -46.0, -68.0]) {
      _oval(canvas, 0, y, 7, 3.4, brass);
    }
    _oval(canvas, 0, -90, 19, 5, brass);
    canvas.drawPath(Path()..addPolygon(const [Offset(-4, -92), Offset(0, -118), Offset(4, -92)], true), brass);
    if (!burning) return;
    for (final x in const [-15.0, -7.0, 7.0, 15.0]) {
      _flame(canvas, Offset(x, -92), 14, 0);
    }
  }

  static void _telescope(Canvas canvas) {
    _shadow(canvas, 36, 7);
    for (final foot in const [Offset(-28, 0), Offset(26, 1), Offset(4, -4)]) {
      canvas.drawLine(const Offset(0, -66), foot, _pen(const Color(0xFF6B3A1E), 5));
    }
    canvas.save();
    canvas.translate(0, -72);
    canvas.rotate(-0.75);
    final brass = Paint()
      ..shader = ui.Gradient.linear(
        const Offset(0, -11),
        const Offset(0, 11),
        const [Color(0xFF8A5E1C), Color(0xFFFBDC8E), Color(0xFF6A4514)],
        const [0, 0.35, 1],
      );
    canvas.drawRect(const Rect.fromLTWH(-42, -6, 34, 12), brass);
    canvas.drawRect(const Rect.fromLTWH(-10, -8, 42, 16), brass);
    canvas.drawRect(const Rect.fromLTWH(30, -10.5, 24, 21), brass);
    final dark = _fill(const Color(0xFF3A2130));
    canvas.drawRect(const Rect.fromLTWH(-12, -9, 4, 18), dark);
    canvas.drawRect(const Rect.fromLTWH(28, -11, 4, 22), dark);
    canvas.drawRect(const Rect.fromLTWH(-48, -4.5, 7, 9), dark);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_FurniturePainter old) =>
      old.room != room || old.open != open || old.day != day || old.books != books;
}

/// A flame standing on [foot], leaning by [sway].
void _flame(Canvas canvas, Offset foot, double h, double sway) => canvas.drawPath(
      Path()
        ..moveTo(foot.dx - h * 0.14, foot.dy)
        ..quadraticBezierTo(foot.dx + sway, foot.dy - h, foot.dx + h * 0.14, foot.dy)
        ..close(),
      _fill(const Color(0xFFFFEDB4)),
    );

/// What moves: the readers breathe, the swing swings, the hanging lamp flickers.
class _ReadersPainter extends CustomPainter {
  _ReadersPainter({
    required this.room,
    required this.open,
    required this.day,
    required this.readers,
    required this.clock,
  }) : super(repaint: clock);

  final LibraryRoom room;
  final bool open;
  final double day;
  final int readers;
  final ValueNotifier<double> clock;

  @override
  void paint(Canvas canvas, Size size) {
    final cam = _Camera(size);
    final t = clock.value;
    _lit(canvas, size, open: open, day: day, draw: () {
      if (!_looks[room]!.sky) _hangingLamp(canvas, cam, t);
      final swings = room == LibraryRoom.swing;
      if (swings) _swing(canvas, cam, t, readers > 0);
      // Far ones first.
      final seats = _seats[room]!.take(readers).indexed.skip(swings ? 1 : 0).toList()
        ..sort((a, b) => b.$2.dy.compareTo(a.$2.dy));
      for (final (i, spot) in seats) {
        _mirrored(
          canvas,
          cam.at(0, 0, spot.dy).dy,
          () => _standing(
            canvas, cam, spot, () => _paintReader(canvas, i + room.index, t + i), size: 0.8, flip: i.isOdd),
        );
      }
    });
  }

  void _hangingLamp(Canvas canvas, _Camera cam, double t) {
    final p = cam.at(0, 2.45, 4.3);
    final u = cam.scale(4.3);
    canvas.drawLine(cam.at(0, 3.7, 4.3), p - Offset(0, u * 0.2), _pen(const Color(0xFF8A6A2C), 1));
    if (open) _glow(canvas, p, u, (1 - day * 0.75) * (0.94 + 0.06 * math.sin(t * 7) * math.sin(t * 3.1)));
    canvas.save();
    canvas.translate(p.dx, p.dy);
    canvas.scale(u / 100);
    final brass = _across(-20, 20, _brass, const [0, 0.4, 1]);
    _oval(canvas, 0, 3, 21, 4.5, brass);
    canvas.drawPath(
      Path()
        ..moveTo(-13, 5)
        ..quadraticBezierTo(0, 20, 13, 5)
        ..close(),
      brass,
    );
    canvas.drawCircle(const Offset(0, 17), 2.5, brass);
    canvas.drawPath(
      Path()..addPolygon(const [Offset(-4, 0), Offset(-1.5, -22), Offset(1.5, -22), Offset(4, 0)], true),
      brass,
    );
    if (open) {
      for (final x in const [-17.0, -6.0, 6.0, 17.0]) {
        _flame(canvas, Offset(x, 0), 13, math.sin(t * 6 + x) * 0.8);
      }
    }
    canvas.restore();
  }

  /// The plank swing (oonjal) on its brass chains.
  void _swing(Canvas canvas, _Camera cam, double t, bool taken) {
    const z = 4.2;
    final top = cam.at(0.15, 3.65, z);
    final seat = cam.at(0.15, 0.5, z);
    final floor = cam.at(0.15, 0, z);
    final u = cam.scale(z);
    final length = seat.dy - top.dy;
    final angle = math.sin(t * 1.1) * 0.035;
    canvas.drawOval(
        Rect.fromCenter(center: floor, width: u * 1.1, height: u * 0.14), _fill(const Color(0x4D000000)));
    canvas.save();
    canvas.translate(top.dx, top.dy);
    canvas.rotate(angle);
    final chain = _pen(const Color(0xFFD9A94B), math.max(1, u * 0.018));
    for (final s in const [-1.0, 1.0]) {
      for (var y = 0.0; y < length; y += u * 0.072) {
        canvas.drawLine(Offset(s * u * 0.5, y), Offset(s * u * 0.5, math.min(length, y + u * 0.045)), chain);
      }
    }
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(-u * 0.58, length, u * 1.16, u * 0.08), const Radius.circular(2)),
      _fill(_teak),
    );
    canvas.drawRect(Rect.fromLTWH(-u * 0.58, length, u * 1.16, u * 0.018), _fill(const Color(0xFFB06C34)));
    if (taken) {
      canvas.translate(0, length);
      canvas.scale(u * 0.8 / 100);
      _paintReader(canvas, 1, t);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ReadersPainter old) =>
      old.room != room || old.open != open || old.day != day || old.readers != readers;
}

/// The mascot (0) and its friends: their skin and clothes.
const _friends = [
  (Color(0xFFA6E38E), Color(0xFFC2446F)),
  (Color(0xFFFFC46B), Color(0xFF2C5C97)),
  (Color(0xFFF58BB0), Color(0xFF3E8E3A)),
  (Color(0xFF8EC9FF), Color(0xFFB4552D)),
];
const _hairColor = Color(0xFF2A1A24);

/// A child sitting cross-legged over a book, about 95 units high, standing on the origin.
void _paintReader(Canvas canvas, int n, double t) {
  final who = n % _friends.length;
  final (skin, dress) = _friends[who];
  final breath = math.sin(t * 1.3 + n) * 0.8;
  _shadow(canvas, 46, 8);
  final legs = _fill(shade(dress, -0.32));
  for (final s in const [-1.0, 1.0]) {
    canvas.save();
    canvas.translate(s * 20, -7);
    canvas.rotate(-s * 0.12);
    _oval(canvas, 0, 0, 24, 10, legs);
    canvas.restore();
  }
  final body = Path()
    ..moveTo(-24, -8)
    ..quadraticBezierTo(-26, -44 - breath, -10, -48 - breath)
    ..lineTo(10, -48 - breath)
    ..quadraticBezierTo(26, -44 - breath, 24, -8)
    ..quadraticBezierTo(0, -1, -24, -8)
    ..close();
  canvas.drawPath(body, _fill(dress));
  canvas.drawPath(body, _across(-24, 24, const [Color(0x24FFFFFF), Color(0x00000000), Color(0x6614051E)], const [0, 0.5, 1]));

  canvas.save();
  canvas.translate(0, -70 - breath);
  final hair = _fill(_hairColor);
  if (who == 2) {
    for (final s in const [-1.0, 1.0]) {
      canvas.drawPath(
        Path()
          ..moveTo(s * 20, -4)
          ..quadraticBezierTo(s * 34, 10, s * 30, 30),
        _pen(_hairColor, 7),
      );
      canvas.drawCircle(Offset(s * 30, 30), 5, _fill(const Color(0xFFFFB547)));
    }
  }
  canvas.drawCircle(Offset.zero, 25, _fill(skin));
  canvas.drawCircle(
    Offset.zero,
    25,
    Paint()
      ..shader = ui.Gradient.radial(
        const Offset(-8, -8),
        34,
        const [Color(0x47FFFFFF), Color(0x00FFFFFF), Color(0x61280A32)],
        const [0, 0.5, 1],
      ),
  );
  final head = Rect.fromCircle(center: const Offset(0, -1), radius: 25.5);
  if (who == 1) {
    canvas.drawPath(
      Path()
        ..arcTo(head, math.pi * 1.02, math.pi * 0.96, true)
        ..quadraticBezierTo(8, -14, -4, -15)
        ..quadraticBezierTo(-16, -14, -25, -3)
        ..close(),
      hair,
    );
  } else if (who == 2) {
    canvas.drawPath(
      Path()
        ..arcTo(head, math.pi, math.pi, true)
        ..quadraticBezierTo(14, -16, 0, -19)
        ..quadraticBezierTo(-14, -16, -25.5, -1)
        ..close(),
      hair,
    );
  } else if (who == 3) {
    for (final p in const [Offset(-12, -23), Offset(-4, -27), Offset(4, -27), Offset(12, -23)]) {
      canvas.drawCircle(p, 6, hair);
    }
    canvas.drawPath(
      Path()
        ..arcTo(Rect.fromCircle(center: const Offset(0, -6), radius: 23), math.pi * 1.12, math.pi * 0.76, true)
        ..close(),
      hair,
    );
  }
  canvas.drawPath(
    Path()
      ..moveTo(-14, 2)
      ..quadraticBezierTo(-9.5, 6, -5, 2)
      ..moveTo(5, 2)
      ..quadraticBezierTo(9.5, 6, 14, 2)
      ..moveTo(-3.5, 11)
      ..quadraticBezierTo(0, 13.5, 3.5, 11),
    _pen(const Color(0xFF1C1524), 2.8),
  );
  if (who == 3) {
    for (final s in const [-1.0, 1.0]) {
      canvas.drawCircle(Offset(s * 9.5, 3), 8, _pen(const Color(0xFF4A2B1A), 1.8));
    }
  }
  canvas.restore();

  // The book on its lap.
  canvas.save();
  canvas.translate(0, -24 - breath * 0.5);
  canvas.drawPath(
    Path()
      ..addPolygon(const [Offset(-25, -11), Offset(0, -5), Offset(25, -11), Offset(25, 8), Offset(0, 14), Offset(-25, 8)], true),
    _fill(BookLook(n + 40).cloth),
  );
  for (final s in const [-1.0, 1.0]) {
    canvas.drawPath(
      Path()
        ..moveTo(0, -6)
        ..quadraticBezierTo(s * 11, -15, s * 23, -12)
        ..lineTo(s * 23, 5)
        ..quadraticBezierTo(s * 11, 2, 0, 11)
        ..close(),
      _fill(const Color(0xFFF2ECE3)),
    );
    canvas.drawCircle(Offset(s * 24, 4), 5.5, _fill(skin));
  }
  canvas.restore();
}
