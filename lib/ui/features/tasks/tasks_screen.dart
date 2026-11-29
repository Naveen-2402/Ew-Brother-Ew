import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/format.dart';
import '../../../domain/models.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import 'task_sheets.dart';
import 'tasks_view_model.dart';

/// Swipe right to complete, swipe left to delete, long-press and drag to reorder,
/// tap to edit. "+ New" opens the full form (as on Habits). Tasks scheduled for a later day
/// wait under "Scheduled" and join the list by themselves on that day.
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
                                    onCheck: () => vm.reopen(t),
                                    onTap: () => showTaskEditor(context, t),
                                  ),
                              ],
                              if (vm.scheduled.isNotEmpty) ...[
                                const SectionTitle('Scheduled'),
                                for (final t in vm.scheduled)
                                  _TaskTile(
                                    task: t,
                                    day: formatDayKey(t.startDay!, vm.app.today),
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
          vm.complete(task);
          showSnack(context, 'Done. Look at you.', action: 'Undo', onAction: () => vm.reopen(task));
        } else {
          vm.delete(task);
          showSnack(context, 'Task deleted', action: 'Undo', onAction: () => vm.restore(task));
        }
      },
      child: _TaskTile(
        task: task,
        onCheck: () {
          vm.complete(task);
          showSnack(context, 'Done. Look at you.', action: 'Undo', onAction: () => vm.reopen(task));
        },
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
  const _TaskTile({required this.task, required this.onTap, this.onCheck, this.trailing, this.day});

  final Task task;
  final VoidCallback onTap;

  /// Tick circle. Not given for a scheduled task (it can't be ticked before its day).
  final VoidCallback? onCheck;
  final Widget? trailing;

  /// Scheduled task: its day ("Tomorrow", "Wed 3 Dec"), shown with a calendar icon.
  final String? day;

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.only(left: 8, right: 4),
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
                      if (day != null || task.repeatDaily || task.remindAt != null)
                        Wrap(
                          spacing: 12,
                          children: [
                            if (day != null)
                              Text(day!, style: context.type.bodySmall?.copyWith(color: c.text)),
                            if (task.repeatDaily)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.repeat_rounded, size: 14, color: c.muted),
                                  const SizedBox(width: 4),
                                  Text('Daily', style: context.type.bodySmall),
                                ],
                              ),
                            if (task.remindAt != null)
                              () {
                                final passed =
                                    !task.repeatDaily && !task.interval && task.remindAt!.isBefore(DateTime.now());
                                final tone = passed || task.isDone ? c.muted : c.warn;
                                return Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      passed ? Icons.notifications_none_rounded : Icons.notifications_active_outlined,
                                      size: 14,
                                      color: tone,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      task.repeatDaily || task.interval
                                          ? '${formatClock('${task.remindAt!.hour}:${twoDigits(task.remindAt!.minute)}')}'
                                              '${task.interval ? ' to ${formatClock(task.remindUntil!)}' : ''}'
                                          : formatReminder(task.remindAt!, daily: false),
                                      style: context.type.bodySmall?.copyWith(color: tone),
                                    ),
                                  ],
                                );
                              }(),
                          ],
                        ),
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
