import 'dart:async';

import 'package:flutter/widgets.dart';

import '../core/logical_day.dart';
import '../core/native_bridge.dart';
import '../data/app_database.dart';
import '../data/repositories.dart';
import '../data/settings_keys.dart';
import '../domain/models.dart';

/// App-wide state: settings snapshot, permission state and the current logical day.
/// Screen view models listen to this plus [DataSignal].
class AppController extends ChangeNotifier with WidgetsBindingObserver {
  AppController({
    required this.bridge,
    required this.database,
    required this.settingsRepo,
    required this.signal,
  });

  final NativeBridge bridge;
  final AppDatabase database;
  final SettingsRepository settingsRepo;
  final DataSignal signal;

  AppSettings settings = const AppSettings({});
  PermissionState permissions = const PermissionState.unknown();
  String today = '';

  StreamSubscription<String>? _sub;
  Timer? _reelDebounce;
  Timer? _dayTimer;

  DateTime get dayStart => LogicalDay.startOf(today, settings.dayResetHour);

  Future<void> init() async {
    settings = await settingsRepo.load();
    await _applyPendingResetHour();
    today = LogicalDay.keyFor(DateTime.now(), settings.dayResetHour);
    permissions = await bridge.permissions();
    WidgetsBinding.instance.addObserver(this);
    _sub = bridge.events.listen(_onNative);
    _scheduleDayRollover();
  }

  /// Fires at the next "day starts at" hour (or a pending new hour, if sooner) so an app left
  /// open overnight moves to the new day. It only re-checks, so firing early never changes the day.
  void _scheduleDayRollover() {
    _dayTimer?.cancel();
    final now = DateTime.now();
    DateTime nextAt(int h) {
      final t = DateTime(now.year, now.month, now.day, h);
      return t.isAfter(now) ? t : DateTime(now.year, now.month, now.day + 1, h);
    }

    var next = nextAt(settings.dayResetHour);
    final pending = settings.pendingResetHour;
    if (pending != null && nextAt(pending).isBefore(next)) next = nextAt(pending);
    _dayTimer = Timer(next.difference(now) + const Duration(seconds: 2), () async {
      if (database.isOpen) {
        await reloadSettings(); // the widget or a notification may have applied a new hour
        await _applyPendingResetHour();
      }
      _checkDay(); // also schedules the next check
      if (database.isOpen) signal.bump();
    });
  }

  void _onNative(String event) {
    switch (event) {
      case 'reelCounted':
        // A fast swipe sends several events; reload once after it settles
        // (also gives the native DB write time to land).
        _reelDebounce?.cancel();
        _reelDebounce = Timer(const Duration(milliseconds: 400), () {
          if (database.isOpen) signal.bump();
        });
      case 'dataChanged':
        if (database.isOpen) signal.bump();
      case 'settingsChanged':
        if (database.isOpen) reloadSettings();
      case 'serviceChanged':
        refreshPermissions();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Skipped while a backup restore has the database closed; it reloads itself after.
    if (state == AppLifecycleState.resumed && database.isOpen) {
      _onResume();
    }
  }

  Future<void> _onResume() async {
    await refreshPermissions();
    await _applyPendingResetHour();
    _checkDay();
    signal.bump();
  }

  /// Same rule as Store.applyPendingResetHour in Kotlin: a new "day starts at" hour applies at
  /// the first moment it doesn't change which day it is, so it can't reset today or bring back
  /// yesterday; at most today ends at the new hour.
  Future<void> _applyPendingResetHour() async {
    final next = settings.pendingResetHour;
    if (next == null) return;
    final now = DateTime.now();
    if (LogicalDay.keyFor(now, settings.dayResetHour) != LogicalDay.keyFor(now, next)) return;
    await update({SettingsKeys.dayResetHour: '$next', SettingsKeys.dayResetNext: ''});
  }

  /// Settings > "New day starts at": applies right away when that keeps today the same day
  /// (most of the time), otherwise within a few hours (see [_applyPendingResetHour]).
  Future<void> setResetHour(int hour) async {
    if (hour == settings.dayResetHour) {
      if (settings.pendingResetHour != null) await update({SettingsKeys.dayResetNext: ''});
      return;
    }
    if (await update({SettingsKeys.dayResetNext: '$hour'})) await _applyPendingResetHour();
  }

  void _checkDay() {
    final now = LogicalDay.keyFor(DateTime.now(), settings.dayResetHour);
    _scheduleDayRollover(); // the hour itself may have changed too
    if (now != today) {
      today = now;
      notifyListeners();
    }
  }

  Future<void> refreshPermissions() async {
    permissions = await bridge.permissions();
    notifyListeners();
  }

  Future<void> reloadSettings() async {
    try {
      settings = await settingsRepo.load();
    } catch (_) {
      return; // database closed (restore in progress); reopenAfterImport reloads
    }
    _checkDay();
    notifyListeners();
  }

  /// Write settings, update the snapshot immediately, notify native.
  /// If the write fails the snapshot is rolled back, so the screen never shows an unsaved value.
  Future<bool> update(Map<String, String> values) async {
    final before = settings;
    settings = settings.merge(values);
    _checkDay();
    notifyListeners();
    try {
      await settingsRepo.set(values);
    } catch (_) {
      settings = before;
      _checkDay();
      notifyListeners();
      return false;
    }
    if (values.containsKey(SettingsKeys.dayResetHour)) signal.bump();
    return true;
  }

  Future<void> setFlag(String key, bool on) async {
    await update({key: on ? '1' : '0'});
  }

  /// Saves keys only Flutter reads (what was celebrated, tips seen) without waking the
  /// counter service, alarms and widget the way [update] does. Best effort.
  Future<void> remember(Map<String, String> values) async {
    settings = settings.merge(values);
    notifyListeners();
    try {
      await settingsRepo.setLocal(values);
    } catch (_) {
      // Database closed for a restore: shown again next time at worst.
    }
  }

  /// Re-read everything after a backup import replaced the database file.
  Future<void> reopenAfterImport() async {
    await database.open();
    await reloadSettings();
    signal.bump();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _sub?.cancel();
    _reelDebounce?.cancel();
    _dayTimer?.cancel();
    super.dispose();
  }
}
