import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../data/last_repository.dart';
import '../../../domain/last_time.dart';
import '../../../domain/models.dart' show LastLook;
import '../../app_controller.dart';
import '../../core/widgets/page_parts.dart';
import '../today/doors.dart';
import '../today/sky_scene.dart' show scatter;
import 'last_scene.dart';
import 'last_screen.dart';

/// Today's way to the Last time page: how many things wait.
class LastDoor extends StatelessWidget {
  const LastDoor({super.key});

  @override
  Widget build(BuildContext context) {
    final (today, look) = context.select<AppController, (String, LastLook)>((a) => (a.today, a.settings.lastLook));
    return FromData<List<LastThing>>(
      load: context.read<LastRepository>().all,
      builder: (context, things) {
        final waiting = things?.where((t) => t.waiting(today)).length ?? 0;
        return Door(
          title: 'Last time',
          line: switch (things) {
            null => '',
            [] => 'When did I last...?',
            _ => waiting == 0 ? 'All good' : '$waiting waiting',
          },
          news: waiting > 0,
          painter: LastDoorPainter(look),
          onTap: () => openLast(context),
        );
      },
    );
  }
}

/// A bright and a dark jar on a branch, or two hourglasses.
class LastDoorPainter extends CustomPainter {
  const LastDoorPainter(this.look);

  final LastLook look;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final jars = look == LastLook.jars;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(0, h),
          jars ? const [Color(0xFF101A3C), Color(0xFF3A3868)] : const [Color(0xFF1C1638), Color(0xFF4A2E58)],
        ),
    );
    final dot = Paint();
    for (var i = 0; i < w * h / 700; i++) {
      dot.color = (jars ? const Color(0xFFDCE8FF) : const Color(0xFFFFE0B0)).withValues(alpha: 0.15 + 0.4 * scatter(i, 13));
      canvas.drawCircle(Offset(scatter(i, 11) * w, scatter(i, 12) * h * 0.8), 0.4 + 0.5 * scatter(i, 14), dot);
    }
    // Side by side in a narrow door, right of the words in a wide one.
    final wide = w > h * 1.5;
    final (a, b) = wide ? (w * 0.64, w * 0.85) : (w * 0.30, w * 0.72);
    if (!jars) paintBoard(canvas, Rect.fromLTRB(wide ? w * 0.5 : 0, 76, w, 81));
    if (jars) paintBranch(canvas, w, 7, 2);
    for (final (x, fresh, k) in [(a, 0.9, 0.72), (b, 0.12, 0.6)]) {
      canvas.save();
      if (jars) {
        canvas.translate(x, 6 + 62 * k);
        canvas.scale(k);
        paintJar(canvas, fresh: fresh, flies: fliesFor(fresh), seed: x.round(), now: 2);
      } else {
        canvas.translate(x, 76 - 6 * k);
        canvas.scale(k);
        paintHourglass(canvas, fresh, fresh > 0.5 ? const Color(0xFF7ADCC0) : const Color(0xFFFF8A5A));
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(LastDoorPainter old) => old.look != look;
}
