package com.ewbrother.app.notify

import android.app.KeyguardManager
import android.app.Notification
import android.app.NotificationManager
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.util.Log
import com.ewbrother.app.data.Store
import java.util.concurrent.ConcurrentHashMap

/**
 * Rings alerts the way alarm clock apps do: a foreground service plays res/raw/alert_sound on the
 * alarm stream (alarm volume, rings in silent mode), looped, and vibrates. A notification's own
 * sound would stop when the shade is pulled down and depends on notification settings; this
 * doesn't. Music pauses while it rings and resumes after.
 *
 * Started by [Notifier.postAlert] from the alert's alarm clock (Android lets an exact alarm start
 * a foreground service from the background). Its own notification shows one ringing alert; any
 * other alert ringing at the same time gets its own notification. Each alert stops on Done /
 * Snooze / Dismiss ([stop]), or snoozes itself after [RING_MS] unanswered, so a phone left alone
 * keeps reminding without ringing its battery flat. The service stops with the last alert.
 * Unlocking the phone while one rings opens the alert screen, in case it couldn't open over the
 * lock screen (full screen notifications turned off, as HyperOS does by itself).
 */
class AlertService : Service() {

    /** A ringing alert. [kind]: "Task", "Habit" or "Alert". [forItem]: a task or habit (gets Done). */
    data class Ring(val id: Long, val title: String, val kind: String, val forItem: Boolean) {
        fun into(i: Intent): Intent = i.putExtra(ActionReceiver.EXTRA_ID, id)
            .putExtra(EXTRA_TITLE, title)
            .putExtra(EXTRA_KIND, kind)
            .putExtra(EXTRA_FOR_ITEM, forItem)

        companion object {
            fun from(i: Intent?): Ring? {
                if (i == null) return null
                val id = i.getLongExtra(ActionReceiver.EXTRA_ID, 0L)
                val title = i.getStringExtra(EXTRA_TITLE)
                if (id == 0L || title == null) return null
                return Ring(id, title, i.getStringExtra(EXTRA_KIND) ?: "Alert", i.getBooleanExtra(EXTRA_FOR_ITEM, false))
            }
        }
    }

    // Main thread only.
    private val rings = LinkedHashMap<Long, Ring>() // oldest first
    private var slot: Long? = null // the alert shown in this service's own notification
    private val timeouts = HashMap<Long, Runnable>()
    private var lastStart = 0
    private var loud = false
    private var player: MediaPlayer? = null
    private var focus: AudioFocusRequest? = null
    private var vibrator: Vibrator? = null
    private var wake: PowerManager.WakeLock? = null

    /** Phone unlocked while ringing: the alert screen. Main thread (registered without a handler). */
    private val unlocked = object : BroadcastReceiver() {
        override fun onReceive(c: Context, i: Intent) {
            newest()?.let { openScreen(it) }
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
        registerReceiver(unlocked, IntentFilter(Intent.ACTION_USER_PRESENT))
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        lastStart = startId
        val r = Ring.from(intent)
        if (r == null) {
            // Android restarted the service after the app was killed mid-ring. The alarms pass
            // puts back every alert that rang without an answer, so it rings again at once.
            val ctx = applicationContext
            Store.runIo { AlarmScheduler.scheduleAll(ctx) }
            if (rings.isEmpty()) stopSelf(startId)
            return START_STICKY
        }
        add(r)
        return START_STICKY
    }

    override fun onDestroy() {
        unregisterReceiver(unlocked)
        quiet()
        timeouts.values.forEach { main.removeCallbacks(it) }
        // Destroyed while still ringing (not by [remove]): the next alarms pass rings them again.
        ringing.removeAll(rings.keys)
        rings.clear()
        instance = null
        super.onDestroy()
    }

    private fun nm() = getSystemService(NotificationManager::class.java)!!

    private fun add(r: Ring) {
        val isNew = rings.remove(r.id) == null
        rings[r.id] = r // newest last
        val s = slot ?: r.id.also { slot = it }
        // Required after every startForegroundService, also when already ringing (same notification).
        if (!foreground(Notifier.alertNotification(this, rings.getValue(s), fresh = s == r.id, own = true))) {
            // Android refused: the backup notification rings by itself instead.
            rings.remove(r.id)
            if (slot == r.id) slot = null
            Notifier.postAlertBackup(this, r)
            if (rings.isEmpty()) stopSelf(lastStart)
            return
        }
        if (s == r.id) {
            nm().cancel(Notifier.ID_ALERT_BASE + r.id.toInt()) // its backup notification, if one is left
        } else {
            nm().notify(Notifier.ID_ALERT_BASE + r.id.toInt(), Notifier.alertNotification(this, r, fresh = true))
        }
        ring()
        if (isNew) {
            val t = Runnable { timedOut(r.id) }
            timeouts[r.id] = t
            main.postDelayed(t, RING_MS)
        }
        openScreenIfHidden(r)
        AlertActivity.ringingChanged()
    }

    /** [id] answered or timed out. The last one stops the sound and the service. */
    private fun remove(id: Long) {
        if (rings.remove(id) == null) return
        timeouts.remove(id)?.let { main.removeCallbacks(it) }
        if (rings.isEmpty()) {
            quiet()
            slot = null
            stopForeground(STOP_FOREGROUND_REMOVE)
            stopSelf(lastStart) // not if another alert has just started it again
            return
        }
        if (id == slot) {
            // Show another ringing alert in this service's notification, in place of its own one.
            val next = rings.values.last()
            slot = next.id
            nm().cancel(Notifier.ID_ALERT_BASE + next.id.toInt())
            nm().notify(Notifier.ID_ALERT_RINGING, Notifier.alertNotification(this, next, fresh = false, own = true))
        }
    }

    /** Unanswered for [RING_MS]: snooze it the way the button does, so it rings again later. */
    private fun timedOut(id: Long) {
        sendBroadcast(
            Intent(this, ActionReceiver::class.java)
                .setAction(ActionReceiver.ACTION_ALERT_SNOOZE)
                .putExtra(ActionReceiver.EXTRA_ID, id)
        )
    }

    /** Foreground with [n] as the service's notification; false if Android refused. */
    private fun foreground(n: Notification): Boolean {
        val id = Notifier.ID_ALERT_RINGING
        if (Build.VERSION.SDK_INT < 34) return tryForeground { startForeground(id, n) } // the manifest's types
        // systemExempted: for alarms of apps holding USE_EXACT_ALARM. mediaPlayback: in case that's refused.
        return tryForeground { startForeground(id, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_SYSTEM_EXEMPTED) } ||
            tryForeground { startForeground(id, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK) }
    }

    private inline fun tryForeground(start: () -> Unit): Boolean = try {
        start()
        true
    } catch (e: Exception) {
        Log.w(TAG, "startForeground refused", e)
        false
    }

    /** Sound, vibration and a wake lock (so the timeouts run with the screen off). */
    private fun ring() {
        wake?.let { if (it.isHeld) it.release() }
        wake = getSystemService(PowerManager::class.java)!!
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "EwBrother:alert")
            .apply {
                setReferenceCounted(false)
                acquire(RING_MS + 60_000L)
            }
        if (loud) return
        loud = true
        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT).setAudioAttributes(attrs).build()
        getSystemService(AudioManager::class.java)!!.requestAudioFocus(req)
        focus = req
        // The app's sound; if it can't play, the phone's alarm sound, then its ringtone.
        player = listOfNotNull(
            Notifier.rawSound(this, "alert_sound"),
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM),
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE),
        ).firstNotNullOfOrNull { play(it, attrs) }
        vibrate(attrs)
    }

    private fun play(uri: Uri, attrs: AudioAttributes): MediaPlayer? {
        val p = MediaPlayer()
        return try {
            p.setAudioAttributes(attrs)
            p.setDataSource(this, uri)
            p.isLooping = true
            p.prepare()
            p.start()
            p
        } catch (e: Exception) {
            Log.w(TAG, "can't play $uri", e)
            p.release()
            null
        }
    }

    private fun vibrate(attrs: AudioAttributes) {
        val v = if (Build.VERSION.SDK_INT >= 31) {
            getSystemService(VibratorManager::class.java)?.defaultVibrator
        } else {
            getSystemService(Vibrator::class.java)
        }
        if (v == null || !v.hasVibrator()) return
        val wave = VibrationEffect.createWaveform(longArrayOf(0, 600, 400, 600, 1200), 0) // repeats
        if (Build.VERSION.SDK_INT >= 33) {
            v.vibrate(wave, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_ALARM))
        } else {
            @Suppress("DEPRECATION")
            v.vibrate(wave, attrs)
        }
        vibrator = v
    }

    /** Sound, vibration and wake lock off. */
    private fun quiet() {
        loud = false
        player?.let {
            try {
                it.stop()
            } catch (ignored: Exception) {
            }
            it.release()
        }
        player = null
        focus?.let { getSystemService(AudioManager::class.java)!!.abandonAudioFocusRequest(it) }
        focus = null
        vibrator?.cancel()
        vibrator = null
        wake?.let { if (it.isHeld) it.release() }
        wake = null
    }

    /**
     * No notification can show the alert, or none can show it full screen while the phone is
     * locked: open the alert screen directly. Android allows that only in some states (e.g. app
     * open), so it's a best effort; opening the app also shows it ([MainActivity] onResume).
     */
    private fun openScreenIfHidden(r: Ring) {
        val shown = Notifier.alertsShown(this)
        val fullScreen = Build.VERSION.SDK_INT < 34 || nm().canUseFullScreenIntent()
        if (shown && fullScreen) return
        val locked = getSystemService(KeyguardManager::class.java)!!.isKeyguardLocked ||
            !getSystemService(PowerManager::class.java)!!.isInteractive
        if (shown && !locked) return // phone in use: the heads-up is enough
        openScreen(r)
    }

    /**
     * Best effort: Android lets a background app open a screen only in some states (its
     * accessibility service on; on Xiaomi also "Show on Lock screen" and background pop-ups).
     */
    private fun openScreen(r: Ring) {
        try {
            startActivity(AlertActivity.intent(this, r))
        } catch (e: Exception) {
            Log.w(TAG, "alert screen not opened", e)
        }
    }

    companion object {
        private const val TAG = "EwBrother"
        private const val EXTRA_TITLE = "title"
        private const val EXTRA_KIND = "kind"
        private const val EXTRA_FOR_ITEM = "for_item"

        /** Rings this long unanswered, then snoozes itself (Snooze 10 min) and rings again. */
        private const val RING_MS = 10 * 60 * 1000L

        private val main = Handler(Looper.getMainLooper())

        @Volatile
        private var instance: AlertService? = null

        /**
         * Alerts this app process is ringing (fired = 1 in the database). Any other alert with
         * fired = 1 rang and was cut off without an answer (app killed, phone switched off), so
         * the alarms pass rings it again ([Store.rearmAlerts]). Any thread.
         */
        val ringing: MutableSet<Long> = ConcurrentHashMap.newKeySet()

        /** Start ringing [r]; false if Android refused to start the service. Any thread. */
        fun start(ctx: Context, r: Ring): Boolean = try {
            ctx.startForegroundService(r.into(Intent(ctx, AlertService::class.java)))
            true
        } catch (e: Exception) {
            Log.w(TAG, "alert service not started", e)
            false
        }

        /** [id] answered (Done, Snooze, Dismiss): stop ringing it. Call after the database change. Any thread. */
        fun stop(ctx: Context, id: Long) {
            ringing.remove(id)
            Notifier.cancel(ctx, Notifier.ID_ALERT_BASE + id.toInt()) // its own or backup notification
            main.post {
                instance?.remove(id)
                AlertActivity.answered(id)
            }
        }

        /** The newest ringing alert other than [except]; null if none (or the service isn't running). Main thread. */
        fun newest(except: Long? = null): Ring? = instance?.rings?.values?.lastOrNull { it.id != except }

        /** Whether [id] is ringing; null when the service isn't running (a backup notification may be). Main thread. */
        fun isRinging(id: Long): Boolean? = instance?.let { id in it.rings }
    }
}
