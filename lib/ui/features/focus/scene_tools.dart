import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme.dart';

/// Shared by the drawn scenes: the focus timer, the library and the treats.

/// Seconds for things that drift (clouds, dust, lamp flames). 15 steps a second are plenty, and
/// a scene can stay open for 2 hours: a full 60 would cost battery for nothing. Stops in the
/// background and when the phone has animations off.
mixin SceneClock<T extends StatefulWidget> on State<T> {
  final clock = ValueNotifier<double>(20);
  Timer? _timer;
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(onShow: _run, onHide: _stop);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run();
  }

  void _run() {
    _stop();
    if (MediaQuery.disableAnimationsOf(context)) return;
    const step = Duration(milliseconds: 66);
    _timer = Timer.periodic(step, (_) => clock.value += step.inMilliseconds / 1000);
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  @override
  void dispose() {
    _stop();
    _life.dispose();
    clock.dispose();
    super.dispose();
  }
}

final _programs = <String, ui.FragmentProgram>{};

/// The shader in [asset], or null on a GPU that can't run it (the scene then paints a plain one).
Future<ui.FragmentShader?> loadShader(String asset) async {
  try {
    return (_programs[asset] ??= await ui.FragmentProgram.fromAsset(asset)).fragmentShader();
  } catch (_) {
    return null;
  }
}

/// The drawn screens keep the night colours, whatever the app's theme.
class NightTheme extends StatelessWidget {
  const NightTheme({super.key, required this.child});

  static final _night = buildTheme(Brightness.dark);

  final Widget child;

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
        child: Theme(data: _night, child: child),
      );
}

/// Text straight on a scene: a soft shadow keeps it readable at dawn and by day.
TextStyle skyText(double size, double weight, {double width = 100, double? height}) =>
    ewText(size, weight, width: width, height: height, color: EwColors.dark.text)
        .copyWith(shadows: const [Shadow(color: Color(0x66100A1C), blurRadius: 14)]);

/// Second button on a scene: dark glass.
final onDark = OutlinedButton.styleFrom(
  minimumSize: const Size.fromHeight(54),
  backgroundColor: const Color(0x66130E22),
  foregroundColor: EwColors.dark.text,
  side: const BorderSide(color: Color(0x66F2ECE3), width: 1.5),
);

/// [c] towards white (t > 0) or black (t < 0).
Color shade(Color c, double t) => Color.lerp(c, t > 0 ? Colors.white : Colors.black, t.abs())!;

/// A shelf board of [wood], with a little grain and a lit front edge.
void paintPlank(Canvas canvas, Rect r, Color wood) {
  canvas.drawRect(
    r,
    Paint()
      ..shader = ui.Gradient.linear(r.topLeft, r.bottomLeft, [shade(wood, 0.16), wood, shade(wood, -0.45)], [0, 0.12, 1]),
  );
  final grain = Paint()
    ..color = const Color(0x29000000)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.8;
  for (var i = 0; i < 6; i++) {
    final y = r.top + 3 + (r.height - 5) * ((i * 37 % 60) / 60);
    canvas.drawPath(
      Path()
        ..moveTo(r.left + r.width * (i * 23 % 50) / 100, y)
        ..cubicTo(r.left + r.width * 0.45, y + 2, r.left + r.width * 0.6, y - 2, r.left + r.width * (0.62 + (i * 17 % 38) / 100), y),
      grain,
    );
  }
  canvas.drawRect(Rect.fromLTWH(r.left, r.top, r.width, 1), Paint()..color = const Color(0x59FFDCAA));
}
