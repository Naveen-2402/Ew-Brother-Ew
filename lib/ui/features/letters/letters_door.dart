import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../data/letters_repository.dart';
import '../../../domain/letters.dart';
import '../../../domain/models.dart' show LettersLook;
import '../../app_controller.dart';
import '../../core/widgets/page_parts.dart';
import '../play/game_scene.dart';
import '../today/doors.dart';
import '../today/sky_scene.dart' show scatter;
import 'letter_art.dart';
import 'letters_screen.dart';

/// Today's way to the Letters page: whether one came back.
class LettersDoor extends StatelessWidget {
  const LettersDoor({super.key});

  @override
  Widget build(BuildContext context) {
    final (today, look) = context.select<AppController, (String, LettersLook)>((a) => (a.today, a.settings.lettersLook));
    return FromData<List<Letter>>(
      load: context.read<LettersRepository>().all,
      builder: (context, letters) {
        final back = letters?.where((l) => l.isBack(today)).length ?? 0;
        final away = letters?.where((l) => l.isAway(today)).length ?? 0;
        return Door(
          title: 'Letters',
          line: letters == null
              ? ''
              : back > 0
                  ? '$back came back'
                  : away > 0
                      ? '$away ${look == LettersLook.sea ? 'at sea' : 'on the way'}'
                      : 'Write to yourself',
          news: back > 0,
          painter: LettersDoorPainter(look),
          onTap: () => openLetters(context),
        );
      },
    );
  }
}

/// A bottle under the moon, or a letter on the post office's wall.
class LettersDoorPainter extends CustomPainter {
  const LettersDoorPainter(this.look);

  final LettersLook look;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    // In the middle of a narrow door, right of the words on a wide one.
    final wide = w > h * 1.5;
    final x = w * (wide ? 0.72 : 0.5);
    if (look == LettersLook.post) {
      paintWall(canvas, Offset.zero & size, const Color(0xFF4A3040), 6, 5);
      paintGlow(canvas, Offset(x, h * 0.34), 90, const Color(0xFFFFB860), 0.35);
      paintEnvelope(canvas, Offset(x, h * (wide ? 0.5 : 0.36)), 66, -0.07);
      return;
    }
    final hz = h * 0.3;
    canvas.drawRect(
      Rect.fromLTRB(0, 0, w, hz),
      Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, hz), const [Color(0xFF121A3E), Color(0xFF4A4478)]),
    );
    canvas.drawRect(
      Rect.fromLTRB(0, hz, w, h),
      Paint()..shader = ui.Gradient.linear(Offset(0, hz), Offset(0, h), const [Color(0xFF3A4A86), Color(0xFF12204A)]),
    );
    final moon = Offset(w * (wide ? 0.86 : 0.78), hz * 0.5);
    canvas.drawCircle(moon, 8, Paint()..color = const Color(0xFFF4EAC8));
    paintGlow(canvas, moon, 30, const Color(0xFFFFF0D0), 0.4);
    final light = Paint();
    for (var i = 0; i < 30; i++) {
      final t = scatter(i, 3);
      light.color = const Color(0xFFFFF0C8).withValues(alpha: 0.4 * (1 - t * 0.6));
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(moon.dx + (scatter(i, 4) - 0.5) * (8 + 40 * t), hz + 2 + t * (h - hz)),
          width: 6 + 16 * t * scatter(i, 5),
          height: 1.6,
        ),
        light,
      );
    }
    paintBottle(canvas, Offset(x - 4, h * (wide ? 0.62 : 0.5)), wide ? 1.1 : 0.95, -0.14);
  }

  @override
  bool shouldRepaint(LettersDoorPainter old) => old.look != look;
}
