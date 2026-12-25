package com.ewbrother.app.notify

import android.content.BroadcastReceiver
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.widget.Toast
import com.ewbrother.app.MainActivity
import com.ewbrother.app.data.Keys
import com.ewbrother.app.data.Store
import com.ewbrother.app.service.EwAccessibilityService
import com.ewbrother.app.widget.TodayWidget

/** Notification buttons, widget taps and alarms. */
class ActionReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent) {
        val ctx = context.applicationContext
        val id = intent.getLongExtra(EXTRA_ID, 0)
        val source = intent.getStringExtra(EXTRA_SOURCE) ?: ""
        val pending = goAsync()
        Store.runIo {
            try {
                handle(ctx, intent.action, id, source, intent.getStringExtra(EXTRA_KIND))
            } finally {
                pending.finish()
            }
        }
    }

    private fun handle(ctx: Context, action: String?, id: Long, source: String, kind: String?) {
        val store = Store(ctx)
        when (action) {
            ACTION_TICK_TASK -> {
                store.setTaskDone(id, System.currentTimeMillis())
                when (source) {
                    SRC_MORNING -> Notifier.postMorning(ctx)
                    SRC_TASK -> Notifier.cancel(ctx, Notifier.ID_TASK_BASE + id.toInt())
                }
                afterDataChange(ctx)
                AlarmScheduler.scheduleAll(ctx)
            }
            ACTION_UNTICK_TASK -> { // widget: tap a task done today
                store.setTaskOpen(id)
                afterDataChange(ctx)
                AlarmScheduler.scheduleAll(ctx) // its reminder counts again
            }
            ACTION_HABIT_MINUS -> { // widget: "−" on a habit done several times a day
                store.addHabitCount(id, store.today(), -1)
                afterDataChange(ctx)
            }
            ACTION_TICK_HABIT -> {
                val today = store.today()
                val h = store.habitsToday(today).firstOrNull { it.id == id }
                when {
                    h == null -> {}
                    // Several times a day: +1 (capped at the target, a stray tap can't be undone here).
                    h.multi -> if (!h.done) store.addHabitCount(id, today, 1, cap = true)
                    source == SRC_WIDGET -> store.setHabitDone(id, today, !h.done)
                    else -> store.setHabitDone(id, today, true)
                }
                when (source) {
                    SRC_EVENING -> Notifier.postEvening(ctx)
                    SRC_HABIT -> Notifier.postHabit(ctx, id, fromAlarm = false) // shows the new count, or clears when done
                }
                afterDataChange(ctx)
            }
            ACTION_COPY_LINK -> { // task reminder card: copies the task's link (the app never opens it)
                val link = store.taskLink(id) ?: return
                Handler(Looper.getMainLooper()).post {
                    ctx.getSystemService(ClipboardManager::class.java)?.setPrimaryClip(ClipData.newPlainText("Link", link))
                    // Android 13+ shows its own "Copied" note.
                    if (Build.VERSION.SDK_INT < 33) Toast.makeText(ctx, "Link copied", Toast.LENGTH_SHORT).show()
                }
            }
            ACTION_TOGGLE_MONITOR -> {
                val on = store.get(Keys.MONITOR_ON) == "1"
                store.set(Keys.MONITOR_ON, if (on) "0" else "1")
                EwAccessibilityService.reloadFromAnyThread()
                Notifier.refreshStatus(ctx)
                MainActivity.notifyFlutter("settingsChanged")
            }
            ACTION_ALARM -> {
                when (kind) {
                    AlarmScheduler.KIND_MORNING -> Notifier.postMorning(ctx)
                    AlarmScheduler.KIND_EVENING -> Notifier.postEvening(ctx)
                    AlarmScheduler.KIND_WEEKLY -> Notifier.postWeekly(ctx)
                    AlarmScheduler.KIND_HABIT -> Notifier.postHabit(ctx, id)
                    AlarmScheduler.KIND_TASK -> Notifier.postTask(ctx, id)
                    AlarmScheduler.KIND_DAY -> afterDataChange(ctx) // widget shows the new day
                    AlarmScheduler.KIND_ALERT -> Notifier.postAlert(ctx, id)
                    AlarmScheduler.KIND_TIMER -> FocusTimer.check(ctx)
                    AlarmScheduler.KIND_SKY -> Notifier.postSky(ctx)
                    AlarmScheduler.KIND_PAGES -> Notifier.postPages(ctx)
                }
                AlarmScheduler.scheduleAll(ctx)
            }
            // Focus timer notifications: start the break, another session, end the break.
            ACTION_FOCUS_BREAK -> FocusTimer.startBreak(ctx)
            ACTION_FOCUS_AGAIN -> FocusTimer.again(ctx)
            ACTION_FOCUS_STOP -> FocusTimer.stop(ctx)
            // Alert buttons (notification and full screen). Each one stops its ringing
            // (AlertService.stop, after the database change so the alarms pass sees it answered).
            ACTION_ALERT_DONE -> { // ticks its task, or its habit fully, like the reminders' Done
                val today = store.today()
                val a = store.alert(id, today)
                when {
                    a?.taskId != null -> {
                        store.setTaskDone(a.taskId, System.currentTimeMillis())
                        Notifier.cancel(ctx, Notifier.ID_TASK_BASE + a.taskId.toInt())
                    }
                    a?.habitId != null -> {
                        store.setHabitDone(a.habitId, today, true)
                        Notifier.cancel(ctx, Notifier.ID_HABIT_BASE + a.habitId.toInt())
                    }
                }
                store.deleteAlert(id)
                AlertService.stop(ctx, id)
                afterDataChange(ctx)
                AlarmScheduler.scheduleAll(ctx) // a done task or habit gets no more reminders
            }
            ACTION_ALERT_SWIPED -> AlertService.swiped(ctx, id)
            ACTION_ALERT_AGAIN -> { // silenced by the power button, 10 min unanswered: rings now
                store.snoozeAlert(id, System.currentTimeMillis())
                AlertService.stop(ctx, id)
                AlarmScheduler.scheduleAll(ctx)
            }
            ACTION_ALERT_SNOOZE -> { // also after ringing 10 min unanswered
                store.snoozeAlert(id, System.currentTimeMillis() + SNOOZE_MS)
                AlertService.stop(ctx, id)
                AlarmScheduler.scheduleAll(ctx)
                MainActivity.notifyFlutter("dataChanged")
            }
            ACTION_ALERT_DISMISS -> {
                store.deleteAlert(id)
                AlertService.stop(ctx, id)
                MainActivity.notifyFlutter("dataChanged")
            }
        }
    }

    private fun afterDataChange(ctx: Context) {
        TodayWidget.updateAll(ctx)
        MainActivity.notifyFlutter("dataChanged")
    }

    companion object {
        const val ACTION_TICK_TASK = "com.ewbrother.app.TICK_TASK"
        const val ACTION_UNTICK_TASK = "com.ewbrother.app.UNTICK_TASK"
        const val ACTION_TICK_HABIT = "com.ewbrother.app.TICK_HABIT"
        const val ACTION_HABIT_MINUS = "com.ewbrother.app.HABIT_MINUS"
        const val ACTION_TOGGLE_MONITOR = "com.ewbrother.app.TOGGLE_MONITOR"
        const val ACTION_COPY_LINK = "com.ewbrother.app.COPY_LINK"
        const val ACTION_ALARM = "com.ewbrother.app.ALARM"
        const val ACTION_ALERT_DONE = "com.ewbrother.app.ALERT_DONE"
        const val ACTION_ALERT_SNOOZE = "com.ewbrother.app.ALERT_SNOOZE"
        const val ACTION_ALERT_DISMISS = "com.ewbrother.app.ALERT_DISMISS"
        const val ACTION_ALERT_SWIPED = "com.ewbrother.app.ALERT_SWIPED"
        const val ACTION_ALERT_AGAIN = "com.ewbrother.app.ALERT_AGAIN"
        const val ACTION_FOCUS_BREAK = "com.ewbrother.app.FOCUS_BREAK"
        const val ACTION_FOCUS_AGAIN = "com.ewbrother.app.FOCUS_AGAIN"
        const val ACTION_FOCUS_STOP = "com.ewbrother.app.FOCUS_STOP"
        private const val SNOOZE_MS = 10 * 60 * 1000L
        const val EXTRA_ID = "id"
        const val EXTRA_SOURCE = "source"
        const val EXTRA_KIND = "kind"
        const val SRC_MORNING = "morning"
        const val SRC_EVENING = "evening"
        const val SRC_HABIT = "habit"
        const val SRC_WIDGET = "widget"
        const val SRC_TASK = "task"
    }
}
