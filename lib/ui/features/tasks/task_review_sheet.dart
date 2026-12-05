import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/format.dart';
import '../../../core/logical_day.dart';
import '../../../data/repositories.dart';
import '../../../domain/models.dart';
import '../../app_controller.dart';
import '../../core/theme.dart';

/// Today's "waiting a week+" review, one task at a time:
/// - **Today** stars it (it's set aside from the review for today).
/// - **Later** picks a day; it waits under Scheduled until then.
/// - **Drop** deletes it, with Undo.
/// - **Not now** sets it aside until tomorrow.
Future<void> showTaskReview(BuildContext context, List<Task> tasks) {
  final repo = context.read<TasksRepository>();
  final app = context.read<AppController>();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _Review(repo: repo, app: app, tasks: tasks),
  );
}

class _Review extends StatefulWidget {
  const _Review({required this.repo, required this.app, required this.tasks});

  final TasksRepository repo;
  final AppController app;
  final List<Task> tasks;

  @override
  State<_Review> createState() => _ReviewState();
}

class _ReviewState extends State<_Review> {
  late final List<Task> _left = [...widget.tasks];
  int _seen = 0;
  Task? _dropped; // the last one dropped, until the next step (Undo)
  String? _note; // e.g. top 3 full
  bool _busy = false; // an action is saving: a second tap does nothing

  String get _today => widget.app.today;

  /// Runs one action on the shown task; [act] returns false when it didn't go ahead.
  Future<void> _step(Future<bool> Function() act) async {
    if (_busy) return;
    _busy = true;
    try {
      final done = await act();
      if (done && mounted) {
        setState(() {
          _left.removeAt(0);
          _seen++;
          _note = null;
        });
      }
    } finally {
      _busy = false;
    }
  }

  Future<bool> _star(Task t) async {
    if (!await widget.repo.setTop(t.id, true)) {
      if (mounted) setState(() => _note = 'Top 3 is full. Unstar one first, or pick another.');
      return false;
    }
    await widget.repo.skipReview(t.id, _today);
    _dropped = null;
    return true;
  }

  Future<bool> _later(Task t) async {
    final t0 = LogicalDay.parse(_today);
    final first = DateTime(t0.year, t0.month, t0.day + 1);
    final picked = await showDatePicker(
      context: context,
      initialDate: first,
      firstDate: first,
      lastDate: first.add(const Duration(days: 365)),
    );
    if (picked == null) return false;
    await widget.repo.setStartDay(t.id, LogicalDay.format(picked));
    _dropped = null;
    return true;
  }

  Future<bool> _drop(Task t) async {
    await widget.repo.delete(t.id);
    _dropped = t;
    return true;
  }

  Future<bool> _notNow(Task t) async {
    await widget.repo.skipReview(t.id, _today);
    _dropped = null;
    return true;
  }

  Future<void> _undo() async {
    final t = _dropped;
    if (t == null || _busy) return;
    setState(() {
      _dropped = null;
      _left.insert(0, t);
      _seen--;
    });
    await widget.repo.restore(t);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final total = widget.tasks.length;
    final t = _left.isEmpty ? null : _left.first;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text('Waiting a week+', style: context.type.headlineSmall)),
                Text(t == null ? 'All $total' : '${_seen + 1} of $total', style: context.type.labelMedium),
              ],
            ),
            const SizedBox(height: 16),
            if (t == null) ...[
              Row(
                children: [
                  Icon(Icons.check_circle_rounded, color: c.good),
                  const SizedBox(width: 10),
                  Expanded(child: Text('All reviewed. The list is honest again.', style: context.type.bodyLarge)),
                ],
              ),
            ] else ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: c.surfaceHigh, borderRadius: BorderRadius.circular(18)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.title, style: context.type.titleLarge, maxLines: 3, overflow: TextOverflow.ellipsis),
                    if (t.description != null) ...[
                      const SizedBox(height: 4),
                      Text(t.description!, style: context.type.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(Icons.hourglass_bottom_rounded, size: 14, color: c.warn),
                        const SizedBox(width: 4),
                        Text(
                          formatTaskAge(t.daysOpen(_today, widget.app.settings.dayResetHour)),
                          style: context.type.bodySmall?.copyWith(color: c.warn),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (_note != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(_note!, style: context.type.bodySmall?.copyWith(color: c.warn)),
                ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () => _step(() => _star(t)),
                      icon: const Icon(Icons.star_rounded, size: 18),
                      label: const Text('Today'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: () => _step(() => _later(t)),
                      icon: const Icon(Icons.event_outlined, size: 18),
                      label: const Text('Later'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(foregroundColor: c.bad),
                      onPressed: () => _step(() => _drop(t)),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Drop'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _step(() => _notNow(t)),
                      icon: const Icon(Icons.snooze_rounded, size: 18),
                      label: const Text('Not now'),
                    ),
                  ),
                ],
              ),
            ],
            if (_dropped != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Dropped "${_dropped!.title}"',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.type.bodySmall,
                      ),
                    ),
                    TextButton(onPressed: _undo, child: const Text('Undo')),
                  ],
                ),
              ),
            if (t == null) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done')),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
