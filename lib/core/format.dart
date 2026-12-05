/// Short human durations: "42 min", "3 h 12 min", "0 min".
String formatDuration(int seconds) {
  final minutes = seconds ~/ 60;
  if (minutes < 60) return '$minutes min';
  final h = minutes ~/ 60;
  final m = minutes % 60;
  return m == 0 ? '$h h' : '$h h $m min';
}

/// "4 AM", "noon", "midnight", "9 PM".
String formatHour(int h) {
  if (h == 0) return 'midnight';
  if (h == 12) return 'noon';
  return h < 12 ? '$h AM' : '${h - 12} PM';
}

/// "HH:mm" -> "8:00 AM". [short]: "8 AM" on the hour.
String formatClock(String hhmm, {bool short = false}) {
  final p = hhmm.split(':');
  final h = int.tryParse(p.first) ?? 0;
  final m = p.length > 1 ? (int.tryParse(p[1]) ?? 0) : 0;
  final hour12 = h % 12 == 0 ? 12 : h % 12;
  final mm = short && m == 0 ? '' : ':${m.toString().padLeft(2, '0')}';
  return '$hour12$mm ${h < 12 ? 'AM' : 'PM'}';
}

/// The clock of [t]: "6:30 PM".
String formatTime(DateTime t) => formatClock('${t.hour}:${twoDigits(t.minute)}');

/// Repeat reminder: "Every 30 min · 9 AM–9 PM", "Every 1 h 30 min · 9:30 AM–6 PM".
String formatEvery(int minutes, String from, String until) =>
    'Every ${formatDuration(minutes * 60)} · ${formatClock(from, short: true)}–${formatClock(until, short: true)}';

/// Days from day key [from] to [to] ("yyyy-MM-dd"). UTC, so a daylight-saving day still counts as one.
int daysBetween(String from, String to) {
  final a = DateTime.parse(from);
  final b = DateTime.parse(to);
  return DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}

/// How long a task has been on the list: "Added today", "Added yesterday", "Open 3 days".
String formatTaskAge(int days) => switch (days) {
      <= 0 => 'Added today',
      1 => 'Added yesterday',
      _ => 'Open $days days',
    };

String twoDigits(int v) => v.toString().padLeft(2, '0');

/// Task reminder: "Daily 6:30 PM", "Today 6:30 PM", "Tomorrow 9:00 AM", "12 Nov, 9:00 AM".
String formatReminder(DateTime at, {required bool daily, DateTime? now}) {
  final clock = formatTime(at);
  if (daily) return 'Daily $clock';
  final n = now ?? DateTime.now();
  // UTC dates: a 23-hour daylight-saving day would otherwise count as 0 days.
  final days = DateTime.utc(at.year, at.month, at.day).difference(DateTime.utc(n.year, n.month, n.day)).inDays;
  if (days == 0) return 'Today $clock';
  if (days == 1) return 'Tomorrow $clock';
  final date = '${at.day} ${monthShort[at.month - 1]}${at.year == n.year ? '' : ' ${at.year}'}';
  return '$date, $clock';
}

const weekdayShort = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const weekdayLong = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

/// Habit days (bit 0 = Sunday ... bit 6 = Saturday): "Every day", "Weekdays", "Weekends",
/// or the days, Sunday first, e.g. "Mon, Wed, Fri".
String formatWeekdays(int days) => switch (days & 127) {
      127 => 'Every day',
      62 => 'Weekdays',
      65 => 'Weekends',
      final d => [for (var i = 0; i < 7; i++) if ((d & (1 << i)) != 0) weekdayShort[(i + 6) % 7]].join(', '),
    };

const monthLong = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

const monthShort = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// "Today", "Yesterday", "Tomorrow", "Tue 21 Oct" (year added when not this year).
/// [inline]: "today", "yesterday", "tomorrow", for the middle of a sentence.
String formatDayKey(String key, String today, {bool inline = false}) {
  final d = DateTime.parse(key);
  final t = DateTime.parse(today);
  final diff = daysBetween(key, today);
  if (diff == 0) return inline ? 'today' : 'Today';
  if (diff == 1) return inline ? 'yesterday' : 'Yesterday';
  if (diff == -1) return inline ? 'tomorrow' : 'Tomorrow';
  final base = '${weekdayShort[d.weekday - 1]} ${d.day} ${monthShort[d.month - 1]}';
  return d.year == t.year ? base : '$base ${d.year}';
}

/// Days [from] to [to], both included: "12–18 Dec", "28 Nov–4 Dec", "28 Dec 2026–3 Jan 2027".
String formatDayRange(String from, String to) {
  final a = DateTime.parse(from);
  final b = DateTime.parse(to);
  if (a.year != b.year) return '${formatShortDate(from, withYear: true)}–${formatShortDate(to, withYear: true)}';
  if (a.month != b.month) return '${formatShortDate(from)}–${formatShortDate(to)}';
  return a.day == b.day ? formatShortDate(to) : '${a.day}–${formatShortDate(to)}';
}

/// "21 Oct" or "21 Oct 2025".
String formatShortDate(String key, {bool withYear = false}) {
  final d = DateTime.parse(key);
  return withYear ? '${d.day} ${monthShort[d.month - 1]} ${d.year}' : '${d.day} ${monthShort[d.month - 1]}';
}
