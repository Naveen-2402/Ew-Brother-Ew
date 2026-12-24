import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/format.dart';
import '../../../domain/models.dart';
import '../../app_controller.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../focus/scene_tools.dart';
import '../play/game_scene.dart';
import '../today/sky_scene.dart';
import 'task_scene.dart';
import 'task_sheets.dart';
import 'tasks_view_model.dart';

/// Swipe right to complete, swipe left to delete, long-press and drag to reorder,
/// tap to edit. "+ New" opens the full form (as on Habits). Tasks scheduled for a later day
/// wait under "Scheduled" and join the list by themselves on that day. Every task has an amber
/// line saying where it stands (reminder, day, run, or how long it has been open).
///
/// The page is one of three pictures (task_scene.dart): paper boats, a night train or a washing line.
class TasksScreen extends StatelessWidget {
  const TasksScreen({super.key});

  @override
  Widget build(BuildContext context) => _TasksPage(
        vm: context.watch<TasksViewModel>(),
        look: context.select<AppController, TasksLook>((a) => a.settings.tasksLook),
      );
}

class _TasksPage extends StatefulWidget {
  const _TasksPage({required this.vm, required this.look});

  final TasksViewModel vm;
  final TasksLook look;

  @override
  State<_TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<_TasksPage> with GameLoop<_TasksPage> {
  static final _scene = buildTheme(Brightness.dark, colors: sceneWords);
  static final _cloth = buildTheme(Brightness.light, colors: clothWords);

  final _stage = TaskStage();
  final _scroll = ScrollController();

  /// The end of the open tasks, where the train waits.
  final _station = GlobalKey();
  late final _light = ValueNotifier<SkyLight>(lightOf(widget.look));

  /// What a mark or a cloth is painted again for.
  late final Listenable _moves = Listenable.merge([frame, _light]);
  double _scrolled = 0;
  double _head = 0;

  double _now() => time;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  /// The train goes with the list at once; only its own way is slow.
  void _onScroll() {
    final to = _scroll.offset;
    final at = _stage.train;
    if (at != null) _stage.train = at - (to - _scrolled);
    _scrolled = to;
    if (!still && TickerMode.valuesOf(context).enabled) wake();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Off while another tab or page is open.
    if (TickerMode.valuesOf(context).enabled) {
      _go();
    } else {
      rest();
    }
  }

  @override
  void didUpdateWidget(_TasksPage old) {
    super.didUpdateWidget(old);
    if (old.look != widget.look) {
      _stage
        ..sent.clear()
        ..train = null;
    }
    _go();
  }

  /// After this frame: the train looks where the list ends now, and nothing may change in a build.
  void _go() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && TickerMode.valuesOf(context).enabled) wake();
    });
  }

  @override
  bool step(double dt) {
    _light.value = lightOf(widget.look);
    _scrolled = _scroll.hasClients ? _scroll.offset : 0;
    return _stage.step(dt, widget.look, _stationAt());
  }

  /// Where the train should stop, px from the top of the page.
  double? _stationAt() {
    if (widget.look != TasksLook.train || !widget.vm.loaded) return null;
    if (_empty) return _head + 26; // all done: under the village
    final page = context.findRenderObject();
    final end = _station.currentContext?.findRenderObject();
    if (page is! RenderBox || !page.hasSize) return null;
    // Not built: the end of a long list, still below the screen.
    if (end is! RenderBox || !end.attached || !end.hasSize) return page.size.height + 60;
    return end.localToGlobal(Offset.zero, ancestor: page).dy + 6;
  }

  bool get _empty => widget.vm.open.isEmpty && widget.vm.doneToday.isEmpty && widget.vm.scheduled.isEmpty;

  /// Sends [t] off from its [row] (a boat sails away, a cloth comes down).
  void _send(BuildContext row, Task t) {
    final page = context.findRenderObject();
    final box = row.findRenderObject();
    if (page is! RenderBox || box is! RenderBox || !box.attached || !box.hasSize) return;
    final from = box.localToGlobal(Offset(trackX, box.size.height / 2), ancestor: page);
    _stage.sent.add(SentTask(t.id, _moodOf(t), from));
  }

  TaskMood _moodOf(Task t) => taskMood(t, widget.vm.app.today, widget.vm.app.settings.dayResetHour);

  void _complete(BuildContext row, Task t) {
    _send(row, t);
    showSnack(context, widget.vm.complete(t), action: 'Undo', onAction: () => widget.vm.reopen(t));
  }

  /// About how high the list is.
  double get _tall {
    final vm = widget.vm;
    double rows(List<Task> list) => list.fold(0.0, (sum, t) => sum + (t.description == null || t.isDone ? 64 : 82));
    double part(List<Task> list) => list.isEmpty ? 0 : 56 + rows(list);
    return 8 + rows(vm.open) + part(vm.doneToday) + part(vm.scheduled);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _light.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vm = widget.vm;
    final look = widget.look;
    final text = MediaQuery.textScalerOf(context);
    final top = MediaQuery.paddingOf(context).top;
    _head = top + 32 + math.max(48.0, text.scale(28) * 1.1 + text.scale(12.5) * 1.35);
    // Sheets and dialogs use the page's own context: they keep the app's colours.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(statusBarColor: Colors.transparent),
      child: Theme(
        data: _scene,
        child: Material(
          color: sceneWords.bg,
          child: Stack(
            fit: StackFit.expand,
            children: [
              TasksBackdrop(
                look: look,
                stage: _stage,
                head: _head,
                busy: vm.loaded ? _head + _tall : (look == TasksLook.washing ? 0 : 1e5), // nothing yet
                done: [for (final t in vm.doneToday) t.id],
                scroll: _scroll,
                time: _now,
                repaint: _moves,
              ),
              Column(
                children: [
                  SizedBox(height: _head, child: _title(context, top)),
                  Expanded(
                    child: vm.loaded && _empty
                        ? Align(
                            alignment: const Alignment(0, -0.5),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 60),
                              child: Text(
                                'Nothing to do. Suspicious.',
                                textAlign: TextAlign.center,
                                style: skyText(16, 520, height: 1.35),
                              ),
                            ),
                          )
                        : _list(context),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _title(BuildContext page, double top) {
    final vm = widget.vm;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, top + 20, 8, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text('Tasks', maxLines: 1, style: skyText(28, 720, height: 1.1)),
                if (vm.loaded)
                  Flexible(
                    child: Text(
                      vm.open.isEmpty ? 'All clear' : '${vm.open.length} open, ${vm.starred} of 3 starred',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: skyText(12.5, 520, height: 1.3),
                    ),
                  ),
              ],
            ),
          ),
          TextButton.icon(
            style: TextButton.styleFrom(
              backgroundColor: const Color(0x66130E22), // dark glass on the sky
              foregroundColor: sceneWords.good,
            ),
            onPressed: () => showQuickAddTask(page),
            icon: const Icon(Icons.add_rounded, size: 20),
            label: const Text('New'),
          ),
        ],
      ),
    );
  }

  Widget _list(BuildContext page) {
    final vm = widget.vm;
    final washing = widget.look == TasksLook.washing;
    return ReorderableListView.builder(
      scrollController: _scroll,
      padding: const EdgeInsets.only(top: 8, bottom: 24),
      itemCount: vm.open.length,
      onReorderItem: vm.reorder,
      proxyDecorator: (child, _, _) => Material(
        color: washing ? Colors.transparent : const Color(0xE61E2344),
        elevation: washing ? 0 : 6,
        borderRadius: BorderRadius.circular(16),
        child: child,
      ),
      itemBuilder: (context, i) {
        final t = vm.open[i];
        final mood = _moodOf(t);
        final row = _SwipeTask(
          task: t,
          vm: vm,
          page: page,
          onLeave: _complete,
          mark: (tap) => _mark(t, mood, tap),
        );
        return FadeSlideIn(
          key: ValueKey(t.id),
          index: i,
          child: washing
              ? CustomPaint(
                  painter: ClothPainter(id: t.id, mood: mood, time: _now, repaint: _moves),
                  child: Padding(
                    // Inside the cloth, clear of the line and the pegs.
                    padding: const EdgeInsets.fromLTRB(8, ClothPainter.line + 3, 16, 8),
                    child: Theme(data: _cloth, child: row),
                  ),
                )
              : row,
        );
      },
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(key: _station, width: double.infinity),
          if (vm.doneToday.isNotEmpty) ...[
            _heading(washing ? 'Done, folded away' : 'Done today'),
            for (final t in vm.doneToday)
              _TaskTile(
                task: t,
                vm: vm,
                mark: _mark(t, _moodOf(t), () {
                  _stage.sent.removeWhere((s) => s.id == t.id);
                  vm.reopen(t);
                }),
                onTap: () => showTaskEditor(page, t),
              ),
          ],
          if (vm.scheduled.isNotEmpty) ...[
            _heading('Scheduled'),
            for (final t in vm.scheduled) _TaskTile(task: t, vm: vm, onTap: () => showTaskEditor(page, t)),
          ],
        ],
      ),
    );
  }

  /// Beside the track on the train's page.
  Widget _heading(String text) => Padding(
        padding: EdgeInsets.fromLTRB(widget.look == TasksLook.train ? 56 : 20, 22, 12, 8),
        child: Text(text, style: skyText(18, 650)),
      );

  Widget _mark(Task t, TaskMood mood, VoidCallback onTap) => TaskMark(
        look: widget.look,
        id: t.id,
        mood: mood,
        done: t.isDone,
        light: _light,
        time: _now,
        repaint: frame,
        onTap: onTap,
      );
}

class _SwipeTask extends StatelessWidget {
  const _SwipeTask({required this.task, required this.vm, required this.page, required this.onLeave, required this.mark});

  final Task task;
  final TasksViewModel vm;

  /// The page's context: this row is gone when its snack or sheet is still there.
  final BuildContext page;

  /// Ticked, by a tap or a swipe.
  final void Function(BuildContext row, Task task) onLeave;
  final Widget Function(VoidCallback onTap) mark;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return Dismissible(
      key: ValueKey('swipe-${task.id}'),
      background: _SwipeBg(color: c.good, icon: Icons.check_rounded, alignEnd: false, label: 'Done'),
      secondaryBackground: _SwipeBg(color: c.bad, icon: Icons.delete_outline_rounded, alignEnd: true, label: 'Delete'),
      onDismissed: (dir) {
        if (dir == DismissDirection.startToEnd) {
          onLeave(context, task);
        } else {
          vm.delete(task);
          showSnack(page, 'Task deleted', action: 'Undo', onAction: () => vm.restore(task));
        }
      },
      child: _TaskTile(
        task: task,
        vm: vm,
        mark: mark(() => onLeave(context, task)),
        onTap: () => showTaskEditor(page, task),
        trailing: IconButton(
          tooltip: task.isTop3 ? 'Remove from top 3' : 'Add to top 3',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: Icon(
              task.isTop3 ? Icons.star_rounded : Icons.star_outline_rounded,
              key: ValueKey(task.isTop3),
              color: task.isTop3 ? c.warn : c.muted,
            ),
          ),
          onPressed: () async {
            final ok = await vm.toggleTop(task);
            if (!ok && page.mounted) showSnack(page, 'Only 3 can be starred. Unstar one first.');
          },
        ),
      ),
    );
  }
}

class _SwipeBg extends StatelessWidget {
  const _SwipeBg({required this.color, required this.icon, required this.alignEnd, required this.label});

  final Color color;
  final IconData icon;
  final bool alignEnd;
  final String label;

  @override
  Widget build(BuildContext context) {
    final on = context.ew.onAccent;
    final children = [
      Icon(icon, color: on),
      const SizedBox(width: 8),
      Text(label, style: context.type.labelLarge?.copyWith(color: on)),
    ];
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14)),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: alignEnd ? children.reversed.toList() : children,
      ),
    );
  }
}

class _TaskTile extends StatelessWidget {
  const _TaskTile({required this.task, required this.vm, required this.onTap, this.mark, this.trailing});

  final Task task;
  final TasksViewModel vm;
  final VoidCallback onTap;

  /// Its boat, signal or tick circle. Not given for a scheduled task (it can't be ticked before its
  /// day).
  final Widget? mark;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final notes = task.description;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.only(left: 8, right: 4, top: 4, bottom: 4),
            child: Row(
              children: [
                mark ??
                    SizedBox.square(
                      dimension: 48,
                      child: Center(
                        child: Container(
                          width: 32,
                          height: 32,
                          decoration: const BoxDecoration(color: Color(0x99141A30), shape: BoxShape.circle),
                          child: Icon(Icons.event_outlined, size: 18, color: c.muted),
                        ),
                      ),
                    ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        task.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.type.bodyLarge?.copyWith(
                          color: task.isDone ? c.muted : c.text,
                          decoration: task.isDone ? TextDecoration.lineThrough : null,
                          decorationColor: c.muted,
                        ),
                      ),
                      if (notes != null && !task.isDone)
                        Text(
                          notes,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.type.bodySmall?.copyWith(color: c.muted),
                        ),
                      const SizedBox(height: 2),
                      _InfoLine(task: task, vm: vm),
                    ],
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One line under every task, icons only (no emojis). Open tasks, in amber, in this order:
/// the reminder (if still to come), the day a scheduled task starts, a daily task's run, or how
/// long a one-off task has been open (hourglass from a week); then the time focused on it.
/// Done today: when, in grey.
/// A link ends the line as a chip with its site name; tap copies it.
class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.task, required this.vm});

  final Task task;
  final TasksViewModel vm;

  List<(IconData, String)> _parts() {
    final t = task;
    final done = t.doneAt;
    final minutes = vm.focused[t.id];
    final focused = [if (minutes != null) (Icons.nightlight_outlined, '${formatDuration(minutes * 60)} focused')];
    if (t.isDone && done != null) return [(Icons.check_circle_outline_rounded, 'Done ${formatTime(done)}'), ...focused];
    final today = vm.app.today;
    final scheduled = t.scheduledAfter(today);
    final out = <(IconData, String)>[];
    final at = t.remindAt;
    if (at != null) {
      if (t.interval) {
        out.add((Icons.autorenew_rounded, formatEvery(t.remindEvery, '${at.hour}:${twoDigits(at.minute)}', t.remindUntil!)));
      } else if (t.repeatDaily) {
        out.add((Icons.alarm_rounded, formatTime(at)));
      } else if (at.isAfter(DateTime.now())) {
        out.add((Icons.notifications_active_outlined, formatReminder(at, daily: false)));
      }
    }
    if (scheduled) out.add((Icons.event_outlined, 'Starts ${formatDayKey(t.startDay!, today)}'));
    if (t.repeatDaily) {
      final run = vm.runs[t.id];
      out.add((Icons.repeat_rounded, run == null ? 'Daily' : 'Daily · $run in a row'));
    } else if (!scheduled) {
      final days = t.daysOpen(today, vm.app.settings.dayResetHour);
      out.add((days >= Task.oldAfterDays ? Icons.hourglass_bottom_rounded : Icons.schedule_rounded, formatTaskAge(days)));
    }
    out.addAll(focused);
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final tone = task.isDone ? c.muted : c.warn;
    final style = context.type.bodySmall?.copyWith(color: tone);
    final parts = _parts();
    final link = task.link;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      runSpacing: 4,
      children: [
        for (var i = 0; i < parts.length; i++) ...[
          if (i > 0) Text('·', style: style),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(parts[i].$1, size: 14, color: tone),
              const SizedBox(width: 4),
              Flexible(child: Text(parts[i].$2, style: style)),
            ],
          ),
        ],
        if (link != null) _LinkChip(link: link),
      ],
    );
  }
}

/// The task's link as a small chip with its site name. Tap: copied (the app never goes online).
class _LinkChip extends StatelessWidget {
  const _LinkChip({required this.link});

  final String link;

  String get _site {
    final host = Uri.tryParse(link)?.host ?? '';
    if (host.isEmpty) return link;
    return host.startsWith('www.') ? host.substring(4) : host;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return Material(
      color: c.surfaceHigh,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () async {
          await Clipboard.setData(ClipboardData(text: link));
          if (context.mounted) showSnack(context, 'Link copied');
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.link_rounded, size: 14, color: c.text),
              const SizedBox(width: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 160),
                child: Text(
                  _site,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.type.bodySmall?.copyWith(color: c.text),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
