import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../domain/score.dart';
import 'theme.dart';
import 'widgets/celebrate.dart';
import 'widgets/mascot.dart';

/// What to celebrate: a quick [burst] (a top 3 task done), [dayComplete] (every habit due
/// today done, once a day) or a [milestone] card (a streak or lifetime count, once each).
enum CelebrationKind { burst, dayComplete, milestone }

/// Not const on purpose: each one is its own object, so two bursts in a row are two shows.
class Celebration {
  Celebration(this.kind, {this.title = '', this.line = ''});

  final CelebrationKind kind;
  final String title;
  final String line;
}

/// Queue of celebrations, shown one at a time by [CelebrationLayer] over every tab.
class Celebrations extends ChangeNotifier {
  final _queue = <Celebration>[];

  Celebration? get current => _queue.isEmpty ? null : _queue.first;

  /// A burst is dropped while something else shows: it belongs to the tap that caused it.
  void add(Celebration c) {
    if (c.kind == CelebrationKind.burst && _queue.isNotEmpty) return;
    _queue.add(c);
    notifyListeners();
  }

  void _done() {
    if (_queue.isEmpty) return;
    _queue.removeAt(0);
    notifyListeners();
  }
}

/// Sits above the tabs. Bursts play and go; the day-complete banner leaves by itself after a
/// few seconds; a milestone card waits for "Nice". Taps pass through except on the card.
class CelebrationLayer extends StatelessWidget {
  const CelebrationLayer({super.key});

  @override
  Widget build(BuildContext context) {
    final center = context.watch<Celebrations>();
    final c = center.current;
    if (c == null) return const SizedBox.shrink();
    return _Show(key: ObjectKey(c), celebration: c, onDone: center._done);
  }
}

class _Show extends StatefulWidget {
  const _Show({super.key, required this.celebration, required this.onDone});

  final Celebration celebration;
  final VoidCallback onDone;

  @override
  State<_Show> createState() => _ShowState();
}

class _ShowState extends State<_Show> with TickerProviderStateMixin {
  late final _burst = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  late final _card = AnimationController(vsync: this, duration: const Duration(milliseconds: 260));
  late final _pop = CurvedAnimation(parent: _card, curve: Curves.easeOutBack);
  int _jump = 0;
  bool _closing = false;

  CelebrationKind get _kind => widget.celebration.kind;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    if (!mounted) return;
    final still = MediaQuery.disableAnimationsOf(context);
    if (_kind == CelebrationKind.burst) {
      if (!still) await _burst.forward();
      _close();
      return;
    }
    if (!still) _burst.forward();
    _card.value = still ? 1 : 0;
    await _card.forward();
    if (!mounted) return;
    doubleHaptic(); // when the card is actually on screen
    setState(() => _jump++);
    if (_kind == CelebrationKind.dayComplete) {
      await Future<void>.delayed(const Duration(milliseconds: 3200));
      _close();
    }
  }

  Future<void> _close() async {
    if (_closing || !mounted) return;
    _closing = true;
    if (!MediaQuery.disableAnimationsOf(context)) await _card.reverse();
    if (mounted) widget.onDone();
  }

  @override
  void dispose() {
    _burst.dispose();
    _pop.dispose();
    _card.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final cl = widget.celebration;
    return Stack(
      fit: StackFit.expand,
      children: [
        IgnorePointer(
          child: AnimatedBuilder(
            animation: _burst,
            builder: (_, _) => CustomPaint(
              painter: BurstPainter(t: _burst.value, colors: [c.good, c.warn, c.insta, c.shorts]),
            ),
          ),
        ),
        if (_kind != CelebrationKind.burst)
          Align(
            alignment: const Alignment(0, -0.45),
            child: FadeTransition(
              opacity: _card,
              child: ScaleTransition(
                scale: _pop,
                child: GestureDetector(
                  onTap: _close,
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 420),
                    margin: const EdgeInsets.symmetric(horizontal: 28),
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 14),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: c.good.withValues(alpha: 0.5), width: 1.5),
                      boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 24, offset: Offset(0, 8))],
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Mascot(size: 64, mood: MascotMood.cheering, animate: true, jump: _jump),
                        const SizedBox(height: 12),
                        Text(cl.title, textAlign: TextAlign.center, style: context.type.headlineSmall),
                        const SizedBox(height: 6),
                        Text(cl.line, textAlign: TextAlign.center, style: context.type.bodyMedium),
                        const SizedBox(height: 8),
                        if (_kind == CelebrationKind.milestone)
                          FilledButton(onPressed: _close, child: const Text('Nice'))
                        else
                          Text('Tap to close', style: context.type.labelSmall),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
