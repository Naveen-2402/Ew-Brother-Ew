import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../domain/cities.dart';
import '../../../domain/sky.dart';
import '../../app_controller.dart';
import '../play/game_scene.dart';
import '../today/doors.dart';
import '../today/sky_scene.dart';
import 'sky_now.dart';
import 'tonight_screen.dart';

/// Today's way to the Tonight page, with the best thing to see this evening.
class TonightDoor extends StatefulWidget {
  const TonightDoor({super.key, required this.now});

  final DateTime now;

  @override
  State<TonightDoor> createState() => _TonightDoorState();
}

class _TonightDoorState extends State<TonightDoor> {
  /// The line and what it was worked out for.
  (String, String)? _done;

  String _line(City? place, String name) {
    final now = widget.now;
    final key = '$name ${now.day} ${now.hour} ${now.minute ~/ 10}';
    if (_done?.$1 != key) _done = (key, tonightLine(place ?? guessCity(now.timeZoneOffset), now));
    return _done!.$2;
  }

  @override
  Widget build(BuildContext context) {
    final (here, city) = context.select<AppController, (String, String)>((a) => (a.settings.skyHere, a.settings.skyCity));
    return Door(title: 'Tonight', line: _line(skyPlace(here, city), '$here $city'), painter: const _DoorPainter(), onTap: () => openTonight(context));
  }
}

/// "Jupiter is up" (by day: "this evening"), or the moon.
String tonightLine(City city, DateTime now) {
  final dark = Sky.nextDark(now, city.lat, city.lon);
  final sky = Sky(dark, city.lat, city.lon);
  for (final w in Wanderer.night) {
    if (w.isPlanet && sky.of(w).height > SkyNow.lowest) return '${w.label} ${dark == now ? 'is up' : 'this evening'}';
  }
  return moonName(sky.at);
}

/// Orion over the village.
class _DoorPainter extends CustomPainter {
  const _DoorPainter();

  static const _stars = [(-50.0, -70.0), (34.0, -74.0), (-14.0, 2.0), (4.0, -2.0), (22.0, -8.0), (-38.0, 72.0), (52.0, 62.0), (-4.0, -104.0)];
  static const _lines = [(0, 1), (0, 2), (1, 4), (2, 3), (3, 4), (2, 5), (4, 6), (5, 6), (0, 7), (1, 7)];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, h),
          const [Color(0xFF0A1030), Color(0xFF34346C), Color(0xFF6A4E80)],
          const [0, 0.7, 1],
        ),
    );
    final dot = Paint();
    for (var i = 0; i < w * h / 420; i++) {
      dot.color = const Color(0xFFDCE8FF).withValues(alpha: 0.25 + 0.5 * scatter(i, 7));
      canvas.drawCircle(Offset(scatter(i, 5) * w, scatter(i, 6) * h * 0.85), 0.4 + 0.5 * scatter(i, 8), dot);
    }
    canvas.save();
    // In the middle of a narrow door, right of the words on a wide one.
    final wide = w > h * 1.5;
    canvas.translate(w * (wide ? 0.62 : 0.5), h * (wide ? 0.47 : 0.38));
    canvas.scale(math.min(h * (wide ? 0.0042 : 0.0034), w * 0.0055));
    final line = Paint()
      ..color = const Color(0x99AAC3FF)
      ..strokeWidth = 2;
    for (final (a, b) in _lines) {
      canvas.drawLine(Offset(_stars[a].$1, _stars[a].$2), Offset(_stars[b].$1, _stars[b].$2), line);
    }
    for (final (i, (x, y)) in _stars.indexed) {
      paintGlow(canvas, Offset(x, y), 24, i == 0 ? const Color(0xFFFFB890) : const Color(0xFFBFD4FF), 0.7);
      canvas.drawCircle(Offset(x, y), 5, dot..color = i == 0 ? const Color(0xFFFFD0A8) : const Color(0xFFF2F6FF));
    }
    canvas.restore();
    final l = SkyLight(22.5);
    canvas.drawPath(hills(size, h - 6, 24, 60, 3.4), Paint()..color = const Color(0xFF1C2648));
    paintVillage(canvas, l, from: w * (wide ? 0.72 : 0.3), to: w - 6, ground: (_) => h - 8, scale: 0.7, seed: 3);
    canvas.drawRect(Rect.fromLTRB(0, h - 8, w, h), Paint()..color = groundTone);
  }

  @override
  bool shouldRepaint(_DoorPainter old) => false;
}
