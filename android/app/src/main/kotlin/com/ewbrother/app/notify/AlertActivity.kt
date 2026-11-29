package com.ewbrother.app.notify

import android.animation.ObjectAnimator
import android.animation.PropertyValuesHolder
import android.animation.ValueAnimator
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.View
import android.view.WindowManager
import android.view.animation.DecelerateInterpolator
import android.widget.TextView
import com.ewbrother.app.R
import com.ewbrother.app.widget.TodayWidget

/**
 * An alert full screen, over the lock screen (the alert notification's full-screen intent; the
 * notification also opens it): live clock, a bell with two pulse rings, the kind and the title,
 * then Done / Snooze 10 min / Dismiss. The buttons send the notification's own broadcasts, which
 * stop the sound. Back just closes it: the notification keeps ringing until answered.
 */
class AlertActivity : Activity() {

    private val pulses = ArrayList<ValueAnimator>()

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
        // The app's font, as on the widget.
        findViewById<TextView>(R.id.alert_time).typeface = TodayWidget.font(this, 700, 82)
        findViewById<TextView>(R.id.alert_title).typeface = TodayWidget.font(this, 760, 90)
        findViewById<TextView>(R.id.alert_done).typeface = TodayWidget.font(this, 700, 100)
        // Two rings growing out of the bell and fading, half a beat apart.
        listOf(R.id.alert_pulse1, R.id.alert_pulse2).forEachIndexed { i, id ->
            pulses += ObjectAnimator.ofPropertyValuesHolder(
                findViewById<View>(id),
                PropertyValuesHolder.ofFloat(View.SCALE_X, 0.8f, 1.45f),
                PropertyValuesHolder.ofFloat(View.SCALE_Y, 0.8f, 1.45f),
                PropertyValuesHolder.ofFloat(View.ALPHA, 0.7f, 0f),
            ).apply {
                duration = 1800
                startDelay = i * 900L
                repeatCount = ValueAnimator.INFINITE
                interpolator = DecelerateInterpolator()
                start()
            }
        }
        bind(intent)
    }

    override fun onDestroy() {
        pulses.forEach { it.cancel() }
        super.onDestroy()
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
        findViewById<TextView>(R.id.alert_kind).text = i.getStringExtra(EXTRA_KIND)
        val done = findViewById<View>(R.id.alert_done)
        done.visibility = if (i.getBooleanExtra(EXTRA_FOR_ITEM, false)) View.VISIBLE else View.GONE
        done.setOnClickListener { send(ActionReceiver.ACTION_ALERT_DONE, id) }
        findViewById<View>(R.id.alert_snooze).setOnClickListener { send(ActionReceiver.ACTION_ALERT_SNOOZE, id) }
        findViewById<View>(R.id.alert_dismiss).setOnClickListener { send(ActionReceiver.ACTION_ALERT_DISMISS, id) }
    }

    private fun send(action: String, id: Long) {
        sendBroadcast(Intent(this, ActionReceiver::class.java).setAction(action).putExtra(ActionReceiver.EXTRA_ID, id))
        finish()
    }

    companion object {
        private const val EXTRA_TITLE = "title"
        private const val EXTRA_KIND = "kind"
        private const val EXTRA_FOR_ITEM = "for_item"

        /** [kind]: "Task", "Habit" or "Alert". [forItem]: a task or habit, so it gets a Done button. */
        fun intent(ctx: Context, id: Long, title: String, kind: String, forItem: Boolean): Intent =
            Intent(ctx, AlertActivity::class.java)
                .putExtra(ActionReceiver.EXTRA_ID, id)
                .putExtra(EXTRA_TITLE, title)
                .putExtra(EXTRA_KIND, kind)
                .putExtra(EXTRA_FOR_ITEM, forItem)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }
}
