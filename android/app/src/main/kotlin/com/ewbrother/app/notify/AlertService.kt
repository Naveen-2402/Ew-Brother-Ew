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
import android.database.ContentObserver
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
import android.os.SystemClock
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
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
 *
 * The power button is the only other thing that ends the sound ([silence]): the alert stays, quiet,
 * and rings again after [RING_MS] if nobody answers it. Android gives no app the power key, only
 * "the screen went off", so while it rings the screen is kept from going off by itself. Back, Home,
 * other apps, the volume keys, the shade and a swipe on the notification don't stop it.
 * Unlocking the phone while one rings opens the alert screen, in case it couldn't open over the
 * lock screen (full screen notifications turned off, as HyperOS does by itself).
 */
class AlertService : Service() {

    /** A ringing alert. [kind]: "Task", "Habit" or "Alert". [forItem]: a task or habit (gets Done). [look]: index in AlertLook. */
    data class Ring(val id: Long, val title: String, val kind: String, val forItem: Boolean, val look: Int) {
        fun into(i: Intent): Intent = i.putExtra(ActionReceiver.EXTRA_ID, id)
            .putExtra(EXTRA_TITLE, title)
            .putExtra(EXTRA_KIND, kind)
            .putExtra(EXTRA_FOR_ITEM, forItem)
            .putExtra(EXTRA_LOOK, look)

        companion object {
            fun from(i: Intent?): Ring? {
                if (i == null) return null
                val id = i.getLongExtra(ActionReceiver.EXTRA_ID, 0L)
                val title = i.getStringExtra(EXTRA_TITLE)
                if (id == 0L || title == null) return null
                val kind = i.getStringExtra(EXTRA_KIND) ?: "Alert"
                return Ring(id, title, kind, i.getBooleanExtra(EXTRA_FOR_ITEM, false), i.getIntExtra(EXTRA_LOOK, 0))
            }
        }
    }

    // Main thread only.
    private val rings = LinkedHashMap<Long, Ring>() // oldest first
    private var slot: Long? = null // the alert shown in this service's own notification
    private val timeouts = HashMap<Long, Runnable>()
    private var lastStart = 0

    /** Silenced by the power button, still unanswered: alert to the time it rings again. */
    private val silenced = HashMap<Long, Long>()
    private var loud = false
    private var loudSince = 0L
    private var volume = 0 // the alarm volume when it started
    private var player: MediaPlayer? = null
    private var focus: AudioFocusRequest? = null
    private var vibrator: Vibrator? = null
    private var wake: PowerManager.WakeLock? = null
    private var screen: PowerManager.WakeLock? = null

    /**
     * Phone unlocked while an alert waits: its screen. Screen off: the power button, see
     * [keepAwake]. Main thread (registered without a handler).
     */
    private val phone = object : BroadcastReceiver() {
        override fun onReceive(c: Context, i: Intent) {
            if (i.action == Intent.ACTION_SCREEN_OFF) silence() else newest()?.let { openScreen(it) }
        }
    }

    /** Alarm volume turned to 0 while it rings (some phones allow that): back to what it was. */
    private val volumeKeeper = object : ContentObserver(main) {
        override fun onChange(selfChange: Boolean) {
            val am = getSystemService(AudioManager::class.java)!!
            if (!loud || volume == 0 || am.getStreamVolume(AudioManager.STREAM_ALARM) > 0) return
            try {
                am.setStreamVolume(AudioManager.STREAM_ALARM, volume, 0)
            } catch (e: SecurityException) {
                Log.w(TAG, "alarm volume not restored", e) // Do Not Disturb forbids it
            }
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        instance = this
        registerReceiver(phone, IntentFilter(Intent.ACTION_USER_PRESENT).apply { addAction(Intent.ACTION_SCREEN_OFF) })
        contentResolver.registerContentObserver(Settings.System.CONTENT_URI, true, volumeKeeper)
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
        unregisterReceiver(phone)
        contentResolver.unregisterContentObserver(volumeKeeper)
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
        val wasSilent = silenced.remove(r.id) != null
        rings[r.id] = r // newest last
        val s = slot ?: r.id.also { slot = it }
        // Required after every startForegroundService, also when already ringing (same notification).
        if (!foreground(Notifier.alertNotification(this, rings.getValue(s), fresh = s == r.id, own = true, again = silenced[s]))) {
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
        if (isNew || wasSilent) after(r.id, ActionReceiver.ACTION_ALERT_SNOOZE)
        openScreenIfHidden(r)
        AlertActivity.ringingChanged()
    }

    /** [id] answered or timed out. The last one stops the sound and the service. */
    private fun remove(id: Long) {
        if (rings.remove(id) == null) return
        silenced.remove(id)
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
            post(next.id, fresh = false)
        }
        // Only alerts the power button has silenced are left.
        if (loud && rings.keys.all { it in silenced }) hush()
    }

    /** The notification of [id] again, as it is now. [fresh]: pops up. */
    private fun post(id: Long, fresh: Boolean) {
        val r = rings[id] ?: return
        val own = id == slot
        nm().notify(
            if (own) Notifier.ID_ALERT_RINGING else Notifier.ID_ALERT_BASE + id.toInt(),
            Notifier.alertNotification(this, r, fresh, own = own, again = silenced[id]),
        )
    }

    /**
     * Unanswered for [RING_MS] from now: [action], sent the way the buttons do. Ringing: snooze.
     * Silenced: ring again. The wake lock keeps the clock running with the screen off.
     */
    private fun after(id: Long, action: String) {
        timeouts.remove(id)?.let { main.removeCallbacks(it) }
        val t = Runnable { answer(this, action, id) }
        timeouts[id] = t
        main.postDelayed(t, RING_MS)
    }

    /**
     * The power button: sound and vibration off, the alerts stay. Each one rings again after
     * [RING_MS] unless it's answered by then. A press in the first second was meant for the phone,
     * not for an alert nobody has heard yet.
     */
    private fun silence() {
        if (!loud || SystemClock.elapsedRealtime() - loudSince < 1000) return
        val again = System.currentTimeMillis() + RING_MS
        for (id in rings.keys) {
            if (id in silenced) continue
            silenced[id] = again
            after(id, ActionReceiver.ACTION_ALERT_AGAIN)
            post(id, fresh = false)
        }
        hush()
        keepAwake()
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

    /**
     * The processor, so the timeouts run with the screen off; and while it's [loud] the screen, so
     * it goes off only by the power button (which Android lets win over this lock). A lock and not
     * only the alert screen's own flag, because that one ends when another app is opened. It lights
     * up nothing by itself and lets the screen dim.
     */
    @Suppress("DEPRECATION") // the screen lock's replacement is that flag
    private fun keepAwake() {
        val pm = getSystemService(PowerManager::class.java)!!
        fun hold(level: Int, old: PowerManager.WakeLock?): PowerManager.WakeLock {
            val lock = pm.newWakeLock(level, "EwBrother:alert")
            lock.setReferenceCounted(false)
            lock.acquire(RING_MS + 60_000L)
            if (old?.isHeld == true) old.release()
            return lock
        }
        wake = hold(PowerManager.PARTIAL_WAKE_LOCK, wake)
        if (loud) screen = hold(PowerManager.SCREEN_DIM_WAKE_LOCK, screen)
    }

    /** Sound and vibration. */
    private fun ring() {
        val on = loud
        loud = true
        keepAwake()
        if (on) return
        loudSince = SystemClock.elapsedRealtime()
        val am = getSystemService(AudioManager::class.java)!!
        volume = am.getStreamVolume(AudioManager.STREAM_ALARM)
        // Music pauses. Whatever another app then does with the focus, the alert plays on; and
        // Android doesn't turn it down for a navigation voice, because of WillPauseWhenDucked.
        val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
            .setAudioAttributes(ALARM)
            .setWillPauseWhenDucked(true)
            .setOnAudioFocusChangeListener({ }, main)
            .build()
        am.requestAudioFocus(req) // not needed to play: it's refused during a call
        focus = req
        player = startSound()
        vibrate(ALARM)
    }

    /** The app's sound; if it can't play, the phone's alarm sound, then its ringtone. */
    private fun startSound(): MediaPlayer? = listOfNotNull(
        Notifier.rawSound(this, "alert_sound"),
        RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM),
        RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE),
    ).firstNotNullOfOrNull { play(it, ALARM) }

    /** [p] broke while ringing (e.g. Android's sound service restarted): start over. */
    private fun soundBroke(p: MediaPlayer) {
        main.postDelayed({
            if (player === p) {
                p.release()
                player = startSound()
            }
        }, 500)
    }

    private fun play(uri: Uri, attrs: AudioAttributes): MediaPlayer? {
        val p = MediaPlayer()
        return try {
            p.setOnErrorListener { broken, _, _ ->
                soundBroke(broken)
                true
            }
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

    /** Everything off. */
    private fun quiet() {
        hush()
        wake?.let { if (it.isHeld) it.release() }
        wake = null
    }

    /** Sound and vibration off, and the screen may go off by itself again. */
    private fun hush() {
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
        screen?.let { if (it.isHeld) it.release() }
        screen = null
        AlertActivity.ringingChanged()
    }

    /**
     * The alert screen was left with Home or for another app: the alert pops up as a notification,
     * so its buttons stay at hand. Not over a call, and not over the lock screen, which shows the
     * notification anyway.
     */
    private fun popUp() {
        if (!loud || !getSystemService(PowerManager::class.java)!!.isInteractive) return
        if (getSystemService(KeyguardManager::class.java)!!.isKeyguardLocked) return
        if (getSystemService(AudioManager::class.java)!!.mode != AudioManager.MODE_NORMAL) return
        rings.keys.lastOrNull { it !in silenced }?.let { post(it, fresh = true) }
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
        private const val EXTRA_LOOK = "look"

        private val ALARM: AudioAttributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

        /**
         * Rings this long unanswered, then snoozes itself (Snooze 10 min) and rings again. Also
         * how long the power button silences it.
         */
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

        /**
         * [id]'s notification was swiped away (Android 14+ allows it while the phone is unlocked).
         * Ringing: it comes back, the sound never stopped. Silenced or not rung here: snoozed. Any thread.
         */
        fun swiped(ctx: Context, id: Long) {
            main.post {
                val s = instance
                if (s != null && id in s.rings && id !in s.silenced) {
                    s.post(id, fresh = true)
                } else {
                    answer(ctx, ActionReceiver.ACTION_ALERT_SNOOZE, id)
                }
            }
        }

        private fun answer(ctx: Context, action: String, id: Long) = ctx.sendBroadcast(
            Intent(ctx, ActionReceiver::class.java).setAction(action).putExtra(ActionReceiver.EXTRA_ID, id)
        )

        /** The alert screen was left without an answer. Main thread. */
        fun screenLeft() {
            instance?.popUp()
        }

        /** Whether the sound is on. Main thread. */
        fun isLoud(): Boolean = instance?.loud == true

        /** When [id], silenced by the power button, rings again; null if it isn't silenced. Main thread. */
        fun ringsAgainAt(id: Long): Long? = instance?.silenced?.get(id)

        /** The newest ringing alert other than [except]; null if none (or the service isn't running). Main thread. */
        fun newest(except: Long? = null): Ring? = instance?.rings?.values?.lastOrNull { it.id != except }

        /** Whether [id] is ringing; null when the service isn't running (a backup notification may be). Main thread. */
        fun isRinging(id: Long): Boolean? = instance?.let { id in it.rings }
    }
}
