import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/format.dart';
import '../../../data/settings_keys.dart';
import '../../../domain/focus.dart';
import '../../../domain/library.dart';
import '../../../domain/models.dart';
import '../../app_controller.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../settings/focus_apps_screen.dart';
import '../settings/settings_widgets.dart';
import 'focus_scene.dart';
import 'focus_view_model.dart';
import 'library/book_art.dart';
import 'library/library_screen.dart';
import 'library/writing_book.dart';
import 'scene_tools.dart';

void openFocus(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const FocusScreen()));

/// The focus timer: one full-screen scene (focus_scene.dart). Drag the moon to pick 5 to 120
/// minutes; while it runs the moon crosses the sky and the library lights up; finished is dawn;
/// breaks are by day. Always in the night colours, whatever the app's theme.
class FocusScreen extends StatelessWidget {
  const FocusScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: FocusViewModel.of,
      child: const NightTheme(child: _FocusView()),
    );
  }
}

class _FocusView extends StatefulWidget {
  const _FocusView();

  @override
  State<_FocusView> createState() => _FocusViewState();
}

class _FocusViewState extends State<_FocusView> {
  FocusPhase? _phase;

  /// Until then a new phase is still sweeping in (moon rolling back, dawn, daylight).
  DateTime _sweepUntil = DateTime.fromMillisecondsSinceEpoch(0);
  bool _dragging = false;

  void _drag(FocusViewModel vm, SkyArc arc, Offset at) {
    final m = minutesAt(arc.nearest(at));
    if (m == vm.minutes) return;
    HapticFeedback.selectionClick();
    vm.setMinutes(m);
  }

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<FocusViewModel>();
    final now = DateTime.now();
    if (vm.loaded && vm.phase != _phase) {
      if (_phase != null) _sweepUntil = now.add(const Duration(milliseconds: 1500));
      _phase = vm.phase;
    }
    final run = vm.run;
    final p = run?.progress(now) ?? 0.0;
    // Dawn starts to show in the last tenth of a session. In a break the sun goes back the way
    // the moon came, so the next session starts where the break ends.
    final (at, day, lit) = switch (vm.phase) {
      FocusPhase.setup => (dialOf(vm.minutes), 0.0, 0.1 + 0.9 * dialOf(vm.minutes)),
      FocusPhase.focus => (p, 0.2 * ((p - 0.9) * 10).clamp(0.0, 1.0), p),
      FocusPhase.done => (0.96, 0.5, 1.0),
      FocusPhase.rest => (1 - p, 1.0, 0.0),
    };
    final setup = vm.phase == FocusPhase.setup;
    final Duration glide;
    if (_dragging) {
      glide = const Duration(milliseconds: 90);
    } else if (now.isBefore(_sweepUntil)) {
      glide = const Duration(milliseconds: 1400);
    } else {
      // A chip tap glides; while running, each second moves the moon by less than a pixel.
      glide = setup ? const Duration(milliseconds: 500) : Duration.zero;
    }

    return Scaffold(
      backgroundColor: EwColors.dark.bg,
      body: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          final safe = MediaQuery.paddingOf(context);
          // The controls lie on the water; they get what they need, the sky the rest.
          final horizon = math.min(size.height * 0.6, math.max(size.height * 0.42, size.height - safe.bottom - 284));
          final arc = SkyArc(size: size, horizon: horizon, top: safe.top + 56);
          final village = math.min(size.width, 520) / 360 * 1.14 * 104;
          return Stack(
            fit: StackFit.expand,
            children: [
              if (vm.loaded)
                FocusScene(
                  duration: glide,
                  arc: arc,
                  at: at,
                  day: day,
                  lit: lit,
                  fromRight: vm.phase == FocusPhase.rest,
                ),
              if (setup)
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: horizon,
                  child: Semantics(
                    slider: true,
                    label: 'Session length',
                    value: '${vm.minutes} minutes',
                    increasedValue: '${math.min(maxFocus, vm.minutes + focusStep)} minutes',
                    decreasedValue: '${math.max(minFocus, vm.minutes - focusStep)} minutes',
                    onIncrease: () => vm.setMinutes(math.min(maxFocus, vm.minutes + focusStep)),
                    onDecrease: () => vm.setMinutes(math.max(minFocus, vm.minutes - focusStep)),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (d) => _drag(vm, arc, d.localPosition),
                      onPanStart: (d) {
                        setState(() => _dragging = true);
                        _drag(vm, arc, d.localPosition);
                      },
                      onPanUpdate: (d) => _drag(vm, arc, d.localPosition),
                      onPanEnd: (_) => setState(() => _dragging = false),
                      onPanCancel: () => setState(() => _dragging = false),
                    ),
                  ),
                ),
              if (vm.loaded)
                Positioned(
                  left: size.width * 0.16,
                  right: size.width * 0.16,
                  top: arc.at(0.5).dy + arc.moon + 8,
                  bottom: size.height - horizon + village + 6,
                  child: IgnorePointer(
                    child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: _Words(vm: vm, now: now))),
                  ),
                ),
              Positioned(
                left: 6,
                right: 6,
                top: safe.top + 4,
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Back',
                      icon: const Icon(Icons.arrow_back_rounded),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    Expanded(
                      child: Text(
                        vm.loaded && vm.today.minutes > 0
                            ? '${formatDuration(vm.today.minutes * 60)} focused today'
                            : '',
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: skyText(13.5, 560),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Library',
                      icon: const Icon(Icons.local_library_rounded),
                      onPressed: () => _openLibrary(context),
                    ),
                  ],
                ),
              ),
              if (vm.loaded)
                Positioned(
                  left: 0,
                  right: 0,
                  top: horizon + 22,
                  bottom: 0,
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: SingleChildScrollView(
                      clipBehavior: Clip.none, // the lamplight around the book
                      padding: EdgeInsets.fromLTRB(20, 0, 20, safe.bottom + 18),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 440),
                        child: switch (vm.phase) {
                          FocusPhase.setup => _Setup(vm: vm),
                          FocusPhase.focus => _Running(vm: vm),
                          FocusPhase.done => _Done(vm: vm),
                          FocusPhase.rest => OutlinedButton(
                              style: onDark,
                              onPressed: vm.stop,
                              child: const Text('End break'),
                            ),
                        },
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// The big number under the arc and the two lines below it.
class _Words extends StatelessWidget {
  const _Words({required this.vm, required this.now});

  final FocusViewModel vm;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final run = vm.run;
    final (Widget big, String first, String second) = switch (vm.phase) {
      FocusPhase.setup => (
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text('${vm.minutes}', style: skyText(112, 800, width: 75, height: 1)),
              const SizedBox(width: 8),
              Text('min', style: skyText(26, 640, width: 85)),
            ],
          ),
          'Done at ${formatTime(now.add(Duration(minutes: vm.minutes)))}',
          'Drag the moon',
        ),
      FocusPhase.done => (
          Text('${vm.finished!.pages} minutes', style: skyText(56, 800, width: 75, height: 1)),
          'Done. ${focusDoneLine(vm.finished!.id)}',
          '',
        ),
      FocusPhase.focus || FocusPhase.rest => (
          CountdownText(run!.left(now), size: 100),
          run.isBreak ? 'Look at something far away' : run.taskTitle ?? 'One thing at a time',
          'Till ${formatTime(run.end)}',
        ),
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        big,
        const SizedBox(height: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 260),
          child: Text(
            first,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: skyText(17, 600, height: 1.25),
          ),
        ),
        if (second.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(second, style: skyText(14, 480)),
        ],
      ],
    );
  }
}

/// A countdown whose digits keep their place (the font's own digits differ in width).
class CountdownText extends StatelessWidget {
  const CountdownText(this.left, {super.key, required this.size});

  final Duration left;
  final double size;

  @override
  Widget build(BuildContext context) {
    final text = formatCountdown(left);
    final style = skyText(size, 800, width: 75, height: 1);
    return Semantics(
      label: '${left.inMinutes} minutes left',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final ch in text.split(''))
            ch == ':'
                ? Text(ch, style: style)
                : SizedBox(width: size * 0.45, child: Center(child: Text(ch, style: style, softWrap: false))),
        ],
      ),
    );
  }
}

class _Setup extends StatelessWidget {
  const _Setup({required this.vm});

  final FocusViewModel vm;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppController>().settings;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            for (final (i, m) in const [25, 45, 60, 90].indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(child: _Preset(minutes: m, selected: vm.minutes == m, onTap: () => vm.setMinutes(m))),
            ],
          ],
        ),
        const SizedBox(height: 8),
        _Row(
          icon: Icons.check_circle_outline_rounded,
          text: vm.task?.title ?? 'Pick a task',
          onTap: () => _pickTask(context, vm),
        ),
        _Row(
          icon: Icons.tune_rounded,
          text: [
            '${s.timerBreak} min breaks${s.timerAuto ? ', automatic' : ''}',
            s.timerBlock ? 'apps blocked' : 'apps open',
          ].join(', '),
          onTap: () => _options(context),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
            onPressed: () {
              HapticFeedback.mediumImpact();
              vm.start();
            },
            child: const Text('Start focusing'),
          ),
        ),
      ],
    );
  }
}

class _Preset extends StatelessWidget {
  const _Preset({required this.minutes, required this.selected, required this.onTap});

  final int minutes;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // Picked: moonlight. The others are glass on the water.
    const moon = Color(0xFFF2ECDB);
    return Semantics(
      button: true,
      selected: selected,
      label: '$minutes minutes',
      excludeSemantics: true,
      child: Material(
        color: selected ? moon : const Color(0x66130E22),
        shape: StadiumBorder(side: BorderSide(color: selected ? moon : const Color(0x4DF2ECE3))),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: SizedBox(
            height: 48,
            child: Center(
              child: Text(
                '$minutes',
                style: ewText(17, selected ? 760 : 600, color: selected ? EwColors.dark.bg : EwColors.dark.text),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.text, required this.onTap});

  final IconData icon;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ink = EwColors.dark.text;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              const SizedBox(width: 6),
              Icon(icon, size: 21, color: ink.withValues(alpha: 0.8)),
              const SizedBox(width: 12),
              Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: skyText(15.5, 540))),
              Icon(Icons.expand_more_rounded, color: ink.withValues(alpha: 0.8)),
              const SizedBox(width: 4),
            ],
          ),
        ),
      ),
    );
  }
}

class _Running extends StatelessWidget {
  const _Running({required this.vm});

  final FocusViewModel vm;

  Future<void> _giveUp(BuildContext context) async {
    final run = vm.run;
    if (run == null) return;
    final minutes = DateTime.now().difference(run.start).inMinutes;
    HapticFeedback.heavyImpact();
    await vm.stop();
    if (!context.mounted) return;
    showSnack(context, minutes < 1 ? 'Stopped.' : 'Stopped after $minutes min. That time still counts.');
  }

  @override
  Widget build(BuildContext context) {
    final n = vm.today.sessions % sessionsPerSet + 1;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (vm.run case final run?) ...[
          WritingBook(key: ValueKey(run.id), book: Book.of(run)),
          const SizedBox(height: 14),
        ],
        Text(
          n == sessionsPerSet ? 'After this one, a long break' : 'Session $n of $sessionsPerSet before a long break',
          style: skyText(14, 480),
        ),
        const SizedBox(height: 14),
        _HoldButton(label: 'Hold to give up', onHeld: () => _giveUp(context)),
      ],
    );
  }
}

/// Has to be held for a second and a half; it fills up meanwhile and empties when let go.
class _HoldButton extends StatefulWidget {
  const _HoldButton({required this.label, required this.onHeld});

  final String label;
  final VoidCallback onHeld;

  @override
  State<_HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<_HoldButton> with SingleTickerProviderStateMixin {
  late final AnimationController _fill = AnimationController(
    vsync: this,
    // Not shortened when the phone has animations off: the wait is the point.
    animationBehavior: AnimationBehavior.preserve,
    duration: const Duration(milliseconds: 1500),
    reverseDuration: const Duration(milliseconds: 250),
  )..addStatusListener((s) {
      if (s != AnimationStatus.completed) return;
      _fill.value = 0;
      widget.onHeld();
    });

  @override
  void dispose() {
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.label,
      onLongPress: widget.onHeld,
      excludeSemantics: true,
      child: GestureDetector(
        onTapDown: (_) {
          HapticFeedback.lightImpact();
          _fill.forward();
        },
        onTapUp: (_) => _fill.reverse(),
        onTapCancel: _fill.reverse,
        child: Container(
          height: 54,
          width: double.infinity,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: const Color(0x66130E22),
            borderRadius: BorderRadius.circular(28),
          ),
          foregroundDecoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: const Color(0x66F2ECE3), width: 1.5),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: AnimatedBuilder(
                  animation: _fill,
                  builder: (_, _) => FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: _fill.value,
                    child: ColoredBox(color: EwColors.dark.bad.withValues(alpha: 0.75)),
                  ),
                ),
              ),
              Text(widget.label, style: ewText(15, 620, color: EwColors.dark.text)),
            ],
          ),
        ),
      ),
    );
  }
}

void _openLibrary(BuildContext context) =>
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const LibraryScreen()));

/// The book the session wrote, on its way to the shelf.
class _NewBook extends StatelessWidget {
  const _NewBook({required this.book});

  final Book book;

  @override
  Widget build(BuildContext context) {
    final reels = context.select<AppController, int>((a) => a.settings.limitOn ? a.settings.earnReels : 0);
    const height = 84.0;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openLibrary(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
          child: Row(
            children: [
              CustomPaint(
                size: Size(height * 0.72 + CoverPainter.edge(book, height), height),
                painter: CoverPainter(book),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('A new book in your library', style: skyText(16, 640, height: 1.25)),
                    const SizedBox(height: 2),
                    Text(
                      '+${book.points} ${book.points == 1 ? 'point' : 'points'}'
                      '${reels > 0 ? ', +$reels reels today' : ''}',
                      style: skyText(14, 520),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: EwColors.dark.text),
            ],
          ),
        ),
      ),
    );
  }
}

class _Done extends StatelessWidget {
  const _Done({required this.vm});

  final FocusViewModel vm;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (vm.finished case final book?) _NewBook(book: book),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
          onPressed: vm.startBreak,
          child: Text('Take a ${vm.nextBreak} min break'),
        ),
        const SizedBox(height: 10),
        OutlinedButton(
          style: onDark,
          onPressed: vm.again,
          child: Text('Another ${vm.finished?.pages ?? vm.minutes} minutes'),
        ),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: EwColors.dark.text),
          onPressed: vm.close,
          child: const Text('Finish'),
        ),
      ],
    );
  }
}

Future<void> _pickTask(BuildContext context, FocusViewModel vm) async {
  if (vm.tasks.isEmpty) return showSnack(context, 'No open tasks. You can focus without one.');
  void pick(BuildContext sheet, Task? t) {
    vm.setTask(t);
    Navigator.of(sheet).pop();
  }

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheet) {
      final c = sheet.ew;
      Widget row(Task? t, String title) => ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20),
            title: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
            trailing: vm.task?.id == t?.id ? Icon(Icons.check_rounded, color: c.good) : null,
            onTap: () => pick(sheet, t),
          );
      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 20),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text('What will you work on?', style: sheet.type.headlineSmall),
          ),
          row(null, 'No task'),
          for (final t in vm.tasks) row(t, t.title),
        ],
      );
    },
  );
}

/// Breaks, auto-start and blocking.
Future<void> _options(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) {
        final app = sheet.watch<AppController>();
        final s = app.settings;
        final counting = app.permissions.counting;
        void flag(String key, bool on) => app.remember({key: on ? '1' : '0'});
        return SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ChoiceTile<int>(
                title: 'Break after a session',
                value: s.timerBreak,
                options: const {5: '5 min', 10: '10 min', 15: '15 min'},
                onChanged: (v) => app.remember({SettingsKeys.timerBreak: '$v'}),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  'After every $sessionsPerSet sessions: ${breakMinutes(s.timerBreak, sessionsPerSet)} min.',
                  style: sheet.type.bodySmall,
                ),
              ),
              SwitchListTile(
                value: s.timerAuto,
                onChanged: (v) => flag(SettingsKeys.timerAuto, v),
                title: const Text('Start breaks and sessions by themselves'),
                subtitle: const Text('Stops after the long break'),
              ),
              SwitchListTile(
                value: s.timerBlock && counting,
                onChanged: counting ? (v) => flag(SettingsKeys.timerBlock, v) : null,
                title: const Text('Block apps while focusing'),
                subtitle: Text(
                  counting
                      ? 'Instagram, YouTube and the apps you choose. From the next session on.'
                      : 'Needs reel counting. Turn it on in Settings > Setup and permissions.',
                ),
              ),
              if (s.timerBlock && counting)
                ListTile(
                  title: const Text('Other apps to block'),
                  subtitle: Text(
                    s.focusApps.isEmpty ? 'None chosen yet' : '${s.focusApps.length} chosen, shared with Focus mode',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(sheet).push(
                    MaterialPageRoute<void>(builder: (_) => const FocusAppsScreen()),
                  ),
                ),
            ],
          ),
        );
      },
    );
