package com.ewbrother.app.notify

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.drawable.Icon
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import com.ewbrother.app.MainActivity
import com.ewbrother.app.R
import com.ewbrother.app.data.Keys
import com.ewbrother.app.data.LogicalDay
import com.ewbrother.app.data.Store
import com.ewbrother.app.overlay.OverlayStyle
import com.ewbrother.app.service.EwAccessibilityService
import kotlin.math.abs
import kotlin.math.roundToInt

/** F8 notifications, F12 weekly summary and the monitor status notification. Framework APIs only. */
object Notifier {
    private const val CH_STATUS = "status"
    private const val CH_REMIND = "reminders"

    /**
     * Habit and task reminders: heads-up, with the app's click sound (channels can't change sound later).
     * v2: the old channel saved its sound as a numeric resource id, which pointed at alert_sound
     * once that file was added to res/raw. Sounds are now referenced by name ([rawSound]).
     */
    private const val CH_ALERT = "habit_task_reminders_v2"
    private val OLD_ALERT_CHANNELS = listOf("habit_task_reminders")

    /** By name, not R.raw id: ids shift when res/raw changes, and a channel keeps its URI forever. */
    fun rawSound(ctx: Context, name: String): Uri = Uri.parse("android.resource://${ctx.packageName}/raw/$name")

    /**
     * Alerts: silent channel, because [AlertService] plays the sound itself (alarm volume, looped)
     * so notification settings and the shade can't stop it. Heads-up, full screen when locked.
     */
    const val CH_ALARM = "alerts_ring"

    /** Alerts when [AlertService] can't start: the notification rings by itself (insistent). */
    private const val CH_ALARM_BACKUP = "alerts_backup"
    private val OLD_ALARM_CHANNELS = listOf("alerts", "alerts_v2")

    const val ID_STATUS = 1
    const val ID_MORNING = 2
    const val ID_EVENING = 3
    const val ID_WEEKLY = 4
    private const val ID_FOCUS = 5
    const val ID_FOCUS_DONE = 6
    private const val ID_SKY = 7
    private const val ID_LAST = 8
    private const val ID_LETTERS = 9
    const val ID_HABIT_BASE = 1000
    const val ID_TASK_BASE = 2_000_000
    const val ID_ALERT_BASE = 4_000_000

    /** [AlertService]'s own notification (alert ids start at 1, so it never meets ID_ALERT_BASE + id). */
    const val ID_ALERT_RINGING = ID_ALERT_BASE
    private const val REQ_TASK_DONE_BASE = 3_000_000
    private const val REQ_TASK_COPY_BASE = 3_500_000

    /** Activity request (Notifier.openApp uses 1, the widget 2 to 4). */
    private const val REQ_OPEN_REVIEW = 5
    private const val REQ_OPEN_FOCUS = 6
    private const val REQ_OPEN_TONIGHT = 7
    private const val REQ_OPEN_LAST = 8
    private const val REQ_OPEN_LETTERS = 9

    /** Focus timer: the silent countdown, and the end of a session or break with the bell. */
    private const val CH_FOCUS = "focus_timer"
    private const val CH_FOCUS_BELL = "focus_bell"

    fun ensureChannels(ctx: Context) {
        val nm = ctx.getSystemService(NotificationManager::class.java)!!
        nm.createNotificationChannel(
            NotificationChannel(CH_STATUS, "Monitor status", NotificationManager.IMPORTANCE_MIN).apply {
                description = "Today's reel count and the monitor on/off button"
                setShowBadge(false)
            }
        )
        nm.createNotificationChannel(
            NotificationChannel(CH_REMIND, "Tasks and habits", NotificationManager.IMPORTANCE_DEFAULT).apply {
                description = "Morning top 3, evening habits, weekly summary"
            }
        )
        OLD_ALERT_CHANNELS.forEach { nm.deleteNotificationChannel(it) }
        nm.createNotificationChannel(
            NotificationChannel(CH_ALERT, "Habit and task reminders", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "The reminders you set on a habit or a task"
                setSound(
                    rawSound(ctx, "reminder_click"),
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build(),
                )
                enableVibration(true)
            }
        )
        nm.createNotificationChannel(
            NotificationChannel(CH_FOCUS, "Focus countdown", NotificationManager.IMPORTANCE_LOW).apply {
                description = "Time left while a focus session or a break runs"
                setShowBadge(false)
            }
        )
        nm.createNotificationChannel(
            NotificationChannel(CH_FOCUS_BELL, "Focus bell", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "A soft bell when a focus session or a break ends"
                setSound(
                    rawSound(ctx, "focus_bell"),
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build(),
                )
                enableVibration(true)
            }
        )
        OLD_ALARM_CHANNELS.forEach { nm.deleteNotificationChannel(it) }
        nm.createNotificationChannel(
            NotificationChannel(CH_ALARM, "Alerts", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Alerts you set for a time. The app plays their sound at alarm volume until you answer."
                setSound(null, null)
                enableVibration(false)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
        )
        nm.createNotificationChannel(
            NotificationChannel(CH_ALARM_BACKUP, "Alerts (backup)", NotificationManager.IMPORTANCE_HIGH).apply {
                description = "Used only if an alert can't ring the normal way."
                setSound(
                    rawSound(ctx, "alert_sound"),
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build(),
                )
                enableVibration(true)
                vibrationPattern = longArrayOf(0, 600, 400, 600)
                lockscreenVisibility = Notification.VISIBILITY_PUBLIC
            }
        )
    }

    fun canPost(ctx: Context): Boolean =
        Build.VERSION.SDK_INT < 33 ||
            ctx.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED

    /** Alert notifications can pop up (and go full screen): notifications on, Alerts channel not turned down. */
    fun alertsShown(ctx: Context): Boolean {
        if (!nm(ctx).areNotificationsEnabled()) return false
        ensureChannels(ctx)
        val importance = nm(ctx).getNotificationChannel(CH_ALARM)?.importance ?: NotificationManager.IMPORTANCE_NONE
        return importance >= NotificationManager.IMPORTANCE_HIGH
    }

    fun openApp(ctx: Context): PendingIntent {
        val i = Intent(ctx, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(ctx, 1, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    fun broadcast(ctx: Context, action: String, request: Int, id: Long = 0, source: String = ""): PendingIntent {
        val i = Intent(ctx, ActionReceiver::class.java)
            .setAction(action)
            .putExtra(ActionReceiver.EXTRA_ID, id)
            .putExtra(ActionReceiver.EXTRA_SOURCE, source)
        return PendingIntent.getBroadcast(ctx, request, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    private fun action(ctx: Context, title: String, pi: PendingIntent): Notification.Action =
        Notification.Action.Builder(Icon.createWithResource(ctx, R.drawable.ic_notif), title, pi).build()

    /** Pause/resume from the notification asks to unlock first when the phone is locked (Android 12+). */
    private fun toggleAction(ctx: Context, on: Boolean): Notification.Action {
        val b = Notification.Action.Builder(
            Icon.createWithResource(ctx, R.drawable.ic_notif),
            if (on) "Pause monitoring" else "Resume monitoring",
            broadcast(ctx, ActionReceiver.ACTION_TOGGLE_MONITOR, 20),
        )
        if (Build.VERSION.SDK_INT >= 31) b.setAuthenticationRequired(true)
        return b.build()
    }

    private fun short(s: String, max: Int = 20) = if (s.length <= max) s else s.take(max - 1) + "…"

    private fun nm(ctx: Context) = ctx.getSystemService(NotificationManager::class.java)!!

    // ---------- status (monitor toggle) ----------

    /** [liveTotal] from the service's in-memory count (DB write may still be queued). */
    fun refreshStatus(ctx: Context, liveTotal: Int? = null) {
        val store = Store(ctx)
        val running = EwAccessibilityService.instance != null
        if (!running || store.get(Keys.STATUS_NOTIF_ON) != "1" || !canPost(ctx)) {
            nm(ctx).cancel(ID_STATUS)
            return
        }
        ensureChannels(ctx)
        val on = store.get(Keys.MONITOR_ON) == "1"
        val today = store.today()
        val total = liveTotal ?: store.dailyCounts(today).values.sumOf { it[0] }
        val n = Notification.Builder(ctx, CH_STATUS)
            .setSmallIcon(R.drawable.ic_notif)
            .setContentTitle(if (on) "$total reels today" else "Monitoring paused")
            .setContentText(if (on) "Counting Reels and Shorts" else "Nothing is counted until you resume")
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setShowWhen(false)
            .setContentIntent(openApp(ctx))
            .addAction(toggleAction(ctx, on))
            .build()
        nm(ctx).notify(ID_STATUS, n)
    }

    // ---------- morning: top 3 ----------

    fun postMorning(ctx: Context) {
        if (!canPost(ctx)) return
        val store = Store(ctx)
        val today = store.today()
        store.rolloverTasks(LogicalDay.startOf(today, store.resetHour()))
        val tasks = store.openTasks(3)
        if (tasks.isEmpty()) {
            nm(ctx).cancel(ID_MORNING)
            return
        }
        ensureChannels(ctx)
        val title = "Your top ${tasks.size} for today"
        val b = Notification.Builder(ctx, CH_REMIND)
            .setSmallIcon(R.drawable.ic_notif)
            .setContentTitle(title)
            .setContentText(tasks.joinToString(", ") { it.title })
            .setContentIntent(openApp(ctx))
            .setOnlyAlertOnce(true)
            .setAutoCancel(true)
        val ticks = tasks.mapIndexed { i, t -> broadcast(ctx, ActionReceiver.ACTION_TICK_TASK, 30 + i, t.id, ActionReceiver.SRC_MORNING) }
        if (NotifCards.on(store)) {
            NotifCards.apply(
                ctx, b,
                NotifCards.Card(
                    bg = R.drawable.notif_bg_sunrise,
                    title = title,
                    sub = pick(MORNING_LINES, today, 0),
                    rows = tasks.mapIndexed { i, t -> NotifCards.Row(t.title, ticks[i]) },
                ),
            )
        } else {
            val style = Notification.InboxStyle()
            tasks.forEach { style.addLine(it.title) }
            b.setStyle(style)
            tasks.forEachIndexed { i, t -> b.addAction(action(ctx, "Done: ${short(t.title, 14)}", ticks[i])) }
        }
        nm(ctx).notify(ID_MORNING, b.build())
    }

    // ---------- evening: habits left ----------

    fun postEvening(ctx: Context) {
        if (!canPost(ctx)) return
        val store = Store(ctx)
        val left = store.habitsToday(store.today()).filter { !it.done }
        if (left.isEmpty()) {
            nm(ctx).cancel(ID_EVENING)
            return
        }
        ensureChannels(ctx)
        fun line(h: Store.HabitItem) = if (h.multi) "${h.name} ${h.count}/${h.target}" else h.name
        val title = if (left.size == 1) "1 habit left today" else "${left.size} habits left today"
        val b = Notification.Builder(ctx, CH_REMIND)
            .setSmallIcon(R.drawable.ic_notif)
            .setContentTitle(title)
            .setContentText(left.joinToString(", ") { line(it) })
            .setContentIntent(openApp(ctx))
            .setOnlyAlertOnce(true)
            .setAutoCancel(true)
        val shown = left.take(3)
        val ticks = shown.mapIndexed { i, h -> broadcast(ctx, ActionReceiver.ACTION_TICK_HABIT, 40 + i, h.id, ActionReceiver.SRC_EVENING) }
        if (NotifCards.on(store)) {
            NotifCards.apply(
                ctx, b,
                NotifCards.Card(
                    bg = R.drawable.notif_bg_night,
                    title = title,
                    sub = pick(EVENING_LINES, store.today(), 0),
                    rows = shown.mapIndexed { i, h -> NotifCards.Row(if (h.multi) "+1  ${line(h)}" else line(h), ticks[i]) },
                ),
            )
        } else {
            val style = Notification.InboxStyle()
            left.forEach { style.addLine(line(it)) }
            b.setStyle(style)
            shown.forEachIndexed { i, h ->
                b.addAction(action(ctx, if (h.multi) "+1 ${short(h.name, 14)}" else "Done: ${short(h.name, 14)}", ticks[i]))
            }
        }
        nm(ctx).notify(ID_EVENING, b.build())
    }

    // ---------- single habit reminder ----------

    /**
     * [fromAlarm]: a scheduled reminder. Interval reminders stay quiet when you're on track
     * (count already at what this point of the range asks for), so a missed slot that you
     * made up for never nags. Re-posts after "+1" use fromAlarm = false and always update.
     */
    fun postHabit(ctx: Context, habitId: Long, fromAlarm: Boolean = true) {
        if (!canPost(ctx)) return
        val store = Store(ctx)
        val today = store.today()
        val h = store.habitsToday(today).firstOrNull { it.id == habitId } ?: return
        if (h.done) {
            nm(ctx).cancel(ID_HABIT_BASE + habitId.toInt())
            return
        }
        if (fromAlarm && h.multi && onTrack(h)) return
        ensureChannels(ctx)
        val text = if (h.multi) {
            val left = h.target - h.count
            "${h.count} of ${h.target} today, $left to go. Tap +1 each time."
        } else {
            "Tick it when it's done."
        }
        val b = Notification.Builder(ctx, CH_ALERT)
            .setSmallIcon(R.drawable.ic_notif)
            .setCategory(Notification.CATEGORY_REMINDER)
            .setContentTitle("Time for ${h.name}")
            .setContentText(h.why ?: text)
            .setContentIntent(openApp(ctx))
            .setAutoCancel(!h.multi)
            .setOnlyAlertOnce(!fromAlarm)
        // The button stays a normal action in both modes: it shows on the heads-up, the lock
        // screen and watches, where a card's own views don't.
        b.addAction(
            action(
                ctx,
                if (h.multi) "+1" else "Done",
                broadcast(ctx, ActionReceiver.ACTION_TICK_HABIT, 5000 + habitId.toInt(), h.id, ActionReceiver.SRC_HABIT),
            )
        )
        if (NotifCards.on(store)) {
            val p = store.habitProgress(h.id, today)
            val week = p.last7.count { it }
            NotifCards.apply(
                ctx, b,
                NotifCards.Card(
                    bg = R.drawable.notif_bg_card,
                    title = "Time for ${h.name}",
                    sub = h.why ?: pick(HABIT_LINES, today, h.id),
                    facts = listOfNotNull(
                        if (h.multi) "${h.count} of ${h.target} today" else null,
                        if (p.streak > 0) "Streak ${p.streak}" else "Start a streak today",
                        "$week of the last 7 days",
                    ).joinToString(" · "),
                    ring = if (h.multi) NotifCards.habitRing(ctx, h.count, h.target) else NotifCards.habitRing(ctx, week, 7),
                    pic = NotifCards.dots(ctx, p, today),
                ),
            )
        } else {
            // The user's own reason first, when they wrote one.
            b.setStyle(Notification.BigTextStyle().bigText(h.why?.let { "$it\n$text" } ?: text))
        }
        nm(ctx).notify(ID_HABIT_BASE + habitId.toInt(), b.build())
    }

    /** Count already covers the slots passed so far (e.g. 4 of 8 by the middle of the range). */
    private fun onTrack(h: Store.HabitItem): Boolean {
        val start = h.reminder ?: return false
        val slots = AlarmScheduler.slotMinutes(start, h.until, h.every) ?: return false
        val c = java.util.Calendar.getInstance()
        val nowMin = c.get(java.util.Calendar.HOUR_OF_DAY) * 60 + c.get(java.util.Calendar.MINUTE)
        val passed = slots.count { it <= nowMin + 1 }
        if (passed <= 0) return false
        val expected = kotlin.math.ceil(h.target.toDouble() * passed / slots.size).toInt()
        return h.count >= expected
    }

    // ---------- the pages Tonight, Last time and Letters ----------

    /** "The Moon beside Jupiter" at the time picked on the Tonight page. */
    fun postSky(ctx: Context) {
        if (!canPost(ctx)) return
        val text = Store(ctx).get(Keys.SKY_REMIND_TEXT).split("\n")
        val title = text[0].ifEmpty { return }
        postPage(ctx, ID_SKY, REQ_OPEN_TONIGHT, MainActivity.ACTION_OPEN_TONIGHT, title, text.getOrElse(1) { "Look up" }, "Go out and look up")
    }

    /** The morning's news from Last time and Letters: everything since the last time it was asked. */
    fun postPages(ctx: Context) {
        val store = Store(ctx)
        val today = store.today()
        val told = store.get(Keys.PAGES_TOLD)
        store.set(Keys.PAGES_TOLD, today) // also when nothing may be shown, or the alarm would come back at once
        if (!canPost(ctx)) return
        val things = store.dueThings(told, today)
        if (things.isNotEmpty()) {
            val t = things[0]
            val line = when {
                things.size > 1 -> things.joinToString(", ") { it.name }
                t.expires != null && t.expires < today -> "Ran out on ${dayText(t.expires)}"
                t.expires == today -> "Runs out today"
                t.expires != null -> "Runs out on ${dayText(t.expires)}"
                t.last != null -> "About time again. Last time: ${dayText(t.last)}"
                else -> "About time again"
            }
            val title = if (things.size > 1) "${things.size} things are waiting" else t.name
            postPage(ctx, ID_LAST, REQ_OPEN_LAST, MainActivity.ACTION_OPEN_LAST, title, line, "Last time")
        }
        val letters = store.lettersBack(told, today)
        if (letters.isNotEmpty()) {
            val title = if (letters.size > 1) "${letters.size} letters came back" else "A letter came back"
            val line = if (letters.size > 1) "From an earlier you" else "You wrote it on ${dayText(letters[0])}"
            postPage(ctx, ID_LETTERS, REQ_OPEN_LETTERS, MainActivity.ACTION_OPEN_LETTERS, title, line, "Tap to open it")
        }
    }

    /** "3 Mar 2027" for a day key. */
    private fun dayText(day: String): String =
        java.text.SimpleDateFormat("d MMM yyyy", java.util.Locale.US).format(java.util.Date(LogicalDay.startOf(day, 12)))

    /** One of the pages has something to say; a tap opens it ([action], see MainActivity). */
    private fun postPage(ctx: Context, id: Int, request: Int, action: String, title: String, line: String, facts: String) {
        ensureChannels(ctx)
        val open = PendingIntent.getActivity(
            ctx, request,
            Intent(ctx, MainActivity::class.java)
                .setAction(action)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val b = Notification.Builder(ctx, CH_ALERT)
            .setSmallIcon(R.drawable.ic_notif)
            .setCategory(Notification.CATEGORY_REMINDER)
            .setContentTitle(title)
            .setContentText(line)
            .setContentIntent(open)
            .setAutoCancel(true)
        if (NotifCards.on(Store(ctx))) {
            NotifCards.apply(ctx, b, NotifCards.Card(bg = R.drawable.notif_bg_night, title = title, sub = line, facts = facts))
        }
        nm(ctx).notify(id, b.build())
    }

    // ---------- task reminder ----------

    fun postTask(ctx: Context, taskId: Long) {
        if (!canPost(ctx)) return
        val store = Store(ctx)
        val today = store.today()
        store.rolloverTasks(LogicalDay.startOf(today, store.resetHour()))
        val t = store.taskReminder(taskId) ?: return
        if (t.done || (t.startDay != null && t.startDay > today)) return // done, or its day hasn't come
        ensureChannels(ctx)
        val b = Notification.Builder(ctx, CH_ALERT)
            .setSmallIcon(R.drawable.ic_notif)
            .setCategory(Notification.CATEGORY_REMINDER)
            .setContentTitle(t.title)
            .setContentText(t.description ?: if (t.repeatDaily) "Daily task reminder" else "Task reminder")
            .setContentIntent(openApp(ctx))
            .setAutoCancel(true)
        b.addAction(
            action(
                ctx,
                "Done",
                broadcast(ctx, ActionReceiver.ACTION_TICK_TASK, REQ_TASK_DONE_BASE + taskId.toInt(), t.id, ActionReceiver.SRC_TASK),
            )
        )
        if (NotifCards.on(store)) {
            if (t.link != null) {
                b.addAction(
                    action(ctx, "Copy link", broadcast(ctx, ActionReceiver.ACTION_COPY_LINK, REQ_TASK_COPY_BASE + taskId.toInt(), t.id))
                )
            }
            val open = if (t.repeatDaily) -1 else daysOpen(t, today, store.resetHour())
            NotifCards.apply(
                ctx, b,
                NotifCards.Card(
                    bg = R.drawable.notif_bg_task,
                    title = t.title,
                    sub = t.description ?: pick(TASK_LINES, today, t.id),
                    facts = when (open) {
                        -1 -> "Daily task"
                        0 -> "Added today"
                        1 -> "Added yesterday"
                        else -> "Open $open days"
                    },
                ),
            )
        }
        nm(ctx).notify(ID_TASK_BASE + taskId.toInt(), b.build())
    }

    /** Days a task has been on the list (the app's Task.daysOpen): from its added or scheduled day. */
    private fun daysOpen(t: Store.TaskReminder, today: String, resetHour: Int): Int {
        val added = LogicalDay.keyFor(t.createdAt, resetHour)
        var day = if (t.startDay != null && t.startDay > added) t.startDay else added
        var n = 0
        while (day < today && n < 3650) {
            day = LogicalDay.minusDays(day, -1)
            n++
        }
        return n
    }

    fun cancel(ctx: Context, id: Int) = nm(ctx).cancel(id)

    // ---------- focus timer ----------

    fun focusIntent(ctx: Context): Intent = Intent(ctx, MainActivity::class.java)
        .setAction(MainActivity.ACTION_OPEN_FOCUS)
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)

    /** Opens the app on the focus timer. */
    fun openFocus(ctx: Context): PendingIntent = PendingIntent.getActivity(
        ctx, REQ_OPEN_FOCUS, focusIntent(ctx), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    /** "9:40 PM", as in the app. */
    fun clock(at: Long): String = java.text.SimpleDateFormat("h:mm a", java.util.Locale.US).format(java.util.Date(at))

    /**
     * The countdown of the running session or break (Android counts it down by itself), or takes
     * it down. No "Give up" button here: that needs the long hold in the app.
     */
    fun postFocus(ctx: Context) {
        val store = Store(ctx)
        val t = store.timer()
        val now = System.currentTimeMillis()
        if (t == null || t.end <= now || !canPost(ctx)) {
            nm(ctx).cancel(ID_FOCUS)
            return
        }
        ensureChannels(ctx)
        val title = if (t.isBreak) "Break" else t.title ?: "Focus"
        val till = "Till ${clock(t.end)}"
        val b = Notification.Builder(ctx, CH_FOCUS)
            .setSmallIcon(R.drawable.ic_tile_focus)
            .setCategory(Notification.CATEGORY_PROGRESS)
            .setContentTitle(title)
            .setContentText(till)
            .setContentIntent(openFocus(ctx))
            .setWhen(t.end)
            .setShowWhen(true)
            .setUsesChronometer(true)
            .setChronometerCountDown(true)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
        if (t.isBreak) b.addAction(action(ctx, "End break", broadcast(ctx, ActionReceiver.ACTION_FOCUS_STOP, 50)))
        if (NotifCards.on(store)) NotifCards.countdown(ctx, b, t.isBreak, title, till, t.end - now)
        nm(ctx).notify(ID_FOCUS, b.build())
    }

    /**
     * A session is finished. [rest]: minutes of the break offered, or already [started] by
     * auto-start. [earned]: reels it added to today's limit.
     */
    fun postFocusDone(ctx: Context, t: Store.Timer, sessions: Int, minutes: Int, rest: Int, started: Boolean, earned: Int) {
        val today = "$sessions ${if (sessions == 1) "session" else "sessions"} today, ${duration(minutes)}"
        val line = if (started) "Your $rest min break has started." else pick(FOCUS_LINES, clock(t.end), t.id)
        val b = bell(ctx, "${t.minutes} minutes done", line)
        if (!started) {
            b.addAction(action(ctx, "$rest min break", broadcast(ctx, ActionReceiver.ACTION_FOCUS_BREAK, 51)))
            b.addAction(action(ctx, "Another ${t.minutes}", broadcast(ctx, ActionReceiver.ACTION_FOCUS_AGAIN, 52)))
        }
        postBell(ctx, b, "${t.minutes} minutes done", line, listOfNotNull(t.title, today, if (earned > 0) "+$earned reels" else null).joinToString(" · "))
    }

    /** A break is over. [next]: minutes of the next session, offered or already [started]. */
    fun postBreakOver(ctx: Context, next: Int, started: Boolean) {
        val line = if (started) "The next $next minutes have started." else "Ready for another $next minutes?"
        val b = bell(ctx, "Break is over", line)
        if (!started) b.addAction(action(ctx, "Start $next min", broadcast(ctx, ActionReceiver.ACTION_FOCUS_AGAIN, 52)))
        postBell(ctx, b, "Break is over", line, null)
    }

    private fun bell(ctx: Context, title: String, line: String): Notification.Builder {
        ensureChannels(ctx)
        return Notification.Builder(ctx, CH_FOCUS_BELL)
            .setSmallIcon(R.drawable.ic_tile_focus)
            .setCategory(Notification.CATEGORY_REMINDER)
            .setContentTitle(title)
            .setContentText(line)
            .setContentIntent(openFocus(ctx))
            .setAutoCancel(true)
    }

    private fun postBell(ctx: Context, b: Notification.Builder, title: String, line: String, facts: String?) {
        if (!canPost(ctx)) return
        if (NotifCards.on(Store(ctx))) {
            NotifCards.apply(ctx, b, NotifCards.Card(bg = R.drawable.notif_bg_sunrise, title = title, sub = line, facts = facts))
        }
        nm(ctx).notify(ID_FOCUS_DONE, b.build())
    }

    private fun duration(m: Int) = if (m < 60) "$m min" else if (m % 60 == 0) "${m / 60} h" else "${m / 60} h ${m % 60} min"

    // ---------- alerts ----------

    /**
     * Alert [alertId] is due. Its task or habit is already done (or gone): removed, no sound.
     * Otherwise [AlertService] rings it; if Android won't start that, a backup notification
     * rings by itself.
     */
    fun postAlert(ctx: Context, alertId: Long) {
        val store = Store(ctx)
        val today = store.today()
        store.rolloverTasks(LogicalDay.startOf(today, store.resetHour())) // a daily task starts open
        val a = store.alert(alertId, today) ?: return
        NotifCards.on(store) // refreshes NotifCards.lastOn for alertNotification
        val title = a.title
        if (title == null || a.done) {
            store.deleteAlert(alertId)
            MainActivity.notifyFlutter("dataChanged")
            return
        }
        store.setAlertFired(alertId) // ringing: leaves the upcoming list, not scheduled again
        AlertService.ringing.add(alertId)
        MainActivity.notifyFlutter("dataChanged")
        val kind = when {
            a.taskId != null -> "Task"
            a.habitId != null -> "Habit"
            else -> "Alert"
        }
        val r = AlertService.Ring(alertId, title, kind, a.forItem, a.look)
        if (!AlertService.start(ctx, r)) postAlertBackup(ctx, r)
    }

    /** [r] rings by its own notification sound (insistent), for when [AlertService] can't. */
    fun postAlertBackup(ctx: Context, r: AlertService.Ring) {
        if (canPost(ctx)) nm(ctx).notify(ID_ALERT_BASE + r.id.toInt(), alertNotification(ctx, r, fresh = true, backup = true))
    }

    /**
     * A ringing alert: Done (task or habit only), Snooze 10 min, Dismiss. Swiped away while it rings,
     * it comes back ([AlertService.swiped]); a backup one snoozes. Locked phone: [AlertActivity] full screen; phone in
     * use: a heads-up. [fresh]: a new alert (pops up); false: a quiet update. [backup]: rings by
     * itself on the backup channel. [own]: [AlertService]'s own notification, the only one
     * Android colours all over (designed notifications). [again]: silenced by the power button until then.
     */
    fun alertNotification(
        ctx: Context,
        r: AlertService.Ring,
        fresh: Boolean,
        backup: Boolean = false,
        own: Boolean = false,
        again: Long? = null,
    ): Notification {
        ensureChannels(ctx)
        val req = r.id.toInt()
        val screen = PendingIntent.getActivity(
            ctx, req, AlertActivity.intent(ctx, r),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val snooze = broadcast(ctx, ActionReceiver.ACTION_ALERT_SNOOZE, req, r.id)
        val b = Notification.Builder(ctx, if (backup) CH_ALARM_BACKUP else CH_ALARM)
            .setSmallIcon(R.drawable.ic_notif)
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setContentTitle(r.title)
            .setContentText(
                when {
                    again != null -> "Silent, rings again at ${clock(again)}"
                    r.forItem -> "${r.kind} alert"
                    else -> r.kind
                }
            )
            .setContentIntent(screen)
            .setFullScreenIntent(screen, true)
            .setDeleteIntent(if (backup) snooze else broadcast(ctx, ActionReceiver.ACTION_ALERT_SWIPED, req, r.id))
            .setOngoing(true)
            .setOnlyAlertOnce(!fresh)
        // Android may otherwise hold a service's notification back for 10 seconds.
        if (own && Build.VERSION.SDK_INT >= 31) b.setForegroundServiceBehavior(Notification.FOREGROUND_SERVICE_IMMEDIATE)
        // Designed: the ringing service's notification in brinjal all over. Main thread here, so
        // the switch comes from the last read on the IO thread (postAlert), not the database.
        if (own && NotifCards.lastOn) b.setColorized(true).setColor(OverlayStyle.BRINJAL)
        if (r.forItem) b.addAction(action(ctx, "Done", broadcast(ctx, ActionReceiver.ACTION_ALERT_DONE, req, r.id)))
        b.addAction(action(ctx, "Snooze 10 min", snooze))
        b.addAction(action(ctx, "Dismiss", broadcast(ctx, ActionReceiver.ACTION_ALERT_DISMISS, req, r.id)))
        val n = b.build()
        if (backup) n.flags = n.flags or Notification.FLAG_INSISTENT // sound repeats until answered
        return n
    }

    // ---------- F12 weekly summary ----------

    fun postWeekly(ctx: Context) {
        if (!canPost(ctx)) return
        val store = Store(ctx)
        val today = store.today()
        val thisWeek = store.reelsBetween(LogicalDay.minusDays(today, 6), today)
        val lastWeek = store.reelsBetween(LogicalDay.minusDays(today, 13), LogicalDay.minusDays(today, 7))
        val habits = store.habitDoneCountBetween(LogicalDay.minusDays(today, 6), today)
        val title = when {
            lastWeek == 0 -> "$thisWeek reels this week"
            thisWeek <= lastWeek -> {
                val pct = ((lastWeek - thisWeek) * 100.0 / lastWeek).roundToInt()
                "$pct% fewer reels than last week"
            }
            else -> {
                val pct = (abs(thisWeek - lastWeek) * 100.0 / lastWeek).roundToInt()
                "$pct% more reels than last week. Ew."
            }
        }
        ensureChannels(ctx)
        val text = "$thisWeek this week, $lastWeek last week. $habits habit ticks."
        // Opens the week's review screen in the app.
        val review = PendingIntent.getActivity(
            ctx, REQ_OPEN_REVIEW,
            Intent(ctx, MainActivity::class.java)
                .setAction(MainActivity.ACTION_OPEN_REVIEW)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val b = Notification.Builder(ctx, CH_REMIND)
            .setSmallIcon(R.drawable.ic_notif)
            .setContentTitle(title)
            .setContentText(text)
            .setContentIntent(review)
            .setAutoCancel(true)
        if (NotifCards.on(store)) {
            NotifCards.apply(
                ctx, b,
                NotifCards.Card(
                    bg = R.drawable.notif_bg_night,
                    title = title,
                    sub = text,
                    pic = NotifCards.bars(ctx, store.reelsLast7(today), today),
                ),
            )
        }
        nm(ctx).notify(ID_WEEKLY, b.build())
    }

    /** A line from [lines] that stays the same all day for the same [id] (re-posts don't flicker). */
    private fun <T> pick(lines: List<T>, today: String, id: Long): T = lines[Math.floorMod(today.hashCode() + id.toInt(), lines.size)]

    // Lines for the cards, a different one on different days. No emojis.
    private val HABIT_LINES = listOf(
        "Two minutes is enough to count.",
        "Small and daily beats big and rare.",
        "Future you is watching. Make them proud.",
        "Do the easy version. It still counts.",
    )
    private val TASK_LINES = listOf(
        "One less thing on your mind.",
        "Do it now, forget about it after.",
        "Five minutes. Then it's gone.",
    )
    private val FOCUS_LINES = listOf(
        "The sun is up over the library.",
        "That time is yours now. Nobody scrolls it back.",
        "Stand up, drink some water.",
        "One more lamp lit.",
    )
    private val MORNING_LINES = listOf(
        "Start with the first one.",
        "Three things. That's the whole plan.",
        "Before the scrolling starts.",
        "Tap one when it's done.",
    )
    private val EVENING_LINES = listOf(
        "Still time before bed.",
        "Finish strong. Tap one when it's done.",
        "Ten minutes each. You've got this.",
    )
}
