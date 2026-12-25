import 'dart:convert';

import '../core/format.dart';
import '../core/logical_day.dart';
import '../data/settings_keys.dart';

class Task {
  const Task({
    required this.id,
    required this.title,
    required this.isDone,
    required this.isTop3,
    required this.repeatDaily,
    required this.createdAt,
    required this.doneAt,
    required this.position,
    this.remindAt,
    this.remindEvery = 0,
    this.remindUntil,
    this.startDay,
    this.description,
    this.link,
  });

  factory Task.fromRow(Map<String, Object?> r) => Task(
        id: r['id'] as int,
        title: r['title'] as String,
        isDone: r['is_done'] == 1,
        isTop3: r['is_top3'] == 1,
        repeatDaily: r['repeat_daily'] == 1,
        createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
        doneAt: r['done_at'] == null ? null : DateTime.fromMillisecondsSinceEpoch(r['done_at'] as int),
        position: r['position'] as int,
        remindAt: r['remind_at'] == null ? null : DateTime.fromMillisecondsSinceEpoch(r['remind_at'] as int),
        remindEvery: (r['remind_every'] as int?) ?? 0,
        remindUntil: r['remind_until'] as String?,
        startDay: r['start_day'] as String?,
        description: r['description'] as String?,
        link: r['link'] as String?,
      );

  final int id;
  final String title;
  final bool isDone;
  final bool isTop3;
  final bool repeatDaily;
  final DateTime createdAt;
  final DateTime? doneAt;
  final int position;

  /// Reminder time. Repeat-daily tasks are reminded every day at its time of day.
  final DateTime? remindAt;

  /// Repeat reminder: every [remindEvery] minutes from [remindAt]'s time of day until
  /// [remindUntil] ("HH:mm"), every day until the task is done.
  final int remindEvery;
  final String? remindUntil;

  /// "Schedule for later": the logical day key ("yyyy-MM-dd") it first shows on. null = shows now.
  final String? startDay;

  /// Optional notes, and a link (tap to copy). null = none; never empty.
  final String? description;
  final String? link;

  bool get interval => remindAt != null && remindEvery > 0 && remindUntil != null;

  /// Still waiting for its day (shown only under "Scheduled").
  bool scheduledAfter(String today) => startDay != null && startDay!.compareTo(today) > 0;

  /// Open this many days or more: "old" (hourglass on its line, offered in Today's review).
  static const oldAfterDays = 7;

  /// Days on the list: since the day it was added, or since its scheduled day came if later.
  int daysOpen(String today, int resetHour) {
    final added = LogicalDay.keyFor(createdAt, resetHour);
    final since = startDay != null && startDay!.compareTo(added) > 0 ? startDay! : added;
    return daysBetween(since, today);
  }

  Map<String, Object?> toRow() => {
        'id': id,
        'title': title,
        'is_done': isDone ? 1 : 0,
        'is_top3': isTop3 ? 1 : 0,
        'repeat_daily': repeatDaily ? 1 : 0,
        'created_at': createdAt.millisecondsSinceEpoch,
        'done_at': doneAt?.millisecondsSinceEpoch,
        'position': position,
        'remind_at': remindAt?.millisecondsSinceEpoch,
        'remind_every': remindEvery,
        'remind_until': remindUntil,
        'start_day': startDay,
        'description': description,
        'link': link,
      };
}

/// What a habit grows as in the garden. The database keeps the index: only add at the end.
/// The same three are in Kotlin GardenArt.
enum PlantForm { flower, tree, pineapple }

/// The hour the drawn skies show: the clock's, or always day or always night.
enum SkyTime {
  clock(null),
  day(10.5),
  night(22);

  const SkyTime(this.hour);

  /// 0 to 24, null for the clock's.
  final double? hour;
}

/// What the lower half of Today is drawn as: under the lake, a wood with lanterns, or northern lights.
enum HomeLook { lake, wood, lights }

/// What the Tasks page is drawn as.
enum TasksLook { boats, train, washing }

/// What the Tonight page is drawn as: the sky over the village, or an old gold star chart.
enum TonightLook { village, chart }

/// What the Last time page is drawn as.
enum LastLook { jars, glasses }

/// What the Letters page is drawn as: bottles at sea, or the village post office.
enum LettersLook { sea, post }

class Habit {
  const Habit({
    required this.id,
    required this.name,
    required this.icon,
    required this.reminderTime,
    required this.isActive,
    required this.position,
    this.target = 1,
    this.remindEvery = 0,
    this.remindUntil,
    this.createdAt,
    this.days = everyDay,
    this.pauses = const [],
    this.why,
    this.plant = PlantForm.flower,
  });

  /// All seven weekday bits set.
  static const everyDay = 127;

  factory Habit.fromRow(Map<String, Object?> r, {List<HabitPause> pauses = const []}) => Habit(
        id: r['id'] as int,
        name: r['name'] as String,
        icon: r['icon'] as String,
        reminderTime: r['reminder_time'] as String?,
        isActive: r['is_active'] == 1,
        position: r['position'] as int,
        target: ((r['target'] as int?) ?? 1).clamp(1, 99),
        remindEvery: (r['remind_every'] as int?) ?? 0,
        remindUntil: r['remind_until'] as String?,
        createdAt: r['created_at'] == null ? null : DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
        days: switch (((r['days'] as int?) ?? everyDay) & everyDay) { 0 => everyDay, final d => d },
        pauses: pauses,
        why: r['why'] as String?,
        plant: PlantForm.values.elementAtOrNull((r['plant'] as int?) ?? 0) ?? PlantForm.flower,
      );

  final int id;
  final String name;
  final String icon;

  /// "HH:mm" or null. With [remindEvery] > 0 this is where the reminder range starts.
  final String? reminderTime;
  final bool isActive;
  final int position;

  /// Times per day (1 = a plain yes/no habit, 8 = e.g. 8 glasses of water).
  final int target;

  /// Minutes between reminders, 0 = one reminder at [reminderTime].
  final int remindEvery;

  /// "HH:mm" end of the reminder range when [remindEvery] > 0.
  final String? remindUntil;
  final DateTime? createdAt;

  /// Weekdays it's due on, one bit each: Sunday = 1 ... Saturday = 64 ([LogicalDay.weekBit]).
  final int days;

  /// Its pauses, past ones included (they keep old streaks whole).
  final List<HabitPause> pauses;

  /// Why it matters, in the user's words (up to 80 characters). null = not given.
  final String? why;

  /// How it looks in the garden.
  final PlantForm plant;

  /// Due on the day [key]: one of its weekdays and not paused. On other days it rests:
  /// hidden from Today, the widget and reminders, and it doesn't break the streak.
  bool dueOn(String key) => (days & LogicalDay.weekBit(key)) != 0 && pausedOn(key) == null;

  /// The pause covering [key], if any.
  HabitPause? pausedOn(String key) {
    for (final p in pauses) {
      if (p.covers(key)) return p;
    }
    return null;
  }

  /// The pause that is on now or still to come (at most one): the one that can be edited.
  HabitPause? openPause(String today) {
    for (final p in pauses) {
      if (p.to == null || p.to!.compareTo(today) >= 0) return p;
    }
    return null;
  }

  bool get multi => target > 1;
  bool get interval => reminderTime != null && remindEvery > 0 && remindUntil != null;
}

/// Days [from] to [to] (logical day keys, both included) when a habit rests. [to] null = until
/// resumed. Same rule as Kotlin Store.PAUSED_ON.
class HabitPause {
  const HabitPause({required this.id, required this.from, this.to});

  factory HabitPause.fromRow(Map<String, Object?> r) =>
      HabitPause(id: r['id'] as int, from: r['from_day'] as String, to: r['to_day'] as String?);

  final int id;
  final String from;
  final String? to;

  bool covers(String key) => from.compareTo(key) <= 0 && (to == null || key.compareTo(to!) <= 0);
}

class HabitStatus {
  const HabitStatus({
    required this.habit,
    required this.doneToday,
    required this.streak,
    required this.last7,
    this.dueToday = true,
    this.due7 = const [true, true, true, true, true, true, true],
    this.count = 0,
    this.bestStreak = 0,
    this.doneLast30 = 0,
    this.daysLast30 = 1,
    this.totalDone = 0,
    this.doneDays = const {},
    this.weekDone = 0,
    this.weekDue = 0,
    this.weekLeft = 0,
  });

  final Habit habit;
  final bool doneToday;
  final int streak;

  /// Oldest first, today last.
  final List<bool> last7;

  /// False on a rest day (not one of the habit's days).
  final bool dueToday;

  /// Same days as [last7]: due that day or resting.
  final List<bool> due7;

  /// Times done today (for habits done several times a day).
  final int count;

  /// Longest run of done days (within the last 400 days).
  final int bestStreak;

  /// Done days in the last 30 days, out of [daysLast30]: the days it was due or done
  /// (fewer when the habit is newer or rests on some days).
  final int doneLast30;
  final int daysLast30;

  /// All done days ever.
  final int totalDone;

  /// Day keys done (last 400 days), for the calendar.
  final Set<String> doneDays;

  /// This week, Monday to Sunday: due days done, due days in all, and due days from today on
  /// still to do. Rest and paused days don't count.
  final int weekDone;
  final int weekDue;
  final int weekLeft;

  int get rate30 => daysLast30 <= 0 ? 0 : (doneLast30 * 100 / daysLast30).round();
}

/// An alert waiting to ring: once at [at], for a task ([taskId]), a habit ([habitId]) or free text.
/// [title] is that task's title, habit's name or the text.
/// The picture an alert rings with. The database keeps the index: only add at the end.
/// The same four are in Kotlin AlertLook, which draws them.
enum AlertLook { lighthouse, rooster, owl, lanterns }

class Alert {
  const Alert({required this.id, required this.at, required this.title, this.taskId, this.habitId});

  final int id;
  final DateTime at;
  final String title;
  final int? taskId;
  final int? habitId;
}

class ReelDay {
  const ReelDay({
    required this.date,
    required this.instagram,
    required this.youtube,
    required this.seconds,
  });

  const ReelDay.empty(this.date)
      : instagram = 0,
        youtube = 0,
        seconds = 0;

  final String date;
  final int instagram;
  final int youtube;
  final int seconds;

  int get total => instagram + youtube;
}

class AppUsageEntry {
  const AppUsageEntry({required this.package, required this.label, required this.seconds});

  final String package;
  final String label;
  final int seconds;
}

enum BubbleSize { small, medium, large }

enum LimitAction { block, pause30 }

/// Immutable snapshot of the settings table.
class AppSettings {
  const AppSettings(this._raw);

  final Map<String, String> _raw;

  /// A copy with [values] applied (used for instant UI updates before the DB write lands).
  AppSettings merge(Map<String, String> values) => AppSettings({..._raw, ...values});

  String _s(String k, String d) => _raw[k] ?? d;
  bool _b(String k, bool d) => _raw.containsKey(k) ? _raw[k] == '1' : d;
  int _i(String k, int d) => int.tryParse(_raw[k] ?? '') ?? d;

  List<String> _list(String k) {
    try {
      final v = jsonDecode(_raw[k] ?? '[]');
      return v is List ? v.whereType<String>().where((s) => s.trim().isNotEmpty).toList() : [];
    } on FormatException {
      return [];
    }
  }

  bool get monitorOn => _b(SettingsKeys.monitorOn, true);
  bool get bubbleOn => _b(SettingsKeys.bubbleOn, true);
  BubbleSize get bubbleSize => switch (_s(SettingsKeys.bubbleSize, 'medium')) {
        'small' => BubbleSize.small,
        'large' => BubbleSize.large,
        _ => BubbleSize.medium,
      };
  int get intervalInstagram => _i(SettingsKeys.intervalInstagram, 10).clamp(1, 100);
  int get intervalYoutube => _i(SettingsKeys.intervalYoutube, 10).clamp(1, 100);
  int get pauseSeconds => _i(SettingsKeys.pauseSeconds, 5).clamp(3, 15);
  bool get limitOn => _b(SettingsKeys.limitOn, true);
  int get limitReels => _i(SettingsKeys.limitReels, 100).clamp(20, 500);
  LimitAction get limitAction =>
      _s(SettingsKeys.limitAction, 'block') == 'pause30' ? LimitAction.pause30 : LimitAction.block;
  int get dayResetHour => _i(SettingsKeys.dayResetHour, 4).clamp(0, 23);

  /// A changed "day starts at" hour waiting until it no longer changes which day it is, or null.
  int? get pendingResetHour {
    final v = int.tryParse(_raw[SettingsKeys.dayResetNext] ?? '');
    return v?.clamp(0, 23);
  }
  List<String> get messages => _list(SettingsKeys.messages);
  bool get interruptOn => _b(SettingsKeys.interruptOn, false);
  bool get focusOn => _b(SettingsKeys.focusOn, false);
  String get focusStart => _s(SettingsKeys.focusStart, '09:00');
  String get focusEnd => _s(SettingsKeys.focusEnd, '17:00');
  List<String> get focusApps => _list(SettingsKeys.focusApps);

  /// Focus timer: last length used, short break, breaks and sessions start by themselves, and
  /// Instagram, YouTube and [focusApps] closed while it runs (off by default).
  int get timerMinutes => _i(SettingsKeys.timerMinutes, 25).clamp(5, 120);
  int get timerBreak => _i(SettingsKeys.timerBreak, 5).clamp(5, 15);
  bool get timerAuto => _b(SettingsKeys.timerAuto, false);
  bool get timerBlock => _b(SettingsKeys.timerBlock, false);

  /// Reels a finished focus session adds to today's limit (0 = off).
  int get earnReels => _i(SettingsKeys.earnReels, 0).clamp(0, 20);

  /// Today's limit with the reels earned by focusing ("yyyy-MM-dd:20"). Same as Store.limit in Kotlin.
  int get limitToday {
    final p = _s(SettingsKeys.limitBonus, '').split(':');
    final earned = p.length == 2 && p[0] == LogicalDay.keyFor(DateTime.now(), dayResetHour);
    return limitReels + (earned ? int.tryParse(p[1]) ?? 0 : 0);
  }

  bool get statusNotifOn => _b(SettingsKeys.statusNotifOn, true);
  bool get morningOn => _b(SettingsKeys.morningOn, true);
  String get morningTime => _s(SettingsKeys.morningTime, '08:00');
  bool get eveningOn => _b(SettingsKeys.eveningOn, true);
  String get eveningTime => _s(SettingsKeys.eveningTime, '21:00');
  bool get weeklyOn => _b(SettingsKeys.weeklyOn, true);
  String get theme => _s(SettingsKeys.theme, 'dark');

  /// Notification cards with the app's colours, ring and buttons; off = plain text notifications.
  bool get designedNotifs => _b(SettingsKeys.designedNotifs, true);

  /// Bursts, milestone cards and the day-complete moment (tick animations stay small either way).
  bool get celebrations => _b(SettingsKeys.celebrationsOn, true);

  /// Sounds in the Play tab's games. The phone's silent mode mutes them either way.
  bool get gameSounds => _b(SettingsKeys.gameSounds, true);

  /// The last day "all habits done" was celebrated.
  String get celebratedDay => _s(SettingsKeys.celebratedDay, '');

  /// Milestones already shown ("habitId:s21", "habitId:l100"); null before the first check.
  Set<String>? get celebratedMilestones {
    final v = _raw[SettingsKeys.celebratedMilestones];
    return v == null ? null : {...v.split(',').where((e) => e.isNotEmpty)};
  }

  /// The picture on top of Today: 0 the village on its meadow, 1 the village by a lake, 2 out on the lake.
  int get todayView => _i(SettingsKeys.todayView, 0).clamp(0, 2);

  SkyTime get skyTime => SkyTime.values.asNameMap()[_s(SettingsKeys.skyTime, '')] ?? SkyTime.clock;

  HomeLook get homeLook => HomeLook.values.asNameMap()[_s(SettingsKeys.homeLook, '')] ?? HomeLook.lake;

  TasksLook get tasksLook => TasksLook.values.asNameMap()[_s(SettingsKeys.tasksLook, '')] ?? TasksLook.boats;

  TonightLook get tonightLook => TonightLook.values.asNameMap()[_s(SettingsKeys.tonightLook, '')] ?? TonightLook.village;

  /// A name in cities.dart, or empty.
  String get skyCity => _s(SettingsKeys.skyCity, '');

  /// The phone's own place, or empty.
  String get skyHere => _s(SettingsKeys.skyHere, '');
  bool get skyAsked => _b(SettingsKeys.skyAsked, false);

  /// Epoch millis of the Tonight page's reminder, 0 for none (it may be over).
  int get skyRemindAt => _i(SettingsKeys.skyRemindAt, 0);

  /// What was seen in the real sky, as it is stored; see [readSeen].
  String get skySeen => _s(SettingsKeys.skySeen, '');

  LastLook get lastLook => LastLook.values.asNameMap()[_s(SettingsKeys.lastLook, '')] ?? LastLook.jars;

  LettersLook get lettersLook => LettersLook.values.asNameMap()[_s(SettingsKeys.lettersLook, '')] ?? LettersLook.sea;

  /// A letter begun but not sealed yet.
  String get letterDraft => _s(SettingsKeys.letterDraft, '');

  bool get tipWhySeen => _b(SettingsKeys.tipWhySeen, false);

  /// The focus habit's id, or null.
  int? get focusHabit => int.tryParse(_raw[SettingsKeys.focusHabit] ?? '');
  String get freshStartSeen => _s(SettingsKeys.freshStartSeen, '');
  List<String> get extraReelIds => _list(SettingsKeys.extraReelIds);

  /// Limit used for colours and the score even when the hard limit is off.
  int get softLimit => limitOn ? limitToday : 100;
}
