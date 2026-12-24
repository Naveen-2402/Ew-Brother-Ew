import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../data/focus_repository.dart';
import '../../../data/repositories.dart';
import '../../../data/settings_keys.dart';
import '../../../domain/focus.dart';
import '../../../domain/library.dart';
import '../../../domain/models.dart';
import '../../app_controller.dart';

enum FocusPhase { setup, focus, done, rest }

class FocusViewModel extends ChangeNotifier {
  FocusViewModel({required this.app, required this.repo, required this.tasksRepo})
      : minutes = app.settings.timerMinutes {
    app.signal.addListener(load);
    load();
  }

  factory FocusViewModel.of(BuildContext c) =>
      FocusViewModel(app: c.read<AppController>(), repo: c.read<FocusRepository>(), tasksRepo: c.read<TasksRepository>());

  final AppController app;
  final FocusRepository repo;
  final TasksRepository tasksRepo;

  /// Picked on the dial.
  int minutes;

  /// The task picked for the next session.
  Task? task;
  List<Task> tasks = const [];

  FocusRun? run;

  /// The session that just ended, until it's answered (a break, another one, or closed).
  Book? finished;
  FocusDay today = (sessions: 0, minutes: 0);
  bool loaded = false;

  Timer? _tick;
  bool _busy = false;
  bool _disposed = false;
  int _generation = 0;

  FocusPhase get phase {
    final r = run;
    if (r != null) return r.isBreak ? FocusPhase.rest : FocusPhase.focus;
    return finished != null ? FocusPhase.done : FocusPhase.setup;
  }

  int get nextBreak => breakMinutes(app.settings.timerBreak, today.sessions);

  Future<void> load() async {
    if (!app.database.isOpen) return;
    final gen = ++_generation;
    try {
      final r = await repo.running();
      final f = await repo.justFinished(DateTime.now().subtract(const Duration(minutes: 15)));
      final d = await repo.day(app.dayStart);
      final t = (await tasksRepo.list(app.dayStart)).open;
      if (gen != _generation || _disposed) return;
      run = r;
      finished = f;
      today = d;
      tasks = t;
      task = t.where((x) => x.id == task?.id).firstOrNull; // done or deleted meanwhile
      loaded = true;
    } catch (_) {
      return; // database closed for a restore: the next signal loads again
    }
    _tick?.cancel();
    _tick = run == null ? null : Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    notifyListeners();
  }

  void _onTick() {
    final r = run;
    if (r == null) return;
    // Time is up on screen: don't wait for the alarm (it can be a moment late).
    if (r.left(DateTime.now()) == Duration.zero) _native(app.bridge.focusCheck);
    notifyListeners();
  }

  void setMinutes(int m) {
    if (m == minutes) return;
    minutes = m;
    notifyListeners();
  }

  void setTask(Task? t) {
    task = t;
    notifyListeners();
  }

  Future<void> start() async {
    await app.remember({SettingsKeys.timerMinutes: '$minutes'});
    await _native(() => app.bridge.focusStart(minutes, task?.id));
  }

  Future<void> again() {
    final f = finished;
    return f == null ? start() : _native(() => app.bridge.focusStart(f.pages, _openTask(f.taskId)));
  }

  int? _openTask(int? id) => tasks.any((t) => t.id == id) ? id : null;

  Future<void> startBreak() => _native(app.bridge.focusBreak);

  /// Gives up the session, or ends the break.
  Future<void> stop() => _native(app.bridge.focusStop);

  /// Back to the dial from the "done" view.
  Future<void> close() async {
    final f = finished;
    if (f == null) return;
    await app.remember({SettingsKeys.timerSeen: '${f.id}'});
    await load();
  }

  /// One native call at a time, then the new state (a double tap starts one session).
  Future<void> _native(Future<void> Function() call) async {
    if (_busy) return;
    _busy = true;
    try {
      await call();
    } finally {
      _busy = false;
    }
    if (!_disposed) await load();
  }

  @override
  void dispose() {
    _disposed = true;
    _tick?.cancel();
    app.signal.removeListener(load);
    super.dispose();
  }
}
