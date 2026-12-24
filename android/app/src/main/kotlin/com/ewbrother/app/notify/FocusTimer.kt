package com.ewbrother.app.notify

import android.content.Context
import com.ewbrother.app.MainActivity
import com.ewbrother.app.data.Keys
import com.ewbrother.app.data.LogicalDay
import com.ewbrother.app.data.Store
import com.ewbrother.app.service.EwAccessibilityService
import com.ewbrother.app.widget.TodayWidget

/**
 * The focus timer. This is its only writer: the app, the Focus tile, notification buttons and the
 * end alarm all come here, and Flutter just reads the `focus_log` table. One row at a time is
 * running (state 0); it lives in the database, so a killed app or a restart loses nothing.
 * Every function runs on the IO thread ([Store.runIo]).
 */
object FocusTimer {
    /** A long break after this many sessions, where auto-start also stops. Same as Dart sessionsPerSet. */
    private const val SET = 4

    /** Ended longer ago than this (phone was off, old backup restored): logged, but no bell. */
    private const val STALE_MS = 10 * 60_000L

    fun start(ctx: Context, minutes: Int, taskId: Long?) {
        check(ctx) // one that just ended is logged, not replaced
        val store = Store(ctx)
        if (store.timer()?.isBreak == false) return // already focusing
        begin(ctx, store, isBreak = false, minutes = minutes.coerceIn(5, 120), taskId = taskId)
        changed(ctx, store)
    }

    /** Another session like the last one (length and task). */
    fun again(ctx: Context) {
        val (minutes, taskId) = Store(ctx).lastFocus()
        start(ctx, minutes, taskId)
    }

    fun startBreak(ctx: Context) {
        val store = Store(ctx)
        if (store.timer() != null) return
        begin(ctx, store, isBreak = true, minutes = breakMinutes(store))
        changed(ctx, store)
    }

    /**
     * Give up a session, or end a break early. The minutes done still count; under a minute
     * leaves no trace.
     */
    fun stop(ctx: Context) {
        val store = Store(ctx)
        val t = store.timer() ?: return
        val now = System.currentTimeMillis()
        if (now >= t.end) return check(ctx)
        val minutes = ((now - t.start) / 60_000L).toInt()
        if (t.isBreak || minutes < 1) store.dropTimer(t.id) else store.endTimer(t.id, finished = false, minutes = minutes)
        block(store, 0)
        changed(ctx, store)
    }

    /** Ends what is due: bell, notification and, with auto-start on, the next part. Safe to call any time. */
    fun check(ctx: Context) {
        val store = Store(ctx)
        val t = store.timer() ?: return
        val now = System.currentTimeMillis()
        if (now < t.end - 500) return
        val ended = if (t.isBreak) store.dropTimer(t.id) else store.endTimer(t.id, finished = true, minutes = t.minutes)
        if (!ended) return
        block(store, 0)
        val fresh = now - t.end < STALE_MS
        val auto = fresh && store.get(Keys.TIMER_AUTO) == "1"
        val (sessions, minutes) = store.focusSince(dayStart(store))
        if (!t.isBreak) {
            val rest = breakMinutes(store)
            if (auto) begin(ctx, store, isBreak = true, minutes = rest)
            // Also when it ended while the phone was off, as long as it is still that day.
            val earned = if (t.end >= dayStart(store)) store.earnReels() else 0
            if (earned > 0) { // the limit is shown and enforced in all of these
                EwAccessibilityService.reloadFromAnyThread()
                TodayWidget.updateAll(ctx)
                MainActivity.notifyFlutter("settingsChanged")
            }
            if (fresh) Notifier.postFocusDone(ctx, t, sessions, minutes, rest, auto, earned)
        } else {
            val (next, taskId) = store.lastFocus()
            val again = auto && sessions % SET != 0
            if (again) begin(ctx, store, isBreak = false, minutes = next, taskId = taskId)
            if (fresh) Notifier.postBreakOver(ctx, next, again)
        }
        changed(ctx, store)
    }

    private fun begin(ctx: Context, store: Store, isBreak: Boolean, minutes: Int, taskId: Long? = null) {
        val now = System.currentTimeMillis()
        val end = now + minutes * 60_000L
        store.startTimer(isBreak, taskId, now, end)
        block(store, if (!isBreak && store.get(Keys.TIMER_BLOCK) == "1") end else 0)
        Notifier.cancel(ctx, Notifier.ID_FOCUS_DONE)
    }

    /** Next break: the chosen length, or three times that (30 min at most) after every 4th session. Same as Dart breakMinutes. */
    private fun breakMinutes(store: Store): Int {
        val short = (store.get(Keys.TIMER_BREAK).toIntOrNull() ?: 5).coerceIn(5, 15)
        val sessions = store.focusSince(dayStart(store)).first
        return if (sessions > 0 && sessions % SET == 0) minOf(30, short * 3) else short
    }

    private fun dayStart(store: Store) = LogicalDay.startOf(store.today(), store.resetHour())

    /** Until when the accessibility service keeps the chosen apps closed (0 = not blocking). */
    private fun block(store: Store, until: Long) {
        if (store.get(Keys.TIMER_BLOCK_UNTIL) == until.toString()) return
        store.set(Keys.TIMER_BLOCK_UNTIL, until.toString())
        EwAccessibilityService.reloadFromAnyThread()
    }

    private fun changed(ctx: Context, store: Store) {
        Notifier.postFocus(ctx)
        AlarmScheduler.scheduleTimer(ctx, store)
        MainActivity.notifyFlutter("dataChanged")
    }
}
