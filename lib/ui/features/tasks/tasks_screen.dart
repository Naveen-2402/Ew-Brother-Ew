import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/format.dart';
import '../../../domain/models.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import 'task_sheets.dart';
import 'tasks_view_model.dart';

/// Swipe right to complete, swipe left to delete, long-press and drag to reorder,
/// tap to edit. "+ New" opens the full form (as on Habits). Tasks scheduled for a later day
/// wait under "Scheduled" and join the list by themselves on that day. Every task has an amber
/// line saying where it stands (reminder, day, run, or how long it has been open).
class TasksScreen extends StatelessWidget {
  const TasksScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final vm = context.watch<TasksViewModel>();
    final c = context.ew;

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Tasks', style: context.type.headlineMedium),
                      if (vm.loaded)
                        Text(
                          vm.open.isEmpty ? 'All clear' : '${vm.open.length} open, ${vm.starred} of 3 starred',
                          style: context.type.bodySmall,
                        ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: () => showQuickAddTask(context),
                  icon: const Icon(Icons.add_rounded, size: 20),
                  label: const Text('New'),
                ),
              ],
            ),
          ),
          Expanded(
            child: vm.loaded && vm.open.isEmpty && vm.doneToday.isEmpty && vm.scheduled.isEmpty
                ? Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text('Nothing to do. Suspicious.', style: context.type.bodyLarge?.copyWith(color: c.muted)),
                    ),
                  )
                : ReorderableListView.builder(
                    padding: const EdgeInsets.only(top: 8, bottom: 12),
                    itemCount: vm.open.length,
                    onReorderItem: vm.reorder,
                    proxyDecorator: (child, _, _) => Material(
                      color: c.surfaceHigh,
                      elevation: 6,
                      borderRadius: BorderRadius.circular(16),
                      child: child,
                    ),
                    itemBuilder: (context, i) {
                      final t = vm.open[i];
                      return FadeSlideIn(
                        key: ValueKey(t.id),
                        index: i,
                        child: _SwipeTask(task: t, vm: vm),
                      );
                    },
                    footer: vm.doneToday.isEmpty && vm.scheduled.isEmpty
                        ? null
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (vm.doneToday.isNotEmpty) ...[
                                const SectionTitle('Done today'),
                                for (final t in vm.doneToday)
                                  _TaskTile(
                                    task: t,
                                    vm: vm,
                                    onCheck: () => vm.reopen(t),
                                    onTap: () => showTaskEditor(context, t),
                                  ),
                              ],
                              if (vm.scheduled.isNotEmpty) ...[
                                const SectionTitle('Scheduled'),
                                for (final t in vm.scheduled)
                                  _TaskTile(
                                    task: t,
                                    vm: vm,
                                    onTap: () => showTaskEditor(context, t),
                                  ),
                              ],
                            ],
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _SwipeTask extends StatelessWidget {
  const _SwipeTask({required this.task, required this.vm});

  final Task task;
  final TasksViewModel vm;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return Dismissible(
      key: ValueKey('swipe-${task.id}'),
      background: _SwipeBg(color: c.good, icon: Icons.check_rounded, alignEnd: false, label: 'Done'),
      secondaryBackground: _SwipeBg(color: c.bad, icon: Icons.delete_outline_rounded, alignEnd: true, label: 'Delete'),
      onDismissed: (dir) {
        if (dir == DismissDirection.startToEnd) {
          showSnack(context, vm.complete(task), action: 'Undo', onAction: () => vm.reopen(task));
        } else {
          vm.delete(task);
          showSnack(context, 'Task deleted', action: 'Undo', onAction: () => vm.restore(task));
        }
      },
      child: _TaskTile(
        task: task,
        vm: vm,
        onCheck: () => showSnack(context, vm.complete(task), action: 'Undo', onAction: () => vm.reopen(task)),
        onTap: () => showTaskEditor(context, task),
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
            if (!ok && context.mounted) showSnack(context, 'Only 3 can be starred. Unstar one first.');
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
      color: color,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      alignment: alignEnd ? Alignment.centerRight : Alignment.centerLeft,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: alignEnd ? children.reversed.toList() : children,
      ),
    );
  }
}

class _TaskTile extends StatelessWidget {
  const _TaskTile({required this.task, required this.vm, required this.onTap, this.onCheck, this.trailing});

  final Task task;
  final TasksViewModel vm;
  final VoidCallback onTap;

  /// Tick circle. Not given for a scheduled task (it can't be ticked before its day).
  final VoidCallback? onCheck;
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
                if (onCheck != null)
                  CheckDot(done: task.isDone, onTap: onCheck!)
                else
                  SizedBox.square(dimension: 48, child: Icon(Icons.event_outlined, size: 22, color: c.muted)),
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
