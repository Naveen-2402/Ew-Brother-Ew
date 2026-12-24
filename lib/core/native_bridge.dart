import 'dart:async';

import 'package:flutter/services.dart';

/// Permission state reported by the native side.
class PermissionState {
  const PermissionState({
    required this.accessibility,
    required this.serviceRunning,
    required this.usage,
    required this.notifications,
    required this.battery,
    this.fullScreen = true,
    this.alertNotifications = true,
    this.exactAlarms = true,
    this.alarmVolume = true,
  });

  const PermissionState.unknown()
      : accessibility = false,
        serviceRunning = false,
        usage = false,
        notifications = false,
        battery = false,
        fullScreen = true,
        alertNotifications = true,
        exactAlarms = true,
        alarmVolume = true;

  final bool accessibility;
  final bool serviceRunning;
  final bool usage;
  final bool notifications;
  final bool battery;

  /// Alerts may show full screen over the lock screen (only asked for on Android 14+).
  final bool fullScreen;

  /// Alert notifications can pop up: notifications on, the Alerts channel not turned down.
  final bool alertNotifications;

  /// Alerts ring on time (can only be off on Android 12).
  final bool exactAlarms;

  /// Alarm volume is above zero (alerts ring at alarm volume).
  final bool alarmVolume;

  bool get counting => accessibility && serviceRunning;
  bool get allCore => counting && usage && notifications;
}

/// Wrapper around the "ew/native" MethodChannel. Method names MUST match MainActivity.kt.
class NativeBridge {
  NativeBridge() {
    _channel.setMethodCallHandler((call) async {
      _events.add(call.method);
      return null;
    });
  }

  static const _channel = MethodChannel('ew/native');
  static const _sky = EventChannel('ew/sky');
  final _events = StreamController<String>.broadcast();

  /// "reelCounted", "dataChanged", "settingsChanged", "serviceChanged", "launchAction".
  Stream<String> get events => _events.stream;

  Future<String> dbPath() async {
    final path = await _channel.invokeMethod<String>('dbPath');
    if (path == null) throw StateError('The database path is not available');
    return path;
  }

  Future<PermissionState> permissions() async {
    try {
      final m = await _channel.invokeMapMethod<String, bool>('permissions') ?? {};
      return PermissionState(
        accessibility: m['accessibility'] ?? false,
        serviceRunning: m['serviceRunning'] ?? false,
        usage: m['usage'] ?? false,
        notifications: m['notifications'] ?? false,
        battery: m['battery'] ?? false,
        fullScreen: m['fullScreen'] ?? true,
        alertNotifications: m['alertNotifications'] ?? true,
        exactAlarms: m['exactAlarms'] ?? true,
        alarmVolume: m['alarmVolume'] ?? true,
      );
    } on PlatformException {
      return const PermissionState.unknown();
    }
  }

  Future<void> openAccessibility() => _call('openAccessibility');
  Future<void> openUsageAccess() => _call('openUsageAccess');
  Future<void> requestNotifications() => _call('requestNotifications');
  Future<void> openNotificationSettings() => _call('openNotificationSettings');
  Future<void> openFullScreen() => _call('openFullScreen');
  Future<void> openAlertChannel() => _call('openAlertChannel');
  Future<void> openExactAlarms() => _call('openExactAlarms');
  Future<void> raiseAlarmVolume() => _call('raiseAlarmVolume');

  /// Phone maker group: "xiaomi", "samsung", "oppo" (also Realme/OnePlus), "vivo",
  /// "huawei" (also Honor) or "other" (stock Android: Pixel, Motorola, Nokia, ...).
  Future<String> deviceFamily() async {
    try {
      return await _channel.invokeMethod<String>('deviceFamily') ?? 'other';
    } on PlatformException {
      return 'other';
    }
  }

  /// [unrestricted]: ask for "No restrictions". false: open the page to pick "Battery saver".
  Future<void> openBattery({bool unrestricted = true}) =>
      _call('openBattery', {'mode': unrestricted ? 'unrestricted' : 'saver'});
  Future<void> openAutostart() => _call('openAutostart');

  /// Xiaomi "Other permissions" (lock screen, background pop-ups); App info elsewhere.
  Future<void> openOtherPermissions() => _call('openOtherPermissions');
  Future<void> openAppDetails() => _call('openAppDetails');

  /// Tell the service, alarms, widget and status notification that settings changed.
  Future<void> settingsChanged() => _call('settingsChanged');

  /// What the app was opened for from outside ("addTask", "openFocus"), handed out once; null if nothing.
  Future<String?> takeLaunchAction() async {
    try {
      return await _channel.invokeMethod<String>('takeLaunchAction');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Tasks/habits changed: refresh widget and reminder alarms.
  Future<void> dataChanged() => _call('dataChanged');

  /// Focus timer. The native side runs it (FocusTimer.kt); each call returns once it's stored.
  Future<void> focusStart(int minutes, int? taskId) => _call('focusStart', {'minutes': minutes, 'taskId': taskId});
  Future<void> focusBreak() => _call('focusBreak');
  Future<void> focusStop() => _call('focusStop');

  /// Ends the session or break whose time is up (the end alarm does the same).
  Future<void> focusCheck() => _call('focusCheck');

  /// Foreground seconds per app between [start] and [end].
  Future<List<({String package, String label, int seconds})>> usage(
      DateTime start, DateTime end) async {
    try {
      final list = await _channel.invokeListMethod<Map<Object?, Object?>>('usage', {
            'start': start.millisecondsSinceEpoch,
            'end': end.millisecondsSinceEpoch,
          }) ??
          [];
      return [
        for (final m in list)
          (
            package: m['package'] as String,
            label: m['label'] as String,
            seconds: (m['seconds'] as num).toInt(),
          ),
      ];
    } on PlatformException {
      return [];
    }
  }

  Future<List<({String package, String label})>> launchableApps() async {
    try {
      final list = await _channel.invokeListMethod<Map<Object?, Object?>>('launchableApps') ?? [];
      return [
        for (final m in list) (package: m['package'] as String, label: m['label'] as String),
      ];
    } on PlatformException {
      return [];
    }
  }

  Future<List<String>> detectionLog() async {
    try {
      return await _channel.invokeListMethod<String>('detectionLog') ?? [];
    } on PlatformException {
      return [];
    }
  }

  /// The counter's live log, newest first (app switches, overlays, YouTube counting).
  Future<List<String>> debugLog() async {
    try {
      return await _channel.invokeListMethod<String>('debugLog') ?? [];
    } on PlatformException {
      return [];
    }
  }

  /// Returns false if the accessibility service is not running.
  Future<bool> previewPause() async {
    try {
      return await _channel.invokeMethod<bool>('previewPause') ?? false;
    } on PlatformException {
      return false;
    }
  }

  /// "ok", "cancelled" or "error: ...".
  Future<String> exportBackup(String fileName) async {
    try {
      return await _channel.invokeMethod<String>('exportBackup', {'fileName': fileName}) ?? 'cancelled';
    } on PlatformException catch (e) {
      return 'error: ${e.message ?? e.code}';
    }
  }

  Future<String> importBackup() async =>
      await _channel.invokeMethod<String>('importBackup') ?? 'cancelled';

  /// Loads the games' sounds, so the first one plays on time.
  Future<void> loadSounds() => _call('loadSounds');

  /// A short game sound (names in GameSounds.kt). [rate]: 0.5 to 2, speed and pitch together.
  Future<void> playSound(String name, double rate) => _call('playSound', {'name': name, 'rate': rate});

  /// Where the phone points, about 50 times a second while someone listens: the way its back looks
  /// and the way the top of the screen points (east, north, up), the declination in degrees, and 1
  /// when the compass is unsure. An error: this phone can't tell.
  Stream<List<double>> pointing(double lat, double lon) =>
      _sky.receiveBroadcastStream({'lat': lat, 'lon': lon}).map((e) => e as List<double>);

  /// About where the phone is. [status]: "ok", "denied", "off" (location is switched off) or "none".
  /// [ask]: show Android's question if it isn't allowed yet.
  Future<({String status, double lat, double lon})> locate({required bool ask}) async {
    try {
      final m = await _channel.invokeMapMethod<String, Object?>('locate', {'ask': ask}) ?? {};
      return (
        status: m['status'] as String? ?? 'none',
        lat: (m['lat'] as num? ?? 0).toDouble(),
        lon: (m['lon'] as num? ?? 0).toDouble(),
      );
    } on PlatformException {
      return (status: 'none', lat: 0.0, lon: 0.0);
    }
  }

  Future<void> _call(String method, [Map<String, Object?>? args]) async {
    try {
      await _channel.invokeMethod<void>(method, args);
    } on PlatformException {
      // Native side unavailable; nothing useful to do.
    }
  }
}
