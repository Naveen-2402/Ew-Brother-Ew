import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../../domain/puzzles/ice_slide.dart' show Dir;

/// Shared by the drawn games: the clock that moves a scene, the still picture behind it and
/// fitting a tall scene on a short screen.

/// Runs a scene only while it has something to show. [wake] after every touch: [step] is called
/// each frame until it says nothing moves, then small things (bubbles, flames) go on at 15 frames
/// a second for 20 seconds, then all of it rests.
mixin GameLoop<T extends StatefulWidget> on State<T> {
  /// Changes when the scene should be painted again.
  final frame = ValueNotifier<int>(0);

  /// Seconds the scene has been moving.
  double time = 0;

  /// The phone has animations off: every move jumps to its end.
  bool still = false;

  late final Ticker _ticker = Ticker(_tick);
  Duration? _last;
  Timer? _calm;

  /// Move everything by [dt] seconds. Returns whether anything is still moving.
  bool step(double dt);

  void wake() {
    _calm?.cancel();
    if (still) {
      for (var i = 0; i < 400 && step(0.05); i++) {}
      frame.value++;
      return;
    }
    if (!_ticker.isActive) {
      _last = null;
      _ticker.start();
    }
  }

  /// Stops everything (the scene is hidden).
  void rest() {
    _calm?.cancel();
    _ticker.stop();
  }

  void _tick(Duration now) {
    final last = _last;
    _last = now;
    final dt = last == null ? 0.0 : (now - last).inMicroseconds / 1e6;
    final d = dt > 0.05 ? 0.05 : dt;
    time += d;
    final moving = step(d);
    frame.value++;
    if (moving || last == null) return;
    _ticker.stop();
    var left = 300;
    _calm = Timer.periodic(const Duration(milliseconds: 66), (timer) {
      time += 0.066;
      frame.value++;
      if (--left <= 0) timer.cancel();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    still = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void dispose() {
    _calm?.cancel();
    _ticker.dispose();
    frame.dispose();
    super.dispose();
  }
}

/// Paints [painter] once into an image and shows that, so a rich background costs nothing while
/// the game moves. Painted again when the size or [id] changes. [color] shows until it's ready.
class StillPicture extends StatefulWidget {
  const StillPicture({super.key, required this.painter, required this.id, required this.color});

  final CustomPainter painter;
  final Object id;
  final Color color;

  @override
  State<StillPicture> createState() => _StillPictureState();
}

class _StillPictureState extends State<StillPicture> {
  ui.Image? _image;
  Object? _key;

  Future<void> _draw(Size size, double scale, Object key) async {
    final recorder = ui.PictureRecorder();
    widget.painter.paint(Canvas(recorder)..scale(scale), size);
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage((size.width * scale).ceil(), (size.height * scale).ceil());
      if (!mounted || _key != key) {
        image.dispose();
        return;
      }
      setState(() {
        _image?.dispose();
        _image = image;
      });
    } catch (_) {
      // No memory for it: the plain colour stays.
    } finally {
      picture.dispose();
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Twice the logical size is sharp enough for a soft background.
    final sharp = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 2.0);
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        // Some phones can't hold an image over 4096 px.
        final scale = math.min(sharp, 4000 / math.max(1.0, size.longestSide));
        final key = (size, scale, widget.id);
        if (_key != key && !size.isEmpty) {
          _key = key;
          _draw(size, scale, key);
        }
        return ColoredBox(
          color: widget.color,
          child: _image == null ? null : RawImage(image: _image, fit: BoxFit.fill, width: size.width, height: size.height),
        );
      },
    );
  }
}

/// Lays [builder] out at least [minHeight] tall and shrinks it to fit (landscape, split screen).
class SceneFit extends StatelessWidget {
  const SceneFit({super.key, this.minHeight = 580, required this.builder});

  final double minHeight;

  /// The size to lay out in and the space taken by the system and the app bar.
  final Widget Function(Size size, EdgeInsets padding) builder;

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        if (size.isEmpty || size.height >= minHeight) return builder(size, padding);
        final k = minHeight / size.height;
        return FittedBox(
          fit: BoxFit.fill,
          child: SizedBox(
            width: size.width * k,
            height: minHeight,
            child: builder(Size(size.width * k, minHeight), padding * k),
          ),
        );
      },
    );
  }
}

/// A hint: three chevrons running from [from] towards [d].
void paintChevrons(Canvas canvas, Offset from, Dir d, double cell, Color color, double now) {
  canvas.save();
  canvas.translate(from.dx, from.dy);
  canvas.rotate(math.atan2(d.dy.toDouble(), d.dx.toDouble()));
  for (var i = 0; i < 3; i++) {
    final x = cell * (0.62 + 0.26 * i);
    final on = 0.35 + 0.65 * math.max(0.0, math.sin(now * 5 - i * 0.9));
    final p = Path()
      ..moveTo(x - cell * 0.09, -cell * 0.17)
      ..lineTo(x + cell * 0.09, 0)
      ..lineTo(x - cell * 0.09, cell * 0.17);
    for (final (w, a) in const [(0.20, 0.35), (0.075, 1.0)]) {
      canvas.drawPath(
        p,
        Paint()
          ..color = color.withValues(alpha: a * on)
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = cell * w,
      );
    }
  }
  canvas.restore();
}

/// A soft round light added over what's there.
void paintGlow(Canvas canvas, Offset at, double radius, Color color, double strength) {
  if (strength <= 0 || radius <= 0) return;
  canvas.drawCircle(
    at,
    radius,
    Paint()
      ..blendMode = BlendMode.plus
      ..shader = ui.Gradient.radial(at, radius, [color.withValues(alpha: strength.clamp(0.0, 1.0)), color.withValues(alpha: 0)]),
  );
}

/// The same "random" number (0 to 1) every time for [k] and [n]: sparks keep their place.
double pick(int k, int n) => ((k * 73 + n * 151) % 97) / 97;
