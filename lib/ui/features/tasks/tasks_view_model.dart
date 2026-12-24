import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import '../../../data/focus_repository.dart';
import '../../../data/repositories.dart';
import '../../../domain/messages.dart';
import '../../../domain/models.dart';
import '../../app_controller.dart';
import '../../core/celebrations.dart';
import '../../core/widgets/common.dart';

class TasksViewModel extends ChangeNotifier {
  TasksViewModel({required this.app, required this.repo, required this.focus, required this.celebrations}) {
    app.addListener(_onApp);
    app.signal.addListener(load);
    load();
  }

  factory TasksViewModel.of(BuildContext c) => TasksViewModel(
        app: c.read<AppController>(),
        repo: c.read<TasksRepository>(),
        focus: c.read<FocusRepository>(),
        celebrations: c.read<Celebrations>(),
      );

  final AppController app;
  final TasksRepository repo;
  final FocusRepository focus;
  final Celebrations celebrations;

  List<Task> open = const [];
  List<Task> doneToday = const [];
  List<Task> scheduled = const [];

  /// Open repeat-daily tasks: days in a row done before today (2 or more only).
  Map<int, int> runs = const {};

  /// Minutes focused on a task so far, by task id.
  Map<int, int> focused = const {};
  bool loaded = false;
  String _day = '';
  bool _disposed = false;
  int _generation = 0;

  int get starred => open.where((t) => t.isTop3).length;

  void _onApp() {
    if (app.today != _day) load();
  }

  Future<void> load() async {
    if (!app.database.isOpen) return;
    final gen = ++_generation;
    _day = app.today;
    final ({List<Task> open, List<Task> doneToday, List<Task> scheduled}) r;
    final Map<int, int> daily;
    final Map<int, int> minutes;
    try {
      await repo.rollover(app.dayStart);
      r = await repo.list(app.dayStart);
      daily = await repo.dailyRuns(
        [for (final t in r.open) if (t.repeatDaily) t.id],
        app.today,
        app.settings.dayResetHour,
      );
      minutes = await focus.perTask();
    } catch (_) {
      return; // keep what's on screen; the next signal loads again
    }
    if (gen != _generation || _disposed) return; // a newer load is on its way
    open = r.open;
    doneToday = r.doneToday;
    scheduled = r.scheduled;
    runs = daily;
    focused = minutes;
    loaded = true;
    _notify();
  }

  /// Ticks [t] off and returns the line for the snack. A top 3 task also gets a burst.
  String complete(Task t) {
    tickHaptic();
    final line = taskDoneLine(
      t,
      openLeft: open.length - 1,
      daysOpen: t.daysOpen(app.today, app.settings.dayResetHour),
      hour: DateTime.now().hour,
    );
    open = open.where((x) => x.id != t.id).toList();
    _notify();
    if (t.isTop3 && app.settings.celebrations) celebrations.add(Celebration(CelebrationKind.burst));
    repo.setDone(t.id, true).ignore(); // the list reloads on the next signal either way
    return line;
  }

  Future<void> reopen(Task t) async {
    tickHaptic();
    await repo.setDone(t.id, false);
  }

  Future<void> delete(Task t) async {
    open = open.where((x) => x.id != t.id).toList();
    _notify();
    await repo.delete(t.id);
  }

  Future<void> restore(Task t) => repo.restore(t);

  /// false when 3 are already starred.
  Future<bool> toggleTop(Task t) => repo.setTop(t.id, !t.isTop3);

  Future<void> save(Task t) => repo.update(t);

  /// [newIndex] is already adjusted for the removed item (onReorderItem).
  Future<void> reorder(int oldIndex, int newIndex) async {
    final list = [...open];
    final item = list.removeAt(oldIndex);
    list.insert(newIndex, item);
    open = list;
    _notify();
    await repo.reorder([for (final t in list) t.id]);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    app.removeListener(_onApp);
    app.signal.removeListener(load);
    super.dispose();
  }
}
