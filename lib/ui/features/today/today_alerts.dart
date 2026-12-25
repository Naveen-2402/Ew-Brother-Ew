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
import '../../core/widgets/picture_tile.dart';
import '../tasks/task_sheets.dart';
import 'alert_looks.dart';
import 'below_lake.dart' show BellPainter;
import 'below_wood.dart' show OwlPainter;

/// Today's "Alerts" section: the next alerts (3, "Show all" for more), + New, and a row for each
/// phone setting that would keep alerts from ringing well (notifications, exact alarms on
/// Android 12, alarm volume, and full screen while an alert is due within a day: some phones,
/// like HyperOS, turn it off by themselves, so asking all the time would nag). An alert rings at
/// its time with the alarm sound at alarm volume (full screen when the phone is locked) until
/// answered; 10 minutes unanswered, it snoozes itself and rings again. It doesn't ring if its task or habit is already done.
class TodayAlerts extends StatefulWidget {
  const TodayAlerts({super.key, required this.look, required this.page, required this.time, required this.frame});

  final HomeLook look;

  /// The page's own context for the sheet: it keeps the app's colours.
  final BuildContext page;

  /// The clock of the picture around it.
  final double Function() time;
  final Listenable frame;

  @override
  State<TodayAlerts> createState() => _TodayAlertsState();
}

class _TodayAlertsState extends State<TodayAlerts> with WidgetsBindingObserver {
  static const _shown = 3;

  late final _repo = context.read<AlertsRepository>();
  late final _signal = context.read<DataSignal>();
  late final _bridge = context.read<NativeBridge>();
  List<Alert> _alerts = const [];
  bool _loaded = false;
  PermissionState _perms = const PermissionState.unknown();
  bool _all = false;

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

  /// Back from a settings page: check again.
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
      _perms = perms;
      _loaded = true;
    });
  }

  Future<void> _new() async {
    final app = context.read<AppController>();
    final tasks = context.read<TasksRepository>();
    final habits = context.read<HabitsRepository>();
    final page = widget.page;
    final t = await tasks.list(app.dayStart);
    final h = await habits.statuses(app.today);
    if (!mounted || !page.mounted) return;
    await showModalBottomSheet<void>(
      context: page,
      isScrollControlled: true,
      builder: (_) => _AlertForm(
        repo: _repo,
        tasks: [...t.open, ...t.scheduled],
        habits: [for (final s in h) s.habit],
        bridge: _bridge,
        fullScreen: _perms.fullScreen,
      ),
    );
  }

  Future<void> _raiseVolume() async {
    await _bridge.raiseAlarmVolume();
    await _load();
  }

  /// A row for a phone setting that keeps alerts from ringing well.
  Widget _fix(IconData icon, String title, String subtitle, VoidCallback onTap) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20),
        leading: Icon(icon, color: context.ew.warn),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: onTap,
      );

  @override
  Widget build(BuildContext context) {
    final c = context.ew;
    final p = _perms;
    final shown = _all ? _alerts : _alerts.take(_shown).toList();
    final dayAhead = DateTime.now().add(const Duration(hours: 24));
    final dueSoon = _alerts.any((a) => a.at.isBefore(dayAhead));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Alerts',
          trailing: TextButton.icon(
            onPressed: _new,
            icon: const Icon(Icons.add_rounded, size: 20),
            label: const Text('New'),
          ),
        ),
        if (!p.alertNotifications)
          _fix(
            Icons.notifications_off_rounded,
            'Turn on alert notifications',
            'Off: alerts still ring, but you may have to open the app to stop them.',
            p.notifications ? _bridge.openAlertChannel : _bridge.requestNotifications,
          ),
        if (!p.exactAlarms)
          _fix(Icons.alarm_off_rounded, 'Allow alarms', 'Off: alerts can ring late.', _bridge.openExactAlarms),
        if (!p.alarmVolume)
          _fix(Icons.volume_off_rounded, 'Alarm volume is off', 'Alerts ring at alarm volume. Tap to turn it up.',
              _raiseVolume),
        if (!p.fullScreen && dueSoon)
          _fix(Icons.fullscreen_rounded, 'Allow full screen',
              'Off: the next alert rings as a banner, not over the lock screen. Some phones turn this off by themselves.',
              _bridge.openFullScreen),
        for (final a in shown)
          ListTile(
            contentPadding: const EdgeInsets.only(left: 20, right: 8),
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
        if (_alerts.length > _shown)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 8),
              child: TextButton(
                onPressed: () => setState(() => _all = !_all),
                child: Text(_all ? 'Show less' : 'Show all ${_alerts.length}'),
              ),
            ),
          ),
        _Keeper(
          look: widget.look,
          awake: _alerts.isNotEmpty,
          empty: _loaded && _alerts.isEmpty,
          time: widget.time,
          frame: widget.frame,
          onTap: _new,
        ),
      ],
    );
  }
}

/// The end of the page: the bell on the lake floor or the owl on its branch, asleep while no alert is
/// set. A tap on it makes a new one, like "New".
class _Keeper extends StatelessWidget {
  const _Keeper({
    required this.look,
    required this.awake,
    required this.empty,
    required this.time,
    required this.frame,
    required this.onTap,
  });

  final HomeLook look;
  final bool awake;
  final bool empty;
  final double Function() time;
  final Listenable frame;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (line, tall, room) = switch (look) {
      HomeLook.lake => ('No alerts. The bell is asleep.', 134.0, 120.0),
      HomeLook.wood => ('No alerts. The owl sleeps.', 156.0, 150.0),
      HomeLook.lights => ('No alerts.', 124.0, 20.0),
    };
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: tall),
      child: Stack(
        children: [
          if (look != HomeLook.lights)
            Positioned(
              right: look == HomeLook.lake ? 14 : 0,
              bottom: look == HomeLook.lake ? 22 : 30,
              child: ExcludeSemantics(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onTap,
                  child: RepaintBoundary(
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(end: awake ? 1 : 0),
                      duration: const Duration(milliseconds: 600),
                      curve: Curves.easeOutCubic,
                      builder: (_, v, _) => look == HomeLook.lake
                          ? CustomPaint(size: BellPainter.size, painter: BellPainter(awake: v, time: time, repaint: frame))
                          : CustomPaint(size: OwlPainter.size, painter: OwlPainter(awake: v, time: time, repaint: frame)),
                    ),
                  ),
                ),
              ),
            ),
          Padding(
            padding: EdgeInsets.fromLTRB(20, 6, room, 90),
            child: empty ? Text(line, style: context.type.bodyMedium?.copyWith(color: context.ew.muted)) : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }
}

enum _For { task, habit, text }

class _AlertForm extends StatefulWidget {
  const _AlertForm({
    required this.repo,
    required this.tasks,
    required this.habits,
    required this.bridge,
    required this.fullScreen,
  });

  final AlertsRepository repo;
  final List<Task> tasks;
  final List<Habit> habits;
  final NativeBridge bridge;

  /// Full screen notifications allowed when the sheet opened (always true below Android 14).
  final bool fullScreen;

  @override
  State<_AlertForm> createState() => _AlertFormState();
}

class _AlertFormState extends State<_AlertForm> with WidgetsBindingObserver {
  late bool _fullScreen = widget.fullScreen;
  late _For _for = widget.tasks.isNotEmpty ? _For.task : (widget.habits.isNotEmpty ? _For.habit : _For.text);
  int? _taskId;
  int? _habitId;
  final _text = TextEditingController();
  DateTime? _at;

  /// The picture it rings with; null: one at random.
  AlertLook? _look;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _text.dispose();
    super.dispose();
  }

  /// Back from the full screen settings page ("Allow"): check again.
  @override
  Future<void> didChangeAppLifecycleState(AppLifecycleState state) async {
    if (state != AppLifecycleState.resumed || _fullScreen) return;
    final p = await widget.bridge.permissions();
    if (mounted) setState(() => _fullScreen = p.fullScreen);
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
      look: _look,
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
            const SizedBox(height: 8),
            Text('Picture', style: context.type.titleMedium),
            const SizedBox(height: 8),
            Row(
              children: [
                for (final (look, label) in const [
                  (null, 'Random'),
                  (AlertLook.lighthouse, 'Lighthouse'),
                  (AlertLook.rooster, 'Rooster'),
                  (AlertLook.owl, 'Owl'),
                  (AlertLook.lanterns, 'Lanterns'),
                ]) ...[
                  if (look != null) const SizedBox(width: 6),
                  Expanded(
                    child: PictureTile(
                      label: label,
                      says: '$label picture',
                      on: _look == look,
                      onTap: () => setState(() => _look = look),
                      picture: look == null ? null : RepaintBoundary(child: CustomPaint(painter: AlertLookPainter(look))),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            Text(
              _for == _For.text
                  ? 'Rings with the alert sound until you answer.'
                  : 'Rings with the alert sound until you answer. Skipped if it is already done by then.',
              style: context.type.bodySmall,
            ),
            if (!_fullScreen)
              Row(
                children: [
                  Icon(Icons.fullscreen_exit_rounded, size: 18, color: context.ew.warn),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Full screen is off, so it rings as a banner.',
                      style: context.type.bodySmall?.copyWith(color: context.ew.warn),
                    ),
                  ),
                  TextButton(onPressed: widget.bridge.openFullScreen, child: const Text('Allow')),
                ],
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
