package com.ewbrother.app.notify

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.ewbrother.app.data.Store
import com.ewbrother.app.widget.TodayWidget

/** Alarms are cleared on reboot (and maybe on app update) and are wall-clock times: put them back. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        if (action !in RESCHEDULE) return
        val ctx = context.applicationContext
        val pending = goAsync()
        Store.runIo {
            try {
                AlarmScheduler.scheduleAll(ctx)
                TodayWidget.updateAll(ctx)
                Notifier.postFocus(ctx) // a restart or update takes notifications down
            } finally {
                pending.finish()
            }
        }
    }

    private companion object {
        /**
         * Alarms are wall-clock times: redo them after a reboot, an update or a clock change, and
         * when exact alarms are allowed again (Android 12: from late-tolerant to on time).
         */
        val RESCHEDULE = setOf(
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            "android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED", // AlarmManager, API 31
        )
    }
}
