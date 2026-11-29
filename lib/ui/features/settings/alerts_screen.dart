import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/format.dart';
import '../../../core/native_bridge.dart';
import '../../../data/repositories.dart';
import '../../../domain/models.dart';
import '../../app_controller.dart';
import '../../core/theme.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/every_picker.dart';
import '../tasks/task_sheets.dart';

/// Alerts waiting to ring, and "New alert". An alert rings once at its time with the alarm
/// sound (full screen when the phone is locked), unless its task or habit is already done.
class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key});

  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> with WidgetsBindingObserver {
  late final _repo = context.read<AlertsRepository>();
  late final _signal = context.read<DataSignal>();
  late final _bridge = context.read<NativeBridge>();
  List<Alert> _alerts = const [];
  bool _loaded = false;
  bool _fullScreen = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _signal.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _signal.removeListener(_load);
    super.dispose();
  }

  /// Back from the full-screen settings page: check again.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final List<Alert> next;
    final PermissionState perms;
    try {
      next = await _repo.upcoming();
      perms = await _bridge.permissions();
    } catch (_) {
      return; // e.g. the database is closed for a restore; the next signal loads again
    }
    if (!mounted) return;
    setState(() {
      _alerts = next;
      _fullScreen = perms.fullScreen;
      _loaded = true;
    });
  }

  Future<void> _new() async {
    final app = context.read<AppController>();
    final tasks = context.read<TasksRepository>();
    final habits = context.read<HabitsRepository>();
    final t = await tasks.list(app.dayStart);
    final h = await habits.statuses(app.today);
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _AlertForm(
        repo: _repo,
        tasks: [...t.open, ...t.scheduled],
        habits: [for (final s in h) s.habit],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    return Scaffold(
      appBar: AppBar(title: const Text('Alerts')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _new,
        backgroundColor: c.good,
        foregroundColor: c.onAccent,
        icon: const Icon(Icons.add_rounded),
        label: const Text('New alert'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          if (!_fullScreen)
            ListTile(
              leading: Icon(Icons.fullscreen_rounded, color: c.warn),
              title: const Text('Allow full screen'),
              subtitle: const Text('Off: alerts still ring, as a banner instead of over the lock screen.'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _bridge.openFullScreen,
            ),
          if (_loaded && _alerts.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: Text(
                'No alerts. An alert rings at the time you pick, for a task, a habit or anything. '
                "It's skipped if that task or habit is already done.",
                style: context.type.bodyMedium?.copyWith(color: c.muted),
              ),
            ),
          for (final a in _alerts)
            ListTile(
              leading: Icon(
                a.taskId != null
                    ? Icons.check_circle_outline_rounded
                    : a.habitId != null
                        ? Icons.repeat_rounded
                        : Icons.alarm_rounded,
                color: c.muted,
              ),
              title: Text(a.title, maxLines: 2, overflow: TextOverflow.ellipsis),
              subtitle: Text(formatReminder(a.at, daily: false)),
              trailing: IconButton(
                tooltip: 'Delete alert',
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: () => _repo.delete(a.id),
              ),
            ),
        ],
      ),
    );
  }
}

enum _For { task, habit, text }

class _AlertForm extends StatefulWidget {
  const _AlertForm({required this.repo, required this.tasks, required this.habits});

  final AlertsRepository repo;
  final List<Task> tasks;
  final List<Habit> habits;

  @override
  State<_AlertForm> createState() => _AlertFormState();
}

class _AlertFormState extends State<_AlertForm> {
  late _For _for = widget.tasks.isNotEmpty ? _For.task : (widget.habits.isNotEmpty ? _For.habit : _For.text);
  int? _taskId;
  int? _habitId;
  final _text = TextEditingController();
  DateTime? _at;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final text = _text.text.trim();
    final missing = switch (_for) {
      _For.task => _taskId == null ? 'Pick a task.' : null,
      _For.habit => _habitId == null ? 'Pick a habit.' : null,
      _For.text => text.isEmpty ? 'Write what the alert is for.' : null,
    };
    if (missing != null) {
      showSnack(context, missing);
      return;
    }
    final at = _at;
    if (at == null || !at.isAfter(DateTime.now())) {
      showSnack(context, at == null ? 'Pick when it rings.' : 'That time has passed. Pick a later one.');
      return;
    }
    Navigator.of(context).pop();
    await widget.repo.add(
      at,
      taskId: _for == _For.task ? _taskId : null,
      habitId: _for == _For.habit ? _habitId : null,
      text: _for == _For.text ? text : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + inset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('New alert', style: context.type.headlineSmall),
            const SizedBox(height: 16),
            SegmentedButton<_For>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: _For.task, label: Text('Task')),
                ButtonSegment(value: _For.habit, label: Text('Habit')),
                ButtonSegment(value: _For.text, label: Text('Anything')),
              ],
              selected: {_for},
              onSelectionChanged: (s) => setState(() => _for = s.first),
            ),
            const SizedBox(height: 12),
            switch (_for) {
              _For.task => widget.tasks.isEmpty
                  ? Text('No open tasks.', style: context.type.bodyMedium)
                  : DropdownButton<int>(
                      isExpanded: true,
                      value: _taskId,
                      hint: const Text('Pick a task'),
                      items: [
                        for (final t in widget.tasks)
                          DropdownMenuItem(value: t.id, child: Text(t.title, overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (v) => setState(() => _taskId = v),
                    ),
              _For.habit => widget.habits.isEmpty
                  ? Text('No habits yet.', style: context.type.bodyMedium)
                  : DropdownButton<int>(
                      isExpanded: true,
                      value: _habitId,
                      hint: const Text('Pick a habit'),
                      items: [
                        for (final h in widget.habits)
                          DropdownMenuItem(value: h.id, child: Text(h.name, overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (v) => setState(() => _habitId = v),
                    ),
              _For.text => TextField(
                  controller: _text,
                  autofocus: true,
                  textCapitalization: TextCapitalization.sentences,
                  maxLength: maxTitleLength,
                  decoration: const InputDecoration(hintText: 'Call home, leave for the bus', counterText: ''),
                ),
            },
            TimeTile(
              label: 'Rings',
              value: _at == null ? 'Pick a date and time' : formatReminder(_at!, daily: false),
              onTap: () async {
                final v = await pickTaskReminder(context, initial: _at, daily: false);
                if (v != null && mounted) setState(() => _at = v);
              },
            ),
            const SizedBox(height: 4),
            Text(
              _for == _For.text
                  ? 'Rings with the alarm sound until you answer.'
                  : 'Rings with the alarm sound until you answer. Skipped if it is already done by then.',
              style: context.type.bodySmall,
            ),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(onPressed: _save, child: const Text('Add alert')),
            ),
          ],
        ),
      ),
    );
  }
}
