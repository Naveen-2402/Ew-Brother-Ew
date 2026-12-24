import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/format.dart';
import '../../../domain/focus.dart';
import '../../core/theme.dart';
import 'focus_scene.dart';
import 'focus_screen.dart';

/// Today's way into the focus timer: a still of the village, with the countdown while a session
/// or a break runs.
class FocusCard extends StatefulWidget {
  const FocusCard({super.key, required this.run, required this.today});

  final FocusRun? run;
  final FocusDay today;

  @override
  State<FocusCard> createState() => _FocusCardState();
}

class _FocusCardState extends State<FocusCard> {
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _setTick();
  }

  @override
  void didUpdateWidget(FocusCard old) {
    super.didUpdateWidget(old);
    if (old.run?.id != widget.run?.id) _setTick();
  }

  void _setTick() {
    _tick?.cancel();
    _tick = widget.run == null ? null : Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final run = widget.run;
    final (:sessions, :minutes) = widget.today;
    final now = DateTime.now();
    final rest = run?.isBreak ?? false;
    final ink = EwColors.dark.text;
    final line = run != null
        ? (rest ? 'Break till ${formatTime(run.end)}' : run.taskTitle ?? 'Focusing till ${formatTime(run.end)}')
        : minutes > 0
            ? '${formatDuration(minutes * 60)} today${sessions > 0 ? ', $sessions ${sessions == 1 ? 'session' : 'sessions'}' : ''}'
            : 'One thing, phone down.';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Material(
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        color: EwColors.dark.bg,
        child: InkWell(
          onTap: () => openFocus(context),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 116),
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Positioned.fill(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final w = box.maxWidth;
                      final waterline = box.maxHeight - 15;
                      final day = rest ? 1.0 : 0.0;
                      return CustomPaint(
                        painter: SkyPainter(
                          body: Offset(w * 0.52, 26),
                          moon: 11,
                          horizon: waterline,
                          day: day,
                        ),
                        foregroundPainter: VillagePainter(
                          origin: Offset(w - 118, waterline),
                          unit: 0.72,
                          day: day,
                          lit: run == null ? 0.45 : (rest ? 0 : 0.2 + 0.8 * run.progress(now)),
                          reflect: true,
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 0, 14),
                  child: FractionallySizedBox(
                    widthFactor: 0.46,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: run == null
                              ? Text('Focus', style: ewText(26, 760, width: 85, color: ink))
                              : CountdownText(run.left(now), size: 34),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          line,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: ewText(13, 520, color: ink.withValues(alpha: 0.86), height: 1.25),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
