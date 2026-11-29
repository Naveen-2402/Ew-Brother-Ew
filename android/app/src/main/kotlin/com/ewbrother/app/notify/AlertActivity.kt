package com.ewbrother.app.notify

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.TextView
import com.ewbrother.app.R

/**
 * An alert full screen, over the lock screen (the alert notification's full-screen intent; the
 * notification also opens it). The buttons send the notification's own broadcasts, which stop
 * the ringing. Back just closes it: the notification keeps ringing until answered.
 */
class AlertActivity : Activity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
        }
        setContentView(R.layout.alert_activity)
        bind(intent)
    }

    /** A second alert while this one is open: show the newer one (the older keeps its notification). */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        bind(intent)
    }

    private fun bind(i: Intent) {
        val id = i.getLongExtra(ActionReceiver.EXTRA_ID, 0)
        findViewById<TextView>(R.id.alert_title).text = i.getStringExtra(EXTRA_TITLE)
        val done = findViewById<Button>(R.id.alert_done)
        done.visibility = if (i.getBooleanExtra(EXTRA_FOR_ITEM, false)) View.VISIBLE else View.GONE
        done.setOnClickListener { send(ActionReceiver.ACTION_ALERT_DONE, id) }
        findViewById<Button>(R.id.alert_snooze).setOnClickListener { send(ActionReceiver.ACTION_ALERT_SNOOZE, id) }
        findViewById<Button>(R.id.alert_dismiss).setOnClickListener { send(ActionReceiver.ACTION_ALERT_DISMISS, id) }
    }

    private fun send(action: String, id: Long) {
        sendBroadcast(Intent(this, ActionReceiver::class.java).setAction(action).putExtra(ActionReceiver.EXTRA_ID, id))
        finish()
    }

    companion object {
        private const val EXTRA_TITLE = "title"
        private const val EXTRA_FOR_ITEM = "for_item"

        /** [forItem]: for a task or habit, so it gets a Done button. */
        fun intent(ctx: Context, id: Long, title: String, forItem: Boolean): Intent =
            Intent(ctx, AlertActivity::class.java)
                .putExtra(ActionReceiver.EXTRA_ID, id)
                .putExtra(EXTRA_TITLE, title)
                .putExtra(EXTRA_FOR_ITEM, forItem)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }
}
