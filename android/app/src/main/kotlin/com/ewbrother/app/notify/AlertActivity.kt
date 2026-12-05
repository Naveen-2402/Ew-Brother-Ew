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
import android.view.WindowInsets
import android.view.WindowManager
import android.view.animation.DecelerateInterpolator
import android.widget.TextView
import com.ewbrother.app.R
import com.ewbrother.app.widget.TodayWidget
import java.lang.ref.WeakReference

/**
 * An alert full screen, over the lock screen (the alert notification's full-screen intent; the
 * notification also opens it): live clock, a bell with two pulse rings, the kind and the title,
 * then Done / Snooze 10 min / Dismiss. The buttons send the notification's own broadcasts, which
 * stop the sound; then it shows the next ringing alert or closes, also when an alert is answered
 * on its notification instead. Back just closes it: [AlertService] keeps ringing until answered.
 */
class AlertActivity : Activity() {

    private val pulses = ArrayList<ValueAnimator>()
    private var shownId = 0L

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
        keepPaddingClearOfBars(findViewById(R.id.alert_root))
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
        current = WeakReference(this)
        show(AlertService.Ring.from(intent))
    }

    /**
     * Edge to edge (always on Android 15+): the layout's own padding plus the status bar, the
     * navigation bar and any cutout, so the bottom buttons keep their space above the gesture bar.
     * Where the window isn't edge to edge, the insets arrive as 0 and only the padding is used.
     */
    private fun keepPaddingClearOfBars(root: View) {
        val l = root.paddingLeft
        val t = root.paddingTop
        val r = root.paddingRight
        val b = root.paddingBottom
        root.setOnApplyWindowInsetsListener { v, insets ->
            if (Build.VERSION.SDK_INT >= 30) {
                val bars = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
                v.setPadding(l + bars.left, t + bars.top, r + bars.right, b + bars.bottom)
            } else {
                @Suppress("DEPRECATION")
                v.setPadding(
                    l + insets.systemWindowInsetLeft,
                    t + insets.systemWindowInsetTop,
                    r + insets.systemWindowInsetRight,
                    b + insets.systemWindowInsetBottom,
                )
            }
            insets
        }
    }

    override fun onDestroy() {
        pulses.forEach { it.cancel() }
        if (current?.get() === this) current = null
        super.onDestroy()
    }

    /** Opened again (another alert, or its notification tapped): show that one. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        show(AlertService.Ring.from(intent))
    }

    /** [r] if it's still ringing; if it was already answered, the newest ringing alert; none: close. */
    private fun show(r: AlertService.Ring?) {
        val ring = if (r == null || AlertService.isRinging(r.id) == false) AlertService.newest() else r
        if (ring == null) finish() else bind(ring)
    }

    private fun bind(r: AlertService.Ring) {
        shownId = r.id
        findViewById<TextView>(R.id.alert_title).text = r.title
        findViewById<TextView>(R.id.alert_kind).text = r.kind
        val done = findViewById<View>(R.id.alert_done)
        done.visibility = if (r.forItem) View.VISIBLE else View.GONE
        done.setOnClickListener { send(ActionReceiver.ACTION_ALERT_DONE, r.id) }
        findViewById<View>(R.id.alert_snooze).setOnClickListener { send(ActionReceiver.ACTION_ALERT_SNOOZE, r.id) }
        findViewById<View>(R.id.alert_dismiss).setOnClickListener { send(ActionReceiver.ACTION_ALERT_DISMISS, r.id) }
    }

    private fun send(action: String, id: Long) {
        sendBroadcast(Intent(this, ActionReceiver::class.java).setAction(action).putExtra(ActionReceiver.EXTRA_ID, id))
        next(id)
    }

    /** [id] was answered (here, on its notification, or timed out): the next ringing alert, or close. */
    private fun next(id: Long) {
        if (id != shownId) return
        val n = AlertService.newest(except = id)
        if (n == null) finish() else bind(n)
    }

    companion object {
        /** The open alert screen, if any. Main thread. */
        private var current: WeakReference<AlertActivity>? = null

        /** [id] answered anywhere: an open screen showing it moves on or closes. Main thread. */
        fun answered(id: Long) {
            current?.get()?.next(id)
        }

        /** A new alert started ringing: an open screen shows it (the newest). Main thread. */
        fun ringingChanged() {
            val a = current?.get() ?: return
            val n = AlertService.newest() ?: return
            if (n.id != a.shownId) a.bind(n)
        }

        fun intent(ctx: Context, r: AlertService.Ring): Intent =
            r.into(Intent(ctx, AlertActivity::class.java)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }
}
