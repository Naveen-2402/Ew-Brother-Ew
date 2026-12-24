package com.ewbrother.app.notify

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import com.ewbrother.app.data.Keys
import com.ewbrother.app.data.LogicalDay
import com.ewbrother.app.data.Store
import java.util.Calendar

/**
 * Schedules the next morning / evening / weekly / new-day / per-habit / per-task alarm.
 * Exact alarms (setExactAndAllowWhileIdle) so reminders come on time even in Doze: allowed by
 * USE_EXACT_ALARM on Android 13+ and SCHEDULE_EXACT_ALARM on 12. If the system still says no,
 * falls back to inexact setAndAllowWhileIdle (may come late, never lost).
 * Every alarm reschedules everything after it fires, so interval reminders walk forward slot by
 * slot. Also rescheduled on boot, app update, clock/time zone change and every app open.
 */
object AlarmScheduler {
    const val KIND_MORNING = "morning"
    const val KIND_EVENING = "evening"
    const val KIND_WEEKLY = "weekly"
    const val KIND_HABIT = "habit"
    const val KIND_TASK = "task"
    const val KIND_DAY = "day"
    const val KIND_ALERT = "alert"
    const val KIND_TIMER = "timer"
    const val KIND_SKY = "sky"
    const val KIND_PAGES = "pages"

    private const val REQ_MORNING = 10
    private const val REQ_EVENING = 11
    private const val REQ_WEEKLY = 12
    private const val REQ_DAY = 13
    private const val REQ_TIMER = 14
    private const val REQ_SKY = 15
    private const val REQ_PAGES = 16
    private const val REQ_HABIT_BASE = 2000
    private const val REQ_ALERT_BASE = 600_000
    private const val REQ_TASK_BASE = 1_000_000
    private const val DAY_MS = 24 * 60 * 60 * 1000L

    fun scheduleAll(ctx: Context) {
        val store = Store(ctx)
        val s = store.settings()
        val now = System.currentTimeMillis()

        set(ctx, REQ_MORNING, KIND_MORNING, 0, if (s[Keys.MORNING_ON] == "1") nextDaily(s[Keys.MORNING_TIME], now) else null)
        set(ctx, REQ_EVENING, KIND_EVENING, 0, if (s[Keys.EVENING_ON] == "1") nextDaily(s[Keys.EVENING_TIME], now) else null)
        set(ctx, REQ_WEEKLY, KIND_WEEKLY, 0, if (s[Keys.WEEKLY_ON] == "1") nextSunday(now) else null)
        // New day: redraw the widget at "day starts at" (and at a pending new hour, if any).
        val dayHours = listOfNotNull(s[Keys.DAY_RESET_HOUR], s[Keys.DAY_RESET_NEXT]?.takeIf { it.isNotEmpty() })
        set(ctx, REQ_DAY, KIND_DAY, 0, dayHours.minOf { nextDaily("$it:00", now) })

        // The Tonight page: once.
        set(ctx, REQ_SKY, KIND_SKY, 0, s[Keys.SKY_REMIND_AT]?.toLongOrNull()?.takeIf { it > now })

        // The Last time and Letters pages: the next morning with news. One missed while the phone
        // was off has passed, so it goes off at once.
        val news = store.nextPageDay(s[Keys.PAGES_TOLD] ?: "")
        set(ctx, REQ_PAGES, KIND_PAGES, 0, news?.let { morningOf(it, s[Keys.MORNING_TIME], store.resetHour()) })

        // Habits: cancel what we scheduled last time, then schedule the current ones.
        Store.jsonList(s[Keys.ALARM_HABIT_IDS]).mapNotNull { it.toLongOrNull() }.forEach { id ->
            set(ctx, REQ_HABIT_BASE + id.toInt(), KIND_HABIT, id, null)
        }
        val habits = ArrayList<String>()
        store.habitsToday(store.today()).forEach { h ->
            val start = h.reminder ?: return@forEach
            set(ctx, REQ_HABIT_BASE + h.id.toInt(), KIND_HABIT, h.id, nextSlot(start, h.until, h.every, now))
            habits.add(h.id.toString())
        }
        store.set(Keys.ALARM_HABIT_IDS, Store.toJson(habits))

        // Tasks: same pattern.
        Store.jsonList(s[Keys.ALARM_TASK_IDS]).mapNotNull { it.toLongOrNull() }.forEach { id ->
            set(ctx, REQ_TASK_BASE + id.toInt(), KIND_TASK, id, null)
        }
        val tasks = ArrayList<String>()
        val resetHour = store.resetHour()
        store.taskReminders().forEach { t ->
            // Scheduled for later: nothing before its day starts.
            val from = t.startDay?.let { maxOf(now, LogicalDay.startOf(it, resetHour)) } ?: now
            val at = taskNext(t, from) ?: return@forEach
            set(ctx, REQ_TASK_BASE + t.id.toInt(), KIND_TASK, t.id, at)
            tasks.add(t.id.toString())
        }
        store.set(Keys.ALARM_TASK_IDS, Store.toJson(tasks))

        // Alerts: same pattern, as alarm clocks. One missed while the phone was off or the app was
        // force-stopped, or cut off mid-ring without an answer, rings at once (its time has passed);
        // one that rang over a day ago and was never answered is dropped.
        Store.jsonList(s[Keys.ALARM_ALERT_IDS]).mapNotNull { it.toLongOrNull() }.forEach { id ->
            set(ctx, REQ_ALERT_BASE + id.toInt(), KIND_ALERT, id, null)
        }
        store.deleteStaleAlerts(now - DAY_MS)
        store.rearmAlerts(AlertService.ringing.toList())
        val alerts = ArrayList<String>()
        store.pendingAlerts().forEach { (id, at) ->
            set(ctx, REQ_ALERT_BASE + id.toInt(), KIND_ALERT, id, at, clock = true)
            alerts.add(id.toString())
        }
        store.set(Keys.ALARM_ALERT_IDS, Store.toJson(alerts))

        scheduleTimer(ctx, store)
    }

    /**
     * The end of the running focus session or break, as an alarm clock: a plain exact alarm may be
     * held back up to 9 minutes in Doze, which a 5-minute break can't afford. One whose end has
     * passed goes off at once.
     */
    fun scheduleTimer(ctx: Context, store: Store) =
        set(ctx, REQ_TIMER, KIND_TIMER, 0, store.timer()?.end, clock = true)

    /**
     * Repeat reminder (every > 0, until set): every [Store.TaskReminder.every] minutes from the
     * reminder's time of day until [Store.TaskReminder.until], every day until the task is done
     * (done one-off tasks aren't loaded; postTask skips done ones). Repeat-daily without it: once
     * a day at that time. Otherwise once, if still ahead.
     */
    fun taskNext(t: Store.TaskReminder, now: Long): Long? {
        if (t.repeatDaily || (t.every > 0 && t.until != null)) {
            val c = Calendar.getInstance()
            c.timeInMillis = t.at
            return nextSlot("${c.get(Calendar.HOUR_OF_DAY)}:${c.get(Calendar.MINUTE)}", t.until, t.every, now)
        }
        return if (!t.done && t.at > now + 1000) t.at else null
    }

    /** [clock]: an alarm clock (Alerts): exact even in deep Doze, shown as the next alarm. */
    private fun set(ctx: Context, request: Int, kind: String, id: Long, at: Long?, clock: Boolean = false) {
        val am = ctx.getSystemService(AlarmManager::class.java)!!
        val intent = Intent(ctx, ActionReceiver::class.java)
            .setAction(ActionReceiver.ACTION_ALARM)
            .putExtra(ActionReceiver.EXTRA_KIND, kind)
            .putExtra(ActionReceiver.EXTRA_ID, id)
        val pi = PendingIntent.getBroadcast(
            ctx, request, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        if (at == null) {
            am.cancel(pi)
            pi.cancel()
        } else if (Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms()) {
            if (clock) {
                am.setAlarmClock(AlarmManager.AlarmClockInfo(at, Notifier.openApp(ctx)), pi)
            } else {
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
            }
        } else {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
        }
    }

    /** The morning summary's time on [day], but not before that day has started. */
    private fun morningOf(day: String, hhmm: String?, resetHour: Int): Long {
        val (h, m) = parse(hhmm)
        return maxOf(LogicalDay.startOf(day, resetHour), LogicalDay.startOf(day, h) + m * 60_000L)
    }

    /** Next time today/tomorrow at "HH:mm". */
    fun nextDaily(hhmm: String?, now: Long): Long {
        val (h, m) = parse(hhmm)
        val c = Calendar.getInstance()
        c.timeInMillis = now
        c.set(Calendar.HOUR_OF_DAY, h)
        c.set(Calendar.MINUTE, m)
        c.set(Calendar.SECOND, 0)
        c.set(Calendar.MILLISECOND, 0)
        if (c.timeInMillis <= now + 1000) c.add(Calendar.DAY_OF_MONTH, 1)
        return c.timeInMillis
    }

    /**
     * Next reminder slot. [every] = 0 (or no [until]): once a day at [start].
     * Otherwise every [every] minutes from [start] to [until] (inclusive), today or tomorrow.
     */
    fun nextSlot(start: String, until: String?, every: Int, now: Long): Long {
        val slots = slotMinutes(start, until, every) ?: return nextDaily(start, now)
        for (dayOffset in 0..1) {
            for (min in slots) {
                val c = Calendar.getInstance()
                c.timeInMillis = now
                c.add(Calendar.DAY_OF_MONTH, dayOffset)
                c.set(Calendar.HOUR_OF_DAY, min / 60)
                c.set(Calendar.MINUTE, min % 60)
                c.set(Calendar.SECOND, 0)
                c.set(Calendar.MILLISECOND, 0)
                if (c.timeInMillis > now + 1000) return c.timeInMillis
            }
        }
        return nextDaily(start, now)
    }

    /** Minutes after midnight of each interval reminder, or null for a single daily reminder. */
    fun slotMinutes(start: String, until: String?, every: Int): List<Int>? {
        if (every <= 0 || until == null) return null
        val (sh, sm) = parse(start)
        val (eh, em) = parse(until)
        val from = sh * 60 + sm
        val to = eh * 60 + em
        if (to <= from) return null
        return (from..to step every.coerceAtLeast(15)).toList()
    }

    private fun nextSunday(now: Long): Long {
        val c = Calendar.getInstance()
        c.timeInMillis = now
        c.set(Calendar.HOUR_OF_DAY, 19)
        c.set(Calendar.MINUTE, 0)
        c.set(Calendar.SECOND, 0)
        c.set(Calendar.MILLISECOND, 0)
        while (c.get(Calendar.DAY_OF_WEEK) != Calendar.SUNDAY || c.timeInMillis <= now + 1000) {
            c.add(Calendar.DAY_OF_MONTH, 1)
        }
        return c.timeInMillis
    }

    fun parse(hhmm: String?): Pair<Int, Int> {
        val parts = (hhmm ?: "").split(":")
        val h = parts.getOrNull(0)?.toIntOrNull()?.coerceIn(0, 23) ?: 8
        val m = parts.getOrNull(1)?.toIntOrNull()?.coerceIn(0, 59) ?: 0
        return h to m
    }
}
