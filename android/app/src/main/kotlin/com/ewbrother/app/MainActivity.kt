package com.ewbrother.app

import android.Manifest
import android.app.AlarmManager
import android.app.AlertDialog
import android.app.NotificationManager
import android.content.ActivityNotFoundException
import android.content.ComponentName
import android.content.Intent
import android.database.sqlite.SQLiteDatabase
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.util.Log
import com.ewbrother.app.data.EwDatabase
import com.ewbrother.app.data.Keys
import com.ewbrother.app.data.Store
import com.ewbrother.app.notify.AlarmScheduler
import com.ewbrother.app.notify.AlertActivity
import com.ewbrother.app.notify.AlertService
import com.ewbrother.app.notify.FocusTimer
import com.ewbrother.app.notify.Notifier
import com.ewbrother.app.service.EwAccessibilityService
import com.ewbrother.app.usage.UsageReader
import com.ewbrother.app.widget.TodayWidget
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.InputStream

/**
 * Flutter <-> native bridge on channel "ew/native".
 * Method names MUST match lib/core/native_bridge.dart.
 */
class MainActivity : FlutterActivity() {

    private val main = Handler(Looper.getMainLooper())
    private var pendingBackup: MethodChannel.Result? = null

    /** Tonight page: where the phone points and where it is. */
    private var sky: SkySense? = null
    private var pendingPlace: MethodChannel.Result? = null

    /** Opening the app asks for what alerts need: Android's notification question first, then [askAlertAccess]. */
    private var askAccessNext = false
    private var accessDialog: AlertDialog? = null

    /** A request from outside (widget "+"), collected by Flutter with "takeLaunchAction". */
    private var launchAction: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) {
            takeLaunchIntent(intent)
            if (askNotifications()) askAccessNext = true else askAlertAccess()
        }
        // After an app update the launcher still holds the old widget, which points at the old
        // build's view ids and shows "Can't load widget", and alarms may be gone. The update
        // broadcast that would fix both can be blocked (HyperOS without Autostart), so opening
        // the app redraws the widget and reschedules every reminder too.
        val app = applicationContext
        Store.runIo {
            TodayWidget.updateAll(app)
            AlarmScheduler.scheduleAll(app)
        }
    }

    override fun onDestroy() {
        accessDialog?.dismiss()
        accessDialog = null
        super.onDestroy()
    }

    override fun onResume() {
        super.onResume()
        // An alert is ringing and no notification can show it (notifications off): its screen.
        val ringing = AlertService.newest() ?: return
        if (!Notifier.alertsShown(this)) startActivity(AlertActivity.intent(this, ringing))
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        // App already open: tell Flutter now (on a cold start it asks once its UI is up).
        if (takeLaunchIntent(intent)) notifyFlutter("launchAction")
    }

    private fun takeLaunchIntent(i: Intent?): Boolean {
        if (i == null) return false
        val action = when (i.action) {
            ACTION_ADD_TASK -> "addTask"
            ACTION_OPEN_TASKS -> "openTasks"
            ACTION_OPEN_HABITS -> "openHabits"
            ACTION_OPEN_REVIEW -> "openReview"
            ACTION_OPEN_FOCUS -> "openFocus"
            ACTION_OPEN_TONIGHT -> "openTonight"
            ACTION_OPEN_LAST -> "openLast"
            ACTION_OPEN_LETTERS -> "openLetters"
            else -> return false
        }
        // Reopened from Recents: the old widget intent comes back; don't act on it again.
        if ((i.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0) return false
        launchAction = action
        return true
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        ch.setMethodCallHandler { call, result -> handle(call, result) }
        channel = ch
        sky = SkySense(this).also { EventChannel(flutterEngine.dartExecutor.binaryMessenger, SKY_CHANNEL).setStreamHandler(it) }
        Notifier.ensureChannels(this)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel = null
        sky?.stop()
        sky = null
        GameSounds.release()
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "dbPath" -> {
                // Opening through the helper runs schema creation/migrations first.
                result.success(EwDatabase.get(this).writableDatabase.path)
            }
            "permissions" -> result.success(permissions())
            "loadSounds" -> {
                GameSounds.load(applicationContext)
                result.success(true)
            }
            "playSound" -> {
                GameSounds.play(applicationContext, call.argument<String>("name").orEmpty(), (call.argument<Number>("rate") ?: 1).toFloat())
                result.success(true)
            }
            "takeLaunchAction" -> {
                result.success(launchAction)
                launchAction = null
            }
            "locate" -> locate(call.argument<Boolean>("ask") == true, result)
            "openAccessibility" -> result.success(open(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)))
            "openUsageAccess" -> result.success(open(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS)))
            "requestNotifications" -> {
                if (Build.VERSION.SDK_INT >= 33 && !Notifier.canPost(this)) {
                    val prefs = getSharedPreferences("perm", MODE_PRIVATE)
                    val asked = prefs.getBoolean("notif_asked", false)
                    if (asked && !shouldShowRequestPermissionRationale(Manifest.permission.POST_NOTIFICATIONS)) {
                        // Denied twice: Android no longer shows the dialog, so open the app's notification settings.
                        val settings = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                        if (!open(settings)) open(appDetails())
                    } else {
                        prefs.edit().putBoolean("notif_asked", true).apply()
                        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIF)
                    }
                }
                result.success(true)
            }
            "openNotificationSettings" -> {
                val settings = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                result.success(open(settings) || open(appDetails()))
            }
            "openFullScreen" -> result.success(openFullScreen())
            "openAlertChannel" -> { // the Alerts channel's page (turned off or down to no pop-up)
                val page = Intent(Settings.ACTION_CHANNEL_NOTIFICATION_SETTINGS)
                    .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                    .putExtra(Settings.EXTRA_CHANNEL_ID, Notifier.CH_ALARM)
                result.success(open(page) || open(appDetails()))
            }
            "openExactAlarms" -> { // Android 12 only: "Alarms & reminders" (13+ can't turn it off)
                result.success(
                    (Build.VERSION.SDK_INT >= 31 && open(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, Uri.parse("package:$packageName")))) ||
                        open(appDetails())
                )
            }
            "raiseAlarmVolume" -> { // one step up, with the phone's volume slider shown
                try {
                    getSystemService(AudioManager::class.java)!!
                        .adjustStreamVolume(AudioManager.STREAM_ALARM, AudioManager.ADJUST_RAISE, AudioManager.FLAG_SHOW_UI)
                } catch (e: Exception) {
                    Log.w("EwBrother", "alarm volume not changed", e)
                }
                result.success(true)
            }
            "deviceFamily" -> result.success(Oem.family)
            "openBattery" -> {
                // "unrestricted": Android's one-tap "allow" dialog while still restricted.
                // Otherwise (or "saver"): the page where you pick the mode yourself: the maker's own
                // battery page if it has one (Xiaomi), else App info, where Battery has
                // Unrestricted / Optimized on stock Android, Samsung and most others.
                val mode = call.argument<String>("mode") ?: "unrestricted"
                val pm = getSystemService(PowerManager::class.java)!!
                val direct = Intent(
                    Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                    Uri.parse("package:$packageName"),
                )
                val opened = (mode == "unrestricted" && !pm.isIgnoringBatteryOptimizations(packageName) && open(direct)) ||
                    Oem.batteryPages(packageName, "Ew Brother Ew").any { open(it) } ||
                    open(appDetails()) ||
                    open(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                result.success(opened)
            }
            "openAutostart" -> {
                result.success(Oem.autostartPages().any { open(it) } || open(appDetails()))
            }
            "openOtherPermissions" -> { // Xiaomi: lock screen and background pop-ups, for alerts
                result.success(Oem.otherPermissionPages(packageName).any { open(it) } || open(appDetails()))
            }
            "openAppDetails" -> result.success(open(appDetails()))
            "settingsChanged" -> {
                EwAccessibilityService.reloadFromAnyThread()
                Store.runIo {
                    AlarmScheduler.scheduleAll(this)
                    Notifier.refreshStatus(this)
                    TodayWidget.updateAll(this)
                }
                result.success(true)
            }
            "dataChanged" -> {
                Store.runIo {
                    // A task finished or deleted in the app: take down its reminder if it's showing.
                    val store = Store(this)
                    Store.jsonList(store.get(Keys.ALARM_TASK_IDS)).mapNotNull { it.toLongOrNull() }.forEach { id ->
                        val t = store.taskReminder(id)
                        if (t == null || t.done) Notifier.cancel(this, Notifier.ID_TASK_BASE + id.toInt())
                    }
                    // A habit done for today, paused or deleted in the app: take down its reminder too.
                    val due = store.habitsToday(store.today()).associateBy { it.id }
                    Store.jsonList(store.get(Keys.ALARM_HABIT_IDS)).mapNotNull { it.toLongOrNull() }.forEach { id ->
                        if (due[id]?.done != false) Notifier.cancel(this, Notifier.ID_HABIT_BASE + id.toInt())
                    }
                    TodayWidget.updateAll(this)
                    AlarmScheduler.scheduleAll(this)
                }
                result.success(true)
            }
            // Focus timer: answered once done, so the app reads the new state right after.
            "focusStart" -> {
                val minutes = (call.argument<Number>("minutes") ?: 25).toInt()
                val taskId = call.argument<Number>("taskId")?.toLong()
                onIo(result) { FocusTimer.start(applicationContext, minutes, taskId) }
            }
            "focusBreak" -> onIo(result) { FocusTimer.startBreak(applicationContext) }
            "focusStop" -> onIo(result) { FocusTimer.stop(applicationContext) }
            "focusCheck" -> onIo(result) { FocusTimer.check(applicationContext) }
            "usage" -> {
                val start = (call.argument<Number>("start") ?: 0).toLong()
                val end = (call.argument<Number>("end") ?: System.currentTimeMillis()).toLong()
                Thread {
                    val list = try {
                        UsageReader.foreground(this, start, end)
                    } catch (e: Exception) {
                        emptyList()
                    }
                    main.post { result.success(list) }
                }.start()
            }
            "launchableApps" -> {
                Thread {
                    val list = try {
                        UsageReader.launchableApps(this)
                    } catch (e: Exception) {
                        emptyList()
                    }
                    main.post { result.success(list) }
                }.start()
            }
            "detectionLog" -> result.success(EwAccessibilityService.instance?.detectionLog() ?: emptyList<String>())
            "debugLog" -> result.success(EwAccessibilityService.instance?.debugLog() ?: emptyList<String>())
            "previewPause" -> {
                val svc = EwAccessibilityService.instance
                svc?.previewPause()
                result.success(svc != null)
            }
            "exportBackup" -> {
                val name = call.argument<String>("fileName") ?: "ew-brother-backup.db"
                val i = Intent(Intent.ACTION_CREATE_DOCUMENT)
                    .addCategory(Intent.CATEGORY_OPENABLE)
                    .setType("application/octet-stream")
                    .putExtra(Intent.EXTRA_TITLE, name)
                startForBackup(i, REQ_EXPORT, result)
            }
            "importBackup" -> {
                val i = Intent(Intent.ACTION_OPEN_DOCUMENT)
                    .addCategory(Intent.CATEGORY_OPENABLE)
                    .setType("*/*")
                startForBackup(i, REQ_IMPORT, result)
            }
            else -> result.notImplemented()
        }
    }

    /** Runs [block] on the IO thread, then answers Flutter (also when it failed; that is logged). */
    private fun onIo(result: MethodChannel.Result, block: () -> Unit) = Store.runIo {
        try {
            block()
        } finally {
            main.post { result.success(true) }
        }
    }

    // ---------------------------------------------------------------- permissions

    /**
     * Notifications off on Android 13+: show the system "Allow notifications?" dialog on every
     * app open. After two "Don't allow" taps Android stops showing it by itself, so this never
     * nags; the Permissions screen then opens the settings page instead. Returns whether it asked.
     */
    private fun askNotifications(): Boolean {
        if (Build.VERSION.SDK_INT < 33 || Notifier.canPost(this)) return false
        getSharedPreferences("perm", MODE_PRIVATE).edit().putBoolean("notif_asked", true).apply()
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIF)
        return true
    }

    /**
     * Android 14+ with "Full screen notifications" off: asked on every app open. Android has no
     * question of its own for this one, only a settings page with a switch, so a system-style
     * dialog explains it and opens that page.
     */
    private fun askAlertAccess() {
        if (mayFillScreen() || isFinishing || accessDialog != null) return
        accessDialog = AlertDialog.Builder(this, android.R.style.Theme_DeviceDefault_Dialog_Alert)
            .setTitle("Allow full screen alerts?")
            .setMessage(
                "When the phone is locked, an alert opens full screen with its Done and Snooze buttons. " +
                    "Android asks for this on its own page: turn the switch on there, then come back.",
            )
            .setPositiveButton("Allow") { _, _ -> openFullScreen() }
            .setNegativeButton("Not now", null)
            .setOnDismissListener { accessDialog = null }
            .show()
    }

    private fun mayFillScreen(): Boolean =
        Build.VERSION.SDK_INT < 34 || getSystemService(NotificationManager::class.java)!!.canUseFullScreenIntent()

    /** Android 14+: the "Full screen notifications" page, for alerts. */
    private fun openFullScreen(): Boolean {
        val page = Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, Uri.parse("package:$packageName"))
        return (Build.VERSION.SDK_INT >= 34 && open(page)) || open(appDetails())
    }

    private fun permissions(): Map<String, Boolean> {
        val pm = getSystemService(PowerManager::class.java)!!
        return mapOf(
            "accessibility" to accessibilityEnabled(),
            "serviceRunning" to (EwAccessibilityService.instance != null),
            "usage" to UsageReader.hasAccess(this),
            "notifications" to Notifier.canPost(this),
            "battery" to pm.isIgnoringBatteryOptimizations(packageName),
            // Alerts full screen when locked (asked for on Android 14+ only).
            "fullScreen" to mayFillScreen(),
            // Alert notifications can pop up: notifications on and the Alerts channel not turned down.
            "alertNotifications" to Notifier.alertsShown(this),
            // Alerts on time: always on Android 13+ (USE_EXACT_ALARM); can be turned off on 12.
            "exactAlarms" to (Build.VERSION.SDK_INT < 31 || getSystemService(AlarmManager::class.java)!!.canScheduleExactAlarms()),
            // Alerts ring at alarm volume.
            "alarmVolume" to (getSystemService(AudioManager::class.java)!!.getStreamVolume(AudioManager.STREAM_ALARM) > 0),
        )
    }

    private fun accessibilityEnabled(): Boolean {
        val enabled = Settings.Secure.getString(contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES) ?: ""
        return enabled.split(':').any {
            val cn = ComponentName.unflattenFromString(it)
            cn != null && cn.packageName == packageName && cn.className == EwAccessibilityService::class.java.name
        }
    }

    private fun appDetails() =
        Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:$packageName"))

    private fun open(intent: Intent): Boolean = try {
        startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        true
    } catch (e: ActivityNotFoundException) {
        false
    } catch (e: SecurityException) {
        false
    } catch (e: Exception) {
        false // a maker's settings page that exists but refuses this intent: try the next one
    }

    // ---------------------------------------------------------------- backup (F13)

    private fun startForBackup(intent: Intent, request: Int, result: MethodChannel.Result) {
        if (pendingBackup != null) {
            result.error("busy", "A backup is already in progress", null)
            return
        }
        pendingBackup = result
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(intent, request)
        } catch (e: ActivityNotFoundException) {
            pendingBackup = null
            result.error("no_picker", "No file picker found", null)
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        // Flutter refreshes the permission list on this event.
        if (requestCode == REQ_NOTIF) {
            notifyFlutter("serviceChanged")
            if (askAccessNext) askAlertAccess()
            askAccessNext = false
        }
        if (requestCode == REQ_PLACE) {
            val result = pendingPlace ?: return
            pendingPlace = null
            locate(false, result)
        }
    }

    /**
     * About where the phone is, for the Tonight page. [ask]: show Android's question if it isn't
     * allowed yet; refused for good, the app's settings page opens instead.
     */
    private fun locate(ask: Boolean, result: MethodChannel.Result) {
        val sense = sky
        if (sense != null && sense.mayLocate()) {
            sense.locate { result.success(it) }
            return
        }
        if (!ask || pendingPlace != null) {
            result.success(mapOf("status" to "denied"))
            return
        }
        val prefs = getSharedPreferences("perm", MODE_PRIVATE)
        val permission = Manifest.permission.ACCESS_COARSE_LOCATION
        if (prefs.getBoolean("place_asked", false) && !shouldShowRequestPermissionRationale(permission)) {
            open(appDetails())
            result.success(mapOf("status" to "denied"))
            return
        }
        prefs.edit().putBoolean("place_asked", true).apply()
        pendingPlace = result
        requestPermissions(arrayOf(permission), REQ_PLACE)
    }

    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQ_EXPORT && requestCode != REQ_IMPORT) return
        val result = pendingBackup ?: return
        pendingBackup = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) {
            result.success("cancelled")
            return
        }
        Thread {
            val outcome = try {
                if (requestCode == REQ_EXPORT) exportTo(uri) else importFrom(uri)
            } catch (e: Exception) {
                "error: ${e.message}"
            }
            main.post { result.success(outcome) }
        }.start()
    }

    private fun exportTo(uri: Uri): String {
        // On the IO thread: no reel write can land while the file is being copied.
        return Store.callIo {
            if (!Store(this).checkpoint()) return@callIo "error: the database is busy, try again in a moment"
            val dbFile = getDatabasePath(EwDatabase.NAME)
            val out = contentResolver.openOutputStream(uri) ?: return@callIo "error: cannot write file"
            out.use { o -> dbFile.inputStream().use { it.copyTo(o) } }
            "ok"
        }
    }

    private fun importFrom(uri: Uri): String {
        val tmp = File(cacheDir, "import.db")
        SQLiteDatabase.deleteDatabase(tmp) // also removes any -wal/-shm left from an earlier try
        val input = contentResolver.openInputStream(uri) ?: return "error: cannot read file"
        input.use { i ->
            // Check the header before copying anything, and cap the size.
            val header = ByteArray(16)
            if (readFully(i, header) < 16 || String(header, 0, 15, Charsets.US_ASCII) != "SQLite format 3") {
                return "error: $NOT_A_BACKUP"
            }
            tmp.outputStream().use { o ->
                o.write(header)
                val buf = ByteArray(64 * 1024)
                var total = header.size.toLong()
                while (true) {
                    val n = i.read(buf)
                    if (n < 0) break
                    total += n
                    if (total > MAX_BACKUP_BYTES) {
                        o.close()
                        SQLiteDatabase.deleteDatabase(tmp)
                        return "error: the file is too big to be a backup"
                    }
                    o.write(buf, 0, n)
                }
            }
        }

        val problem = validateBackup(tmp)
        if (problem != null) {
            SQLiteDatabase.deleteDatabase(tmp)
            return "error: $problem"
        }

        // Swap on the single IO thread so no queued reel write lands in the wrong file.
        // replaceWith keeps the current data and puts it back if the new file won't open.
        val swapped = Store.callIo { EwDatabase.replaceWith(this, tmp) }
        SQLiteDatabase.deleteDatabase(tmp)
        if (!swapped) return "error: the backup could not be opened. Your data was not changed."

        EwAccessibilityService.reloadFromAnyThread(full = true)
        Store.runIo {
            AlarmScheduler.scheduleAll(this)
            TodayWidget.updateAll(this)
        }
        return "ok"
    }

    /** null when [file] is a healthy backup from this or an older app version, else the reason. */
    private fun validateBackup(file: File): String? {
        try {
            SQLiteDatabase.openDatabase(file.path, null, SQLiteDatabase.OPEN_READWRITE).use { db ->
                val version = db.version
                if (version < 1) return NOT_A_BACKUP
                if (version > EwDatabase.VERSION) return "this backup is from a newer app version. Update the app first."
                val check = db.rawQuery("PRAGMA quick_check", null).use { c ->
                    if (c.moveToFirst()) c.getString(0) else ""
                }
                if (check != "ok") return "the backup file is damaged"

                val tables = HashSet<String>()
                var unexpected = false
                db.rawQuery("SELECT type, name FROM sqlite_master", null).use { c ->
                    while (c.moveToNext()) {
                        val type = c.getString(0)
                        val name = c.getString(1)
                        when (type) {
                            "table" -> tables.add(name)
                            "trigger" -> if (name !in EwDatabase.KNOWN_TRIGGERS) unexpected = true
                            "view" -> unexpected = true
                        }
                    }
                }
                if (!tables.containsAll(EwDatabase.REQUIRED_TABLES)) return NOT_A_BACKUP
                // A backup we made never contains other triggers or views; refuse anything that does.
                if (unexpected) return "the backup contains database code this app didn't create"
            }
        } catch (e: Exception) {
            return NOT_A_BACKUP
        }
        return null
    }

    private fun readFully(input: InputStream, buf: ByteArray): Int {
        var off = 0
        while (off < buf.size) {
            val n = input.read(buf, off, buf.size - off)
            if (n < 0) break
            off += n
        }
        return off
    }

    companion object {
        private const val CHANNEL = "ew/native"
        private const val SKY_CHANNEL = "ew/sky"

        /** Widget "+": open on Tasks with the New task form. */
        const val ACTION_ADD_TASK = "com.ewbrother.app.ADD_TASK"

        /** Widget section titles: open on that tab. */
        const val ACTION_OPEN_TASKS = "com.ewbrother.app.OPEN_TASKS"
        const val ACTION_OPEN_HABITS = "com.ewbrother.app.OPEN_HABITS"

        /** The Sunday summary notification: opens the week's review screen. */
        const val ACTION_OPEN_REVIEW = "com.ewbrother.app.OPEN_REVIEW"

        /** Focus timer notifications, the Focus tile and the app shortcut (res/xml/shortcuts.xml). */
        const val ACTION_OPEN_FOCUS = "com.ewbrother.app.OPEN_FOCUS"

        /** The reminder set on the Tonight page. */
        const val ACTION_OPEN_TONIGHT = "com.ewbrother.app.OPEN_TONIGHT"

        /** The morning's news of the Last time and Letters pages. */
        const val ACTION_OPEN_LAST = "com.ewbrother.app.OPEN_LAST"
        const val ACTION_OPEN_LETTERS = "com.ewbrother.app.OPEN_LETTERS"
        private const val REQ_EXPORT = 41
        private const val REQ_IMPORT = 42
        private const val REQ_NOTIF = 7
        private const val REQ_PLACE = 8
        private const val MAX_BACKUP_BYTES = 200L * 1024 * 1024
        private const val NOT_A_BACKUP = "not an Ew Brother Ew backup"

        @Volatile
        private var channel: MethodChannel? = null

        /** Tell the Flutter UI something changed (safe from any thread; no-op if UI is closed). */
        fun notifyFlutter(method: String) {
            Handler(Looper.getMainLooper()).post {
                try {
                    channel?.invokeMethod(method, null)
                } catch (ignored: Exception) {
                }
            }
        }
    }
}
