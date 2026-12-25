package com.ewbrother.app.data

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.util.Log
import com.ewbrother.app.MainActivity
import com.ewbrother.app.service.EwAccessibilityService
import org.json.JSONArray
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * All native reads/writes. Queries are tiny (a few rows), so callers on the main thread
 * only use the cheap reads; writes from the accessibility service go through [runIo].
 */
class Store(context: Context) {
    private val appContext = context.applicationContext
    private val db: SQLiteDatabase get() = EwDatabase.get(appContext).writableDatabase

    // ---------- settings ----------

    fun settings(): MutableMap<String, String> {
        val out = HashMap<String, String>(Keys.DEFAULTS)
        db.rawQuery("SELECT key, value FROM settings", null).use { c ->
            while (c.moveToNext()) out[c.getString(0)] = c.getString(1)
        }
        return out
    }

    fun get(key: String): String =
        db.rawQuery("SELECT value FROM settings WHERE key = ?", arrayOf(key)).use { c ->
            if (c.moveToFirst()) c.getString(0) else Keys.DEFAULTS[key] ?: ""
        }

    fun set(key: String, value: String) {
        db.execSQL("INSERT OR REPLACE INTO settings(key, value) VALUES (?, ?)", arrayOf(key, value))
    }

    fun resetHour(): Int = get(Keys.DAY_RESET_HOUR).toIntOrNull() ?: 4

    fun today(now: Long = System.currentTimeMillis()): String {
        applyPendingResetHour(now)
        return LogicalDay.keyFor(now, resetHour())
    }

    /**
     * A new "day starts at" hour is stored as pending and applied at the first moment it doesn't
     * change which day it is (same day key under both hours). So it can never reset today early
     * or bring yesterday back; at most today ends at the new hour. Same rule as
     * AppController._applyPendingResetHour in Dart. Returns true when applied now.
     */
    fun applyPendingResetHour(now: Long = System.currentTimeMillis()): Boolean {
        val next = get(Keys.DAY_RESET_NEXT).toIntOrNull()?.coerceIn(0, 23) ?: return false
        if (LogicalDay.keyFor(now, resetHour()) != LogicalDay.keyFor(now, next)) return false
        db.beginTransaction()
        try {
            set(Keys.DAY_RESET_HOUR, next.toString())
            set(Keys.DAY_RESET_NEXT, "")
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
        // Wherever it was applied (widget, notification, counter): the app and the counter follow.
        MainActivity.notifyFlutter("settingsChanged")
        EwAccessibilityService.reloadFromAnyThread()
        return true
    }

    // ---------- reels ----------

    /** app -> [reel_count, reel_seconds] for one day. */
    fun dailyCounts(day: String): Map<String, IntArray> {
        val out = HashMap<String, IntArray>()
        db.rawQuery(
            "SELECT app, reel_count, reel_seconds FROM daily_stats WHERE date = ?",
            arrayOf(day),
        ).use { c ->
            while (c.moveToNext()) out[c.getString(0)] = intArrayOf(c.getInt(1), c.getInt(2))
        }
        return out
    }

    private fun ensureDailyRow(day: String, app: String) {
        // INSERT OR IGNORE + UPDATE instead of UPSERT: UPSERT needs SQLite 3.24 (Android 11+).
        db.execSQL("INSERT OR IGNORE INTO daily_stats(date, app) VALUES (?, ?)", arrayOf(day, app))
    }

    fun recordReels(app: String, count: Int, now: Long, day: String, addSeconds: Int) {
        val d = db
        d.beginTransaction()
        try {
            repeat(count) {
                val cv = ContentValues()
                cv.put("app", app)
                cv.put("timestamp", now)
                cv.put("date", day)
                d.insert("reel_events", null, cv)
            }
            ensureDailyRow(day, app)
            d.execSQL(
                "UPDATE daily_stats SET reel_count = reel_count + ?, reel_seconds = reel_seconds + ? " +
                    "WHERE date = ? AND app = ?",
                arrayOf<Any>(count, addSeconds, day, app),
            )
            d.setTransactionSuccessful()
        } finally {
            d.endTransaction()
        }
    }

    fun addReelSeconds(app: String, day: String, seconds: Int) {
        if (seconds <= 0) return
        ensureDailyRow(day, app)
        db.execSQL(
            "UPDATE daily_stats SET reel_seconds = reel_seconds + ? WHERE date = ? AND app = ?",
            arrayOf<Any>(seconds, day, app),
        )
    }

    /** Keep raw reel_events for 90 days; daily_stats is kept forever. Runs at most once a day. */
    fun pruneIfNeeded(today: String) {
        if (get(Keys.LAST_PRUNE_DAY) == today) return
        db.execSQL("DELETE FROM reel_events WHERE date < ?", arrayOf(LogicalDay.minusDays(today, 90)))
        set(Keys.LAST_PRUNE_DAY, today)
    }

    fun reelsBetween(fromDay: String, toDay: String): Int =
        db.rawQuery(
            "SELECT COALESCE(SUM(reel_count), 0) FROM daily_stats WHERE date >= ? AND date <= ?",
            arrayOf(fromDay, toDay),
        ).use { c -> if (c.moveToFirst()) c.getInt(0) else 0 }

    // ---------- tasks ----------

    data class TaskItem(val id: Long, val title: String)

    /** Repeat-daily tasks done before today's start become undone again. */
    fun rolloverTasks(dayStart: Long) {
        db.execSQL(
            "UPDATE tasks SET is_done = 0, done_at = NULL " +
                "WHERE repeat_daily = 1 AND is_done = 1 AND done_at < ?",
            arrayOf<Any>(dayStart),
        )
    }

    /** Undone tasks whose day has come (not scheduled for later), starred (top 3) first, then in list order. */
    fun openTasks(limit: Int): List<TaskItem> {
        val out = ArrayList<TaskItem>()
        db.rawQuery(
            "SELECT id, title FROM tasks WHERE is_done = 0 AND $STARTED " +
                "ORDER BY is_top3 DESC, position ASC, id ASC LIMIT ?",
            arrayOf(today(), limit.toString()),
        ).use { c ->
            while (c.moveToNext()) out.add(TaskItem(c.getLong(0), c.getString(1)))
        }
        return out
    }

    fun topTask(): String? = openTasks(1).firstOrNull()?.title

    data class WidgetTask(val id: Long, val title: String, val starred: Boolean, val done: Boolean)

    /**
     * For the home screen widget: open tasks in the same order as [openTasks], then tasks finished
     * since [dayStart] (shown crossed out, so a tick on the widget visibly lands).
     * Tasks scheduled after [today] are left out.
     */
    fun widgetTasks(limit: Int, today: String, dayStart: Long): List<WidgetTask> {
        val out = ArrayList<WidgetTask>()
        db.rawQuery(
            "SELECT id, title, is_top3, is_done FROM tasks WHERE (is_done = 0 OR done_at >= ?) AND $STARTED " +
                "ORDER BY is_done ASC, done_at DESC, is_top3 DESC, position ASC, id ASC LIMIT ?",
            arrayOf(dayStart.toString(), today, limit.toString()),
        ).use { c ->
            while (c.moveToNext()) {
                out.add(WidgetTask(c.getLong(0), c.getString(1), c.getInt(2) == 1, c.getInt(3) == 1))
            }
        }
        return out
    }

    fun tasksLeft(today: String): Int =
        db.rawQuery("SELECT COUNT(*) FROM tasks WHERE is_done = 0 AND $STARTED", arrayOf(today))
            .use { c -> if (c.moveToFirst()) c.getInt(0) else 0 }

    fun setTaskDone(id: Long, now: Long) {
        // Only open tasks: an old notification's "Done" must not move the finish time of a done task.
        db.execSQL("UPDATE tasks SET is_done = 1, done_at = ? WHERE id = ? AND is_done = 0", arrayOf<Any>(now, id))
    }

    /** Un-tick (widget). Same as the app's TaskRepository.setDone(false): its history row goes too. */
    fun setTaskOpen(id: Long) {
        val d = db
        d.beginTransaction()
        try {
            d.execSQL(
                "DELETE FROM task_log WHERE task_id = ? AND done_at = (SELECT done_at FROM tasks WHERE id = ? AND is_done = 1)",
                arrayOf<Any>(id, id),
            )
            d.execSQL("UPDATE tasks SET is_done = 0, done_at = NULL WHERE id = ? AND is_done = 1", arrayOf<Any>(id))
            d.setTransactionSuccessful()
        } finally {
            d.endTransaction()
        }
    }

    // ---------- habits ----------

    /**
     * [target] = times per day (1 = a plain yes/no habit), [count] = times done today.
     * Reminders: one at [reminder] when [every] is 0, otherwise every [every] minutes
     * from [reminder] to [until]. [why]: why it matters, in the user's words (or null).
     * [plant]: 0 flower, 1 tree, 2 pineapple (PlantForm in models.dart).
     */
    data class HabitItem(
        val id: Long,
        val name: String,
        val done: Boolean,
        val reminder: String?,
        val target: Int = 1,
        val count: Int = 0,
        val every: Int = 0,
        val until: String? = null,
        val why: String? = null,
        val plant: Int = 0,
    ) {
        val multi: Boolean get() = target > 1
    }

    /**
     * Habits due on [day]: a habit is left out on the weekdays it isn't set for and on paused
     * days. Today, the widget, reminders, the evening check and notification ticks all use this.
     */
    fun habitsToday(day: String): List<HabitItem> {
        val out = ArrayList<HabitItem>()
        db.rawQuery(
            "SELECT h.id, h.name, COALESCE(l.done, 0), h.reminder_time, h.target, COALESCE(l.count, 0), " +
                "h.remind_every, h.remind_until, h.why, h.plant FROM habits h " +
                "LEFT JOIN habit_logs l ON l.habit_id = h.id AND l.date = ? " +
                "WHERE h.is_active = 1 AND (h.days & ${LogicalDay.weekBit(day)}) != 0 " +
                "AND NOT EXISTS ($PAUSED_ON) " +
                "ORDER BY h.position ASC, h.id ASC",
            arrayOf(day, day, day),
        ).use { c ->
            while (c.moveToNext()) {
                out.add(
                    HabitItem(
                        id = c.getLong(0),
                        name = c.getString(1),
                        done = c.getInt(2) == 1,
                        reminder = if (c.isNull(3)) null else c.getString(3),
                        target = c.getInt(4).coerceAtLeast(1),
                        count = c.getInt(5),
                        every = c.getInt(6),
                        until = if (c.isNull(7)) null else c.getString(7),
                        why = if (c.isNull(8)) null else c.getString(8),
                        plant = c.getInt(9),
                    )
                )
            }
        }
        return out
    }

    /** Ticks a habit fully done (count = target) or clears it. */
    fun setHabitDone(id: Long, day: String, done: Boolean) {
        // Only for habits that still exist (an old notification may point to a deleted one).
        db.execSQL(
            "INSERT OR REPLACE INTO habit_logs(habit_id, date, done, count) " +
                "SELECT id, ?, ?, CASE WHEN ? = 1 THEN target ELSE 0 END FROM habits WHERE id = ? AND is_active = 1",
            arrayOf<Any>(day, if (done) 1 else 0, if (done) 1 else 0, id),
        )
    }

    /**
     * One more (or one less) for a habit done several times a day. Done as soon as the
     * count reaches the target, however the ticks were spread over the day.
     * [cap] stops at the target (widget and notifications, where a stray tap can't be undone).
     */
    fun addHabitCount(id: Long, day: String, delta: Int, cap: Boolean = false) {
        val d = db
        d.beginTransaction()
        try {
            val target = d.rawQuery("SELECT target FROM habits WHERE id = ? AND is_active = 1", arrayOf(id.toString()))
                .use { c -> if (c.moveToFirst()) c.getInt(0).coerceAtLeast(1) else null } ?: return
            val current = d.rawQuery(
                "SELECT count FROM habit_logs WHERE habit_id = ? AND date = ?",
                arrayOf(id.toString(), day),
            ).use { c -> if (c.moveToFirst()) c.getInt(0) else 0 }
            var next = (current + delta).coerceAtLeast(0)
            if (cap && delta > 0) next = minOf(next, maxOf(target, current))
            d.execSQL(
                "INSERT OR REPLACE INTO habit_logs(habit_id, date, done, count) VALUES (?, ?, ?, ?)",
                arrayOf<Any>(id, day, if (next >= target) 1 else 0, next),
            )
            d.setTransactionSuccessful()
        } finally {
            d.endTransaction()
        }
    }

    // ---------- task reminders ----------

    /**
     * [every] > 0 with [until] ("HH:mm"): reminded every [every] minutes until then.
     * [startDay]: scheduled for later, no reminder before that day (null = already showing).
     * [description], [link], [createdAt]: for the reminder card.
     */
    data class TaskReminder(
        val id: Long,
        val title: String,
        val at: Long,
        val repeatDaily: Boolean,
        val done: Boolean,
        val every: Int = 0,
        val until: String? = null,
        val startDay: String? = null,
        val description: String? = null,
        val link: String? = null,
        val createdAt: Long = 0,
    )

    private fun taskReminderAt(c: android.database.Cursor) = TaskReminder(
        c.getLong(0), c.getString(1), c.getLong(2), c.getInt(3) == 1, c.getInt(4) == 1,
        c.getInt(5), if (c.isNull(6)) null else c.getString(6), if (c.isNull(7)) null else c.getString(7),
        if (c.isNull(8)) null else c.getString(8), if (c.isNull(9)) null else c.getString(9), c.getLong(10),
    )

    /** Every task with a reminder: open ones, plus done repeat-daily ones (they come back tomorrow). */
    fun taskReminders(): List<TaskReminder> {
        val out = ArrayList<TaskReminder>()
        db.rawQuery(
            "SELECT $TASK_REMINDER_COLUMNS FROM tasks WHERE remind_at IS NOT NULL AND (is_done = 0 OR repeat_daily = 1)",
            null,
        ).use { c ->
            while (c.moveToNext()) {
                out.add(taskReminderAt(c))
            }
        }
        return out
    }

    fun taskReminder(id: Long): TaskReminder? =
        db.rawQuery(
            "SELECT $TASK_REMINDER_COLUMNS FROM tasks WHERE id = ? AND remind_at IS NOT NULL",
            arrayOf(id.toString()),
        ).use { c ->
            if (c.moveToFirst()) taskReminderAt(c) else null
        }

    /**
     * For a habit's reminder card: its last 7 days (oldest first, today last): [last7] done,
     * [due7] due (not a rest or paused day); and its [streak] by the app's rules
     * (HabitsRepository._streak): rest and paused days are skipped, today not done yet doesn't
     * break it.
     */
    class HabitProgress(val last7: BooleanArray, val due7: BooleanArray, val streak: Int)

    fun habitProgress(id: Long, today: String): HabitProgress {
        val key = id.toString()
        val days = db.rawQuery("SELECT days FROM habits WHERE id = ?", arrayOf(key))
            .use { c -> if (c.moveToFirst()) c.getInt(0) else 127 }
        val pauses = ArrayList<Pair<String, String?>>()
        db.rawQuery("SELECT from_day, to_day FROM habit_pauses WHERE habit_id = ?", arrayOf(key)).use { c ->
            while (c.moveToNext()) pauses += c.getString(0) to (if (c.isNull(1)) null else c.getString(1))
        }
        val done = HashSet<String>()
        db.rawQuery(
            "SELECT date FROM habit_logs WHERE habit_id = ? AND done = 1 AND date >= ?",
            arrayOf(key, LogicalDay.minusDays(today, 400)),
        ).use { c ->
            while (c.moveToNext()) done += c.getString(0)
        }
        fun due(d: String) = (days and LogicalDay.weekBit(d)) != 0 &&
            pauses.none { (from, to) -> from <= d && (to == null || d <= to) }
        var streak = 0
        var d = today
        for (i in 0 until 400) {
            if (d in done) streak++ else if (d != today && due(d)) break
            d = LogicalDay.minusDays(d, 1)
        }
        val week = List(7) { LogicalDay.minusDays(today, 6 - it) }
        return HabitProgress(BooleanArray(7) { week[it] in done }, BooleanArray(7) { due(week[it]) }, streak)
    }

    /** A task's link (Copy link on its reminder card), or null. */
    fun taskLink(id: Long): String? =
        db.rawQuery("SELECT link FROM tasks WHERE id = ?", arrayOf(id.toString()))
            .use { c -> if (c.moveToFirst() && !c.isNull(0)) c.getString(0) else null }

    /** Reels (both apps) per day for the 7 days ending [today], oldest first. */
    fun reelsLast7(today: String): IntArray =
        IntArray(7) { i -> dailyCounts(LogicalDay.minusDays(today, 6 - i)).values.sumOf { it[0] } }

    fun habitDoneCountBetween(fromDay: String, toDay: String): Int =
        db.rawQuery(
            "SELECT COUNT(*) FROM habit_logs WHERE done = 1 AND date >= ? AND date <= ?",
            arrayOf(fromDay, toDay),
        ).use { c -> if (c.moveToFirst()) c.getInt(0) else 0 }

    // ---------- alerts ----------

    /**
     * [title]: the task's title, the habit's name or the alert's text; null when its task or
     * habit no longer exists. [done]: that task is done, or that habit is fully done or paused
     * on the day asked for (always false for a text alert). Either way it isn't rung.
     */
    data class AlertItem(
        val id: Long, val taskId: Long?, val habitId: Long?, val title: String?, val done: Boolean,
        /** The picture it rings with: index in AlertLook. */
        val look: Int,
    ) {
        val forItem: Boolean get() = taskId != null || habitId != null
    }

    fun alert(id: Long, today: String): AlertItem? =
        db.rawQuery(
            "SELECT a.task_id, a.habit_id, COALESCE(t.title, h.name, a.text), " +
                "CASE WHEN a.task_id IS NOT NULL THEN COALESCE(t.is_done, 0) " +
                "WHEN a.habit_id IS NOT NULL THEN (COALESCE(l.done, 0) = 1 OR EXISTS ($PAUSED_ON)) ELSE 0 END, a.look " +
                "FROM alerts a LEFT JOIN tasks t ON t.id = a.task_id LEFT JOIN habits h ON h.id = a.habit_id " +
                "LEFT JOIN habit_logs l ON l.habit_id = a.habit_id AND l.date = ? WHERE a.id = ?",
            arrayOf(today, today, today, id.toString()),
        ).use { c ->
            if (!c.moveToFirst()) {
                null
            } else {
                AlertItem(
                    id = id,
                    taskId = if (c.isNull(0)) null else c.getLong(0),
                    habitId = if (c.isNull(1)) null else c.getLong(1),
                    title = if (c.isNull(2)) null else c.getString(2),
                    done = c.getInt(3) == 1,
                    look = c.getInt(4),
                )
            }
        }

    /** Alerts waiting to ring: id to ring time. */
    fun pendingAlerts(): List<Pair<Long, Long>> {
        val out = ArrayList<Pair<Long, Long>>()
        db.rawQuery("SELECT id, ring_at FROM alerts WHERE fired = 0", null).use { c ->
            while (c.moveToNext()) out.add(c.getLong(0) to c.getLong(1))
        }
        return out
    }

    fun setAlertFired(id: Long) = db.execSQL("UPDATE alerts SET fired = 1 WHERE id = ?", arrayOf<Any>(id))

    fun snoozeAlert(id: Long, at: Long) =
        db.execSQL("UPDATE alerts SET ring_at = ?, fired = 0 WHERE id = ?", arrayOf<Any>(at, id))

    fun deleteAlert(id: Long) = db.execSQL("DELETE FROM alerts WHERE id = ?", arrayOf<Any>(id))

    /** Rang before [before] and never answered (e.g. the phone was off for days while it rang). */
    fun deleteStaleAlerts(before: Long) =
        db.execSQL("DELETE FROM alerts WHERE fired = 1 AND ring_at < ?", arrayOf<Any>(before))

    /**
     * Rang, never answered and no longer ringing (the app was killed or the phone went off while
     * it rang): back to waiting, so the alarms pass rings it again at once. [ringing]: alerts
     * ringing right now, left alone.
     */
    fun rearmAlerts(ringing: Collection<Long>) {
        val except = if (ringing.isEmpty()) "" else " AND id NOT IN (${ringing.joinToString(",")})"
        db.execSQL("UPDATE alerts SET fired = 0 WHERE fired = 1$except")
    }

    // ---------- the pages Last time and Letters ----------

    /** [last]: the day it was last done, [expires]: the day it runs out. */
    data class DueThing(val name: String, val last: String?, val expires: String?)

    /** The next day after [told] on which a letter comes back or a thing wants to be reminded of. */
    fun nextPageDay(told: String): String? {
        val days = ArrayList<String>()
        db.rawQuery("SELECT MIN(opens_day) FROM letters WHERE opened_day IS NULL AND opens_day > ?", arrayOf(told)).use { c ->
            if (c.moveToFirst() && !c.isNull(0)) days.add(c.getString(0))
        }
        db.rawQuery("SELECT remind_on FROM last_things WHERE remind = 1 AND remind_on IS NOT NULL", null).use { c ->
            while (c.moveToNext()) days.addAll(c.getString(0).split(",").filter { it > told })
        }
        return days.minOrNull()
    }

    /** Things to remind of on a day after [told], up to [today]. */
    fun dueThings(told: String, today: String): List<DueThing> {
        val out = ArrayList<DueThing>()
        db.rawQuery(
            "SELECT t.name, (SELECT MAX(day) FROM last_times WHERE thing_id = t.id), t.expires, t.remind_on " +
                "FROM last_things t WHERE t.remind = 1 AND t.remind_on IS NOT NULL ORDER BY t.id",
            null,
        ).use { c ->
            while (c.moveToNext()) {
                if (c.getString(3).split(",").none { it > told && it <= today }) continue
                out.add(DueThing(c.getString(0), if (c.isNull(1)) null else c.getString(1), if (c.isNull(2)) null else c.getString(2)))
            }
        }
        return out
    }

    /** The days on which the letters were written that came back after [told], up to [today]. */
    fun lettersBack(told: String, today: String): List<String> {
        val out = ArrayList<String>()
        db.rawQuery(
            "SELECT written_day FROM letters WHERE opened_day IS NULL AND opens_day > ? AND opens_day <= ? ORDER BY opens_day",
            arrayOf(told, today),
        ).use { c -> while (c.moveToNext()) out.add(c.getString(0)) }
        return out
    }

    // ---------- focus ----------

    fun logFocusSession(start: Long, end: Long, apps: String) {
        val cv = ContentValues()
        cv.put("start_time", start)
        cv.put("end_time", end)
        cv.put("apps_blocked", apps)
        db.insert("focus_sessions", null, cv)
    }

    /** The running focus session or break. [title]: its task's (null = no task). */
    data class Timer(val id: Long, val isBreak: Boolean, val title: String?, val start: Long, val end: Long) {
        val minutes: Int get() = ((end - start) / 60_000L).toInt()
    }

    fun timer(): Timer? =
        db.rawQuery(
            "SELECT id, kind, title, started_at, ends_at FROM focus_log WHERE state = 0 ORDER BY id DESC LIMIT 1",
            null,
        ).use { c ->
            if (!c.moveToFirst()) {
                null
            } else {
                Timer(c.getLong(0), c.getInt(1) == 1, if (c.isNull(2)) null else c.getString(2), c.getLong(3), c.getLong(4))
            }
        }

    /**
     * Starts one, in place of whatever was still running (a break being skipped). Whatever comes
     * next also answers the last finished session, so the app stops showing it as just done.
     */
    fun startTimer(isBreak: Boolean, taskId: Long?, start: Long, end: Long) {
        val d = db
        d.beginTransaction()
        try {
            d.delete("focus_log", "state = 0", null)
            d.execSQL(
                "INSERT OR REPLACE INTO settings(key, value) " +
                    "SELECT ?, COALESCE(MAX(id), 0) FROM focus_log WHERE kind = 0",
                arrayOf(Keys.TIMER_SEEN),
            )
            val cv = ContentValues()
            cv.put("kind", if (isBreak) 1 else 0)
            cv.put("task_id", taskId)
            if (taskId != null) {
                d.rawQuery("SELECT title FROM tasks WHERE id = ?", arrayOf(taskId.toString())).use { c ->
                    if (c.moveToFirst()) cv.put("title", c.getString(0))
                }
            }
            cv.put("started_at", start)
            cv.put("ends_at", end)
            d.insertOrThrow("focus_log", null, cv)
            d.setTransactionSuccessful()
        } finally {
            d.endTransaction()
        }
    }

    /** false when it had already ended (so the bell and the next part happen once). */
    fun endTimer(id: Long, finished: Boolean, minutes: Int): Boolean {
        val cv = ContentValues()
        cv.put("state", if (finished) 1 else 2)
        cv.put("minutes", minutes)
        return db.update("focus_log", cv, "id = ? AND state = 0", arrayOf(id.toString())) > 0
    }

    fun dropTimer(id: Long): Boolean = db.delete("focus_log", "id = ? AND state = 0", arrayOf(id.toString())) > 0

    /** Finished sessions and all minutes focused (given-up ones too) since [from]. */
    fun focusSince(from: Long): Pair<Int, Int> =
        db.rawQuery(
            "SELECT COALESCE(SUM(state = 1), 0), COALESCE(SUM(minutes), 0) FROM focus_log " +
                "WHERE kind = 0 AND state > 0 AND started_at >= ?",
            arrayOf(from.toString()),
        ).use { c -> if (c.moveToFirst()) c.getInt(0) to c.getInt(1) else 0 to 0 }

    /** "Earn your reels": adds to today's limit for a finished session. Returns how many (0 = off). */
    fun earnReels(): Int {
        val n = get(Keys.EARN_REELS).toIntOrNull() ?: 0
        if (n <= 0 || get(Keys.LIMIT_ON) != "1") return 0
        val today = today()
        set(Keys.LIMIT_BONUS, "$today:${bonus(get(Keys.LIMIT_BONUS), today) + n}")
        return n
    }

    /** Length of the last finished session, and its task while that is still open. */
    fun lastFocus(): Pair<Int, Long?> =
        db.rawQuery(
            "SELECT f.minutes, t.id FROM focus_log f LEFT JOIN tasks t ON t.id = f.task_id AND t.is_done = 0 " +
                "WHERE f.kind = 0 AND f.state = 1 ORDER BY f.id DESC LIMIT 1",
            null,
        ).use { c ->
            if (c.moveToFirst()) c.getInt(0) to (if (c.isNull(1)) null else c.getLong(1)) else 25 to null
        }

    // ---------- backup ----------

    /** Flush WAL into the main file so a plain file copy is a complete backup. */
    /** true when everything was written into the main file (first result column 0 = not busy). */
    fun checkpoint(): Boolean =
        db.rawQuery("PRAGMA wal_checkpoint(TRUNCATE)", null).use { c -> c.moveToFirst() && c.getInt(0) == 0 }

    companion object {
        /** SQL: the task's day has come (one "?" = today's day key). Same rule as TasksRepository. */
        private const val STARTED = "(start_day IS NULL OR start_day <= ?)"

        /** Column order read by [taskReminderAt]. */
        private const val TASK_REMINDER_COLUMNS = "id, title, remind_at, repeat_daily, is_done, remind_every, " +
            "remind_until, start_day, description, link, created_at"

        /** SQL: habit `h` is paused on the day (two "?" = that day key). Same rule as Dart HabitPause.covers. */
        private const val PAUSED_ON = "SELECT 1 FROM habit_pauses p WHERE p.habit_id = h.id " +
            "AND p.from_day <= ? AND (p.to_day IS NULL OR p.to_day >= ?)"

        /** Single background thread for writes from the accessibility service. */
        private val io: ExecutorService = Executors.newSingleThreadExecutor()

        /** Run on the IO thread. Errors are logged, never thrown (an uncaught one would crash the app). */
        fun runIo(block: () -> Unit) {
            io.execute {
                try {
                    block()
                } catch (e: Exception) {
                    Log.w("EwBrother", "background task failed", e)
                }
            }
        }

        /** Run on the IO thread and wait for the result. Never call from the IO thread itself. */
        fun <T> callIo(block: () -> T): T = io.submit(java.util.concurrent.Callable { block() }).get()

        /** Today's limit: the one set, plus the reels earned by focusing on [day]. Same as Dart limitToday. */
        fun limit(settings: Map<String, String>, day: String): Int =
            (settings[Keys.LIMIT_REELS]?.toIntOrNull() ?: 100).coerceAtLeast(1) + bonus(settings[Keys.LIMIT_BONUS], day)

        private fun bonus(raw: String?, day: String): Int =
            if (raw != null && raw.startsWith("$day:")) raw.substringAfter(':').toIntOrNull() ?: 0 else 0

        fun jsonList(raw: String?): List<String> = try {
            val arr = JSONArray(raw ?: "[]")
            List(arr.length()) { arr.optString(it) }.filter { it.isNotBlank() }
        } catch (e: Exception) {
            emptyList()
        }

        fun toJson(list: Collection<String>): String {
            val arr = JSONArray()
            list.forEach { arr.put(it) }
            return arr.toString()
        }
    }
}
