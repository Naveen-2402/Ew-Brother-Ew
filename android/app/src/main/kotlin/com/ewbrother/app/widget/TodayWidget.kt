package com.ewbrother.app.widget

import android.annotation.TargetApi
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RectF
import android.graphics.Typeface
import android.text.SpannableString
import android.text.Spanned
import android.text.style.StrikethroughSpan
import android.os.Build
import android.os.Bundle
import android.os.Looper
import android.util.SizeF
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import com.ewbrother.app.MainActivity
import com.ewbrother.app.R
import com.ewbrother.app.art.GardenArt
import com.ewbrother.app.art.LakeArt
import com.ewbrother.app.art.NightArt
import com.ewbrother.app.data.Keys
import com.ewbrother.app.data.LogicalDay
import com.ewbrother.app.data.Store
import com.ewbrother.app.notify.ActionReceiver
import com.ewbrother.app.notify.Notifier
import com.ewbrother.app.overlay.OverlayStyle
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sqrt

/**
 * F7: home screen widget: the village at night. Reels today are a moon that fills up toward the limit
 * (cream, amber past 60%, red past 85%, the floating counter's steps). The village stands on a meadow
 * that goes on down to the last row. Each habit is a plant in it, the same one as in the app's garden:
 * a sprout until it's done, then in full bloom (habits done several times a day grow step by step,
 * with − and +), and the village lights up with them. The top tasks are rows. Tap a task or habit to
 * tick it, tap again to untick. The section titles open the Habits and Tasks tabs, + adds a task, the
 * moon opens the app. The pictures are painted as bitmaps (art/NightArt.kt, art/GardenArt.kt);
 * nothing on the widget moves.
 *
 * There is a second one in the launcher's list, [LakeWidget]: the same widget as another [Look].
 *
 * Three layouts by size: small (moon only), medium (moon, 2 tasks, 2 habits, +) and large
 * (up to 4 habits in 2 columns, then tasks in the rows left: 4 rows in all). Android 12+
 * switches between them by itself; older versions pick one from the size the launcher reports,
 * again on every resize. On Android 12+ the large one scrolls instead: habits (1 or 2 rows high)
 * and tasks (the rest) are lists, so all of them can be reached (widget_today_scroll.xml).
 */
open class TodayWidget : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        refreshAsync(context)
    }

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) {
        refreshAsync(context) // resized: pick the layout for the new size
    }

    private fun refreshAsync(context: Context) {
        val ctx = context.applicationContext
        val pending = goAsync()
        Store.runIo {
            try {
                updateAll(ctx)
            } finally {
                pending.finish()
            }
        }
    }

    private enum class Size(val layout: Int, val tasks: Int, val habits: Int) {
        SMALL(R.layout.widget_today_small, 0, 0),
        MEDIUM(R.layout.widget_today_medium, 2, 2),
        LARGE(R.layout.widget_today, 4, 4),
    }

    private class Data(
        val reels: Int,
        val instagram: Int,
        val youtube: Int,
        val ringMax: Int,
        val limitOn: Boolean,
        val tasks: List<Store.WidgetTask>,
        val tasksLeft: Int,
        val habits: List<Store.HabitItem>,
    )

    /** The widgets to choose from: [head] colours the titles, [dim] what is done. */
    private enum class Look(val provider: Class<out TodayWidget>, val head: Int, val dim: Int) {
        /** The village on a meadow, habits are plants. */
        GARDEN(TodayWidget::class.java, Color.parseColor("#BFE3C4"), Color.parseColor("#9CBCB0")),

        /** The village by a moonlit lake, habits are windows. */
        LAKE(LakeWidget::class.java, Color.parseColor("#BCD0FF"), Color.parseColor("#9DB0D6")),
    }

    /** Sets a tap: fixed rows get their own broadcast, list rows a fill-in for the list's template. */
    private fun interface Tap {
        fun set(v: RemoteViews, view: Int, action: String, id: Long, request: Int)
    }

    companion object {
        // (row, icon, text) and (cell, tick, text, minus, plus), in screen order.
        // Medium has no minus and plus.
        private val TASK_IDS = arrayOf(
            intArrayOf(R.id.w_task1, R.id.w_task1_icon, R.id.w_task1_text),
            intArrayOf(R.id.w_task2, R.id.w_task2_icon, R.id.w_task2_text),
            intArrayOf(R.id.w_task3, R.id.w_task3_icon, R.id.w_task3_text),
            intArrayOf(R.id.w_task4, R.id.w_task4_icon, R.id.w_task4_text),
        )
        private val HABIT_IDS = arrayOf(
            intArrayOf(R.id.w_habit1, R.id.w_habit1_tick, R.id.w_habit1_text, R.id.w_habit1_minus, R.id.w_habit1_plus),
            intArrayOf(R.id.w_habit2, R.id.w_habit2_tick, R.id.w_habit2_text, R.id.w_habit2_minus, R.id.w_habit2_plus),
            intArrayOf(R.id.w_habit3, R.id.w_habit3_tick, R.id.w_habit3_text, R.id.w_habit3_minus, R.id.w_habit3_plus),
            intArrayOf(R.id.w_habit4, R.id.w_habit4_tick, R.id.w_habit4_text, R.id.w_habit4_minus, R.id.w_habit4_plus),
        )
        // Rows of the scrolling lists (widget_item_task.xml, widget_item_habit.xml).
        private val TASK_ITEM_IDS = intArrayOf(R.id.w_item, R.id.w_item_icon, R.id.w_item_text)
        private val HABIT_ITEM_IDS = intArrayOf(R.id.w_item, R.id.w_item_icon, R.id.w_item_text, R.id.w_item_minus, R.id.w_item_plus)

        /** Most tasks and habits loaded for the lists (keeps the widget update small). */
        private const val LIST_MAX = 20

        // Activity requests (Notifier.openApp uses 1).
        private const val REQ_ADD_TASK = 2
        private const val REQ_OPEN_TASKS = 3
        private const val REQ_OPEN_HABITS = 4

        // Broadcast requests: fixed rows 3000+ (tasks), 3100+ / 3200+ / 3300+ (habit, −, +).
        private const val REQ_LIST_TEMPLATE = 3400

        // Text in every look (the layouts have it as meadow_ink in colors.xml).
        private val INK = Color.parseColor("#EEF6EA")
        private val WARM = Color.parseColor("#FFD98A")
        private val DONE = Color.parseColor("#A6E38E")

        private val TRACK = Color.parseColor("#33283F") // surface_high

        // Below these sizes (dp) the smaller layouts are used.
        private const val MEDIUM_MIN_WIDTH = 200f
        private const val LARGE_MIN_HEIGHT = 260f

        /** Height of the picture behind the large widget's header (w_scene in widget_today*.xml). */
        private const val LARGE_STRIP = 70

        /** The meadow or lake of the large widget starts this much higher than the strip ends (w_meadow's top margin). */
        private const val SLOPE = 10

        @Volatile
        private var lastPush = 0L

        /** Cheap enough to call after every change; reel-count pushes are throttled to 1 per 3 s. */
        fun updateAll(ctx: Context, throttled: Boolean = false) {
            // Painting the village takes a moment: never on the main thread.
            if (Looper.myLooper() == Looper.getMainLooper()) {
                val app = ctx.applicationContext
                Store.runIo { updateAll(app, throttled) }
                return
            }
            val now = System.currentTimeMillis()
            if (throttled && now - lastPush < 3000) return
            lastPush = now
            val manager = AppWidgetManager.getInstance(ctx)
            val placed = Look.entries.flatMap { look ->
                manager.getAppWidgetIds(ComponentName(ctx, look.provider)).map { look to it }
            }
            if (placed.isEmpty()) return
            val data = load(ctx)
            for ((look, id) in placed) manager.updateAppWidget(id, viewsFor(ctx, manager, id, data, look))
        }

        private fun load(ctx: Context): Data {
            val store = Store(ctx)
            val settings = store.settings()
            val today = store.today() // applies a pending "day starts at" hour first, like the app
            val dayStart = LogicalDay.startOf(today, store.resetHour())
            store.rolloverTasks(dayStart)

            val counts = store.dailyCounts(today)
            val instagram = counts["instagram"]?.get(0) ?: 0
            val youtube = counts["youtube"]?.get(0) ?: 0
            val limitOn = settings[Keys.LIMIT_ON] == "1"
            val limit = Store.limit(settings, today)
            return Data(
                reels = counts.values.sumOf { it[0] },
                instagram = instagram,
                youtube = youtube,
                // Same as the floating counter: without a hard limit the ring fills toward 100.
                ringMax = if (limitOn) limit else 100,
                limitOn = limitOn,
                tasks = store.widgetTasks(LIST_MAX, today, dayStart),
                tasksLeft = store.tasksLeft(today),
                habits = store.habitsToday(today),
            )
        }

        private fun viewsFor(ctx: Context, manager: AppWidgetManager, id: Int, d: Data, look: Look): RemoteViews {
            // Portrait size: narrowest width, tallest height. 0 = launcher didn't say: use the default.
            val o = manager.getAppWidgetOptions(id)
            val w = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
            val h = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                // The launcher shows the biggest layout that fits the widget's current size.
                return RemoteViews(
                    mapOf(
                        SizeF(100f, 100f) to build(ctx, look, Size.SMALL, d, w, h),
                        SizeF(MEDIUM_MIN_WIDTH, 100f) to build(ctx, look, Size.MEDIUM, d, w, h),
                        SizeF(MEDIUM_MIN_WIDTH, LARGE_MIN_HEIGHT) to build(ctx, look, Size.LARGE, d, w, h),
                    )
                )
            }
            val size = when {
                w <= 0 || h <= 0 -> Size.LARGE
                w < MEDIUM_MIN_WIDTH -> Size.SMALL
                h < LARGE_MIN_HEIGHT -> Size.MEDIUM
                else -> Size.LARGE
            }
            return build(ctx, look, size, d, w, h)
        }

        /** [w] x [h] dp: the widget's size on the home screen (0 = unknown), for the picture. */
        private fun build(ctx: Context, look: Look, size: Size, d: Data, w: Int, h: Int): RemoteViews {
            // Lists in a widget need RemoteCollectionItems (Android 12+); older versions keep the fixed rows.
            val scroll = size == Size.LARGE && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S
            val v = RemoteViews(ctx.packageName, if (scroll) R.layout.widget_today_scroll else size.layout)
            if (size != Size.LARGE) {
                v.setImageViewBitmap(R.id.w_scene, scene(ctx, look, size, w, h, d))
            } else if (look == Look.LAKE) {
                val (village, lake) = lakeBitmaps(ctx, w, h, d)
                v.setImageViewBitmap(R.id.w_scene, village)
                v.setImageViewBitmap(R.id.w_meadow, lake)
            } else {
                v.setImageViewBitmap(R.id.w_scene, scene(ctx, look, size, w, h, d))
                v.setImageViewBitmap(R.id.w_meadow, meadowBitmap(ctx, w, h))
            }
            v.setImageViewBitmap(R.id.w_ring, moonBitmap(ctx, d, caption = size != Size.LARGE))
            v.setContentDescription(R.id.w_ring, "${d.reels} reels today. Opens the app.")
            v.setOnClickPendingIntent(R.id.w_header, Notifier.openApp(ctx))
            v.setTextViewText(
                R.id.w_split,
                if (size == Size.LARGE) "Instagram ${d.instagram} · YouTube ${d.youtube}" else "IG ${d.instagram} · YT ${d.youtube}",
            )
            if (size == Size.SMALL) return v

            v.setOnClickPendingIntent(R.id.w_add, openIntent(ctx, MainActivity.ACTION_ADD_TASK, REQ_ADD_TASK))

            if (size == Size.LARGE) {
                // The moon is too small here for words, so the limit stands next to it.
                v.setTextViewText(R.id.w_title, if (d.limitOn) "Today · limit ${d.ringMax}" else "Today")
                val habitsHead = if (d.habits.isEmpty()) View.GONE else View.VISIBLE
                v.setViewVisibility(R.id.w_habits_head, habitsHead)
                v.setViewVisibility(R.id.w_habits, habitsHead)
                v.setTextViewText(R.id.w_habits_head, "Habits · ${d.habits.count { it.done }} of ${d.habits.size} done  ›")
                v.setTextColor(R.id.w_habits_head, WARM)
                v.setOnClickPendingIntent(R.id.w_habits_head, openIntent(ctx, MainActivity.ACTION_OPEN_HABITS, REQ_OPEN_HABITS))
                v.setTextViewText(R.id.w_tasks_head, if (d.tasksLeft == 0) "Tasks · all done  ›" else "Tasks · ${d.tasksLeft} left  ›")
                v.setTextColor(R.id.w_tasks_head, if (d.tasksLeft == 0) DONE else look.head)
                v.setOnClickPendingIntent(R.id.w_tasks_head, openIntent(ctx, MainActivity.ACTION_OPEN_TASKS, REQ_OPEN_TASKS))
            }
            v.setViewVisibility(R.id.w_empty, if (d.tasks.isEmpty()) View.VISIBLE else View.GONE)
            v.setTextColor(R.id.w_empty, look.head)

            if (scroll) {
                fillLists(ctx, v, d, look)
                return v
            }

            // Large has 4 rows for habits (2 per row) and tasks together; medium 2 tasks + 1 habit row.
            val shownHabits = minOf(d.habits.size, size.habits)
            val taskRows = if (size == Size.LARGE) size.tasks - (shownHabits + 1) / 2 else size.tasks
            if (size == Size.LARGE) v.setViewVisibility(R.id.w_habit_row2, if (shownHabits > 2) View.VISIBLE else View.GONE)
            val tap = Tap { rv, view, action, id, request ->
                rv.setOnClickPendingIntent(view, Notifier.broadcast(ctx, action, request, id, ActionReceiver.SRC_WIDGET))
            }
            for (i in 0 until size.tasks) {
                val ids = TASK_IDS[i]
                val t = if (i < taskRows) d.tasks.getOrNull(i) else null
                v.setViewVisibility(ids[0], if (t == null) View.GONE else View.VISIBLE)
                if (t != null) bindTask(v, ids, t, look, 3000 + i, tap)
            }
            for (i in 0 until size.habits) {
                val ids = HABIT_IDS[i]
                val h = d.habits.getOrNull(i)
                v.setViewVisibility(ids[0], if (h == null) View.GONE else View.VISIBLE)
                // Medium has no − and +: tap the cell to tick or add one.
                if (h != null) bindHabit(v, ids, h, habitPicture(ctx, h, look), size == Size.LARGE, i, tap)
            }
            return v
        }

        /**
         * Android 12+ large: habits and tasks as scrolling lists. List rows can't carry their own
         * PendingIntents, so each list gets one mutable template (explicit, to our own receiver)
         * and every tap fills in its action and id; [ActionReceiver] handles them as before.
         */
        @TargetApi(Build.VERSION_CODES.S)
        private fun fillLists(ctx: Context, v: RemoteViews, d: Data, look: Look) {
            val template = PendingIntent.getBroadcast(
                ctx, REQ_LIST_TEMPLATE, Intent(ctx, ActionReceiver::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE,
            )
            val tap = Tap { rv, view, action, id, _ ->
                rv.setOnClickFillInIntent(
                    view,
                    Intent().setAction(action)
                        .putExtra(ActionReceiver.EXTRA_ID, id)
                        .putExtra(ActionReceiver.EXTRA_SOURCE, ActionReceiver.SRC_WIDGET),
                )
            }

            // Habit grid: 1 row high for 1-2 habits, else 2 rows (30dp chips, 4dp apart) and it scrolls.
            val habits = d.habits.take(LIST_MAX)
            val habitRows = ((habits.size + 1) / 2).coerceIn(1, 2)
            v.setViewLayoutHeight(R.id.w_habits, habitRows * 34f - 4f, TypedValue.COMPLEX_UNIT_DIP)
            v.setPendingIntentTemplate(R.id.w_habits, template)
            val habitItems = RemoteViews.RemoteCollectionItems.Builder().setHasStableIds(true)
            habits.forEachIndexed { i, h ->
                val row = RemoteViews(ctx.packageName, R.layout.widget_item_habit)
                bindHabit(row, HABIT_ITEM_IDS, h, habitPicture(ctx, h, look), true, i, tap)
                habitItems.addItem(h.id, row)
            }
            v.setRemoteAdapter(R.id.w_habits, habitItems.build())

            // Tasks fill the rest of the height and scroll.
            v.setViewVisibility(R.id.w_tasks, if (d.tasks.isEmpty()) View.GONE else View.VISIBLE)
            v.setPendingIntentTemplate(R.id.w_tasks, template)
            val taskItems = RemoteViews.RemoteCollectionItems.Builder().setHasStableIds(true)
            d.tasks.forEachIndexed { i, t ->
                val row = RemoteViews(ctx.packageName, R.layout.widget_item_task)
                bindTask(row, TASK_ITEM_IDS, t, look, 3000 + i, tap)
                taskItems.addItem(t.id, row)
            }
            v.setRemoteAdapter(R.id.w_tasks, taskItems.build())
        }

        /** A task row [ids] = (row, icon, text). A tap ticks an open task and unticks one done today. */
        private fun bindTask(v: RemoteViews, ids: IntArray, t: Store.WidgetTask, look: Look, request: Int, tap: Tap) {
            val (row, icon, text) = ids
            val action = if (t.done) ActionReceiver.ACTION_UNTICK_TASK else ActionReceiver.ACTION_TICK_TASK
            if (t.done) {
                // Finished today: crossed out and dimmed.
                val struck = SpannableString(t.title)
                struck.setSpan(StrikethroughSpan(), 0, struck.length, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                v.setImageViewResource(icon, R.drawable.ic_w_done)
                v.setTextViewText(text, struck)
                v.setTextColor(text, look.dim)
                v.setContentDescription(row, "Done today: ${t.title}. Tap to untick.")
            } else {
                v.setImageViewResource(icon, if (t.starred) R.drawable.ic_w_star else R.drawable.ic_w_open)
                v.setTextViewText(text, t.title)
                v.setTextColor(text, INK)
                v.setContentDescription(row, "Tick task: ${t.title}")
            }
            tap.set(v, row, action, t.id, request)
        }

        /**
         * A habit cell [ids] = (cell, tick, text, minus, plus) with its [picture]. [steps]: show − once
         * there is something to take back and + until it's done (the layouts without them pass false).
         */
        private fun bindHabit(
            v: RemoteViews, ids: IntArray, h: Store.HabitItem, picture: Bitmap, steps: Boolean, i: Int, tap: Tap,
        ) {
            val (cell, tick, text, minus, plus) = ids
            v.setImageViewBitmap(tick, picture)
            v.setTextViewText(text, h.name)
            v.setTextColor(text, if (h.done) WARM else INK)
            v.setInt(cell, "setBackgroundResource", if (h.done) R.drawable.widget_chip_done_bg else R.drawable.widget_chip_bg)
            v.setContentDescription(
                cell,
                when {
                    h.done && h.multi -> "${h.name}, done today"
                    h.done -> "${h.name}, done today. Tap to untick."
                    h.multi -> "${h.name}, ${h.count} of ${h.target}. Tap to add one."
                    else -> "${h.name}. Tap to tick."
                },
            )
            tap.set(v, cell, ActionReceiver.ACTION_TICK_HABIT, h.id, 3100 + i)
            if (!steps) return
            v.setViewVisibility(minus, if (h.multi && h.count > 0) View.VISIBLE else View.GONE)
            v.setViewVisibility(plus, if (h.multi && !h.done) View.VISIBLE else View.GONE)
            if (h.multi) {
                tap.set(v, minus, ActionReceiver.ACTION_HABIT_MINUS, h.id, 3200 + i)
                tap.set(v, plus, ActionReceiver.ACTION_TICK_HABIT, h.id, 3300 + i)
            }
        }

        /** Opens the app with [action]: the New task form, or a tab (see MainActivity.takeLaunchIntent). */
        private fun openIntent(ctx: Context, action: String, request: Int): PendingIntent {
            val i = Intent(ctx, MainActivity::class.java)
                .setAction(action)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            return PendingIntent.getActivity(ctx, request, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        }

        // ------------------------------------------------------------------ pictures

        /**
         * Painted scenes by look, size, moon colour and lit windows, so a new reel only repaints the
         * moon. One widget needs 4 of them at a time.
         */
        private val scenes = object : LinkedHashMap<String, Bitmap>(8, 0.75f, true) {
            override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, Bitmap>?): Boolean = size > 12
        }

        /**
         * The village behind the widget, [w] x [h] dp (0 = unknown). Large: only the strip behind the
         * header, the meadow ([meadowBitmap]) goes on below (not for the lake: [lakeBitmaps]). The
         * layouts stretch it to the exact size.
         * The moon's light is painted at the moon's place in the layout.
         */
        @Synchronized
        private fun scene(ctx: Context, look: Look, size: Size, w: Int, h: Int, d: Data): Bitmap {
            // Android 12+ gets all three layouts at once: the ones not on screen use their usual size.
            val known = w > 0 && h > 0
            val dw = when (size) {
                Size.SMALL -> if (known) w.coerceIn(100, 200) else 160
                else -> if (known) w.coerceIn(200, 480) else 340
            }
            val dh = when (size) {
                Size.LARGE -> LARGE_STRIP
                Size.MEDIUM -> if (known) h.coerceIn(100, 260) else 150
                Size.SMALL -> if (known) h.coerceIn(100, 260) else 160
            }
            val lit = litQuarters(d)
            val tone = NightArt.moonTone(d.reels, d.ringMax)
            val key = "$look/$size/$dw/$dh/$lit/${tone.body}"
            scenes[key]?.let { return it }

            // 2 px per dp is sharp enough behind the text and keeps the update small.
            val scale = ctx.resources.displayMetrics.density.coerceIn(1f, 2f)
            val bmp = Bitmap.createBitmap((dw * scale).roundToInt(), (dh * scale).roundToInt(), Bitmap.Config.ARGB_8888)
            val c = Canvas(bmp)
            c.scale(scale, scale)
            val width = dw.toFloat()
            val height = dh.toFloat()
            // Rounded like the widget itself; the large strip only at the top.
            val r = ctx.resources.getDimension(R.dimen.widget_radius) / ctx.resources.displayMetrics.density
            val low = if (size == Size.LARGE) 0f else r
            if (look == Look.GARDEN) {
                c.clipPath(
                    Path().apply {
                        addRoundRect(RectF(0f, 0f, width, height), floatArrayOf(r, r, r, r, low, low, low, low), Path.Direction.CW)
                    },
                )
            }
            val ground = when (size) {
                Size.LARGE -> height - 3
                Size.MEDIUM -> height - 46
                Size.SMALL -> height - 30
            }
            val (moonX, lamps) = village(c, size, width, height, ground, tone, lit)
            if (look == Look.LAKE) {
                LakeArt.lake(c, bmp, scale, width, height, ground, lamps, moonX, tone.bright)
                cutCorners(c, width, height, r)
            } else if (size == Size.LARGE) {
                // The meadow's own picture lies over this edge.
                c.drawRect(0f, ground, width, height, NightArt.fill(NightArt.col(0x1F4450)))
            } else {
                GardenArt.meadow(c, width, height, ground, 9)
            }
            scenes[key] = bmp
            return bmp
        }

        /** Quarters are enough for the village; without habits half of it is awake. */
        private fun litQuarters(d: Data): Int =
            if (d.habits.isEmpty()) 2 else (4f * d.habits.count { it.done } / d.habits.size).roundToInt()

        /**
         * Sky, moonlight, hills and houses down to [ground], for a widget [width] x [height] dp.
         * Returns the x of the moon and of each lit window.
         */
        private fun village(
            c: Canvas, size: Size, width: Float, height: Float, ground: Float, tone: NightArt.MoonTone, lit: Int,
        ): Pair<Float, FloatArray> {
            val n = NightArt.TIDE
            NightArt.sky(c, width, ground, n, 4)
            val moon = when (size) {
                Size.LARGE -> floatArrayOf(37f, 35f, 25f)
                Size.MEDIUM -> min(76f, height - 41).let { floatArrayOf(12 + it / 2, 10 + it / 2, it / 2) }
                Size.SMALL -> min(width - 20, height - 65).let { floatArrayOf(width / 2, 10 + (height - 65) / 2, it / 2) }
            }
            NightArt.glow(c, moon[0], moon[1], moon[2] * 2.4f, tone.body, 0.34f)
            NightArt.hills(c, width, ground, if (size == Size.LARGE) 0.8f else 1f, n, 4)
            val lamps = when (size) {
                Size.LARGE -> NightArt.houses(c, 76f, width - 8, ground, 0.66f, 4, lit / 4f)
                Size.MEDIUM -> NightArt.houses(c, 5f, width - 6, ground, 0.8f, 9, lit / 4f)
                Size.SMALL -> NightArt.houses(c, 5f, width - 5, ground, 0.85f, 14, lit / 4f)
            }
            return moon[0] to lamps
        }

        /** Height of the large widget below the strip, [h] dp high in all (0 = unknown). */
        private fun belowStrip(h: Int): Int = if (h > 0) (h - LARGE_STRIP).coerceIn(190, 620) else 230

        /** Rounds the finished lake picture off. Not before: the water would mirror the round corners. */
        private fun cutCorners(c: Canvas, width: Float, height: Float, r: Float) {
            val outside = Path().apply {
                fillType = Path.FillType.EVEN_ODD
                addRect(-1f, -1f, width + 1, height + 1, Path.Direction.CW)
                addRoundRect(RectF(0f, 0f, width, height), r, r, Path.Direction.CW)
            }
            c.drawPath(outside, Paint(Paint.ANTI_ALIAS_FLAG).apply { xfermode = PorterDuffXfermode(PorterDuff.Mode.CLEAR) })
        }

        /** Big widgets get fewer pixels per dp, to keep the update small. */
        private fun pixels(ctx: Context, width: Float, height: Float): Float =
            min(ctx.resources.displayMetrics.density.coerceIn(1f, 2f), sqrt(450_000f / (width * height)))

        /**
         * The large lake widget, [w] x [h] dp (0 = unknown): painted in one piece, because the village
         * stands upside down in the water, then cut for the layout into the strip behind the header
         * and the rest, which starts [SLOPE] higher than the strip ends.
         */
        @Synchronized
        private fun lakeBitmaps(ctx: Context, w: Int, h: Int, d: Data): Pair<Bitmap, Bitmap> {
            val dw = if (w > 0) w.coerceIn(200, 480) else 340
            val dh = LARGE_STRIP + belowStrip(h)
            val lit = litQuarters(d)
            val tone = NightArt.moonTone(d.reels, d.ringMax)
            val key = "${Look.LAKE}/$dw/$dh/$lit/${tone.body}"
            val top = scenes["$key/top"]
            val rest = scenes["$key/rest"]
            if (top != null && rest != null) return top to rest

            val width = dw.toFloat()
            val height = dh.toFloat()
            val scale = pixels(ctx, width, height)
            val bmp = Bitmap.createBitmap((dw * scale).roundToInt(), (dh * scale).roundToInt(), Bitmap.Config.ARGB_8888)
            val c = Canvas(bmp)
            c.scale(scale, scale)
            val r = ctx.resources.getDimension(R.dimen.widget_radius) / ctx.resources.displayMetrics.density
            val ground = LARGE_STRIP - 3f
            val (moonX, lamps) = village(c, Size.LARGE, width, height, ground, tone, lit)
            LakeArt.lake(c, bmp, scale, width, height, ground, lamps, moonX, tone.bright)
            cutCorners(c, width, height, r)

            val from = ((LARGE_STRIP - SLOPE) * scale).roundToInt()
            val pair = Bitmap.createBitmap(bmp, 0, 0, bmp.width, (LARGE_STRIP * scale).roundToInt()) to
                Bitmap.createBitmap(bmp, 0, from, bmp.width, bmp.height - from)
            bmp.recycle()
            scenes["$key/top"] = pair.first
            scenes["$key/rest"] = pair.second
            return pair
        }

        /** The meadow below the strip of the large widget ([w] x [h] dp, 0 = unknown), up to the village. */
        @Synchronized
        private fun meadowBitmap(ctx: Context, w: Int, h: Int): Bitmap {
            val dw = if (w > 0) w.coerceIn(200, 480) else 340
            val dh = SLOPE + belowStrip(h)
            val key = "meadow/$dw/$dh"
            scenes[key]?.let { return it }

            val width = dw.toFloat()
            val height = dh.toFloat()
            val scale = pixels(ctx, width, height)
            val bmp = Bitmap.createBitmap((dw * scale).roundToInt(), (dh * scale).roundToInt(), Bitmap.Config.ARGB_8888)
            val c = Canvas(bmp)
            c.scale(scale, scale)
            val r = ctx.resources.getDimension(R.dimen.widget_radius) / ctx.resources.displayMetrics.density
            c.clipPath(
                Path().apply {
                    addRoundRect(RectF(0f, 0f, width, height), floatArrayOf(0f, 0f, 0f, 0f, r, r, r, r), Path.Direction.CW)
                },
            )
            GardenArt.meadow(c, width, height, 6f, 0)
            scenes[key] = bmp
            return bmp
        }

        /**
         * Reels today as a moon that fills up toward the limit, the count on it. [caption]: "reels" or
         * "of <limit>" under the count.
         */
        private fun moonBitmap(ctx: Context, d: Data, caption: Boolean): Bitmap {
            val dp = ctx.resources.displayMetrics.density.coerceIn(1f, 3f)
            val size = (96 * dp).roundToInt()
            val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
            NightArt.moon(
                Canvas(bmp), size / 2f, size / 2f, size / 2f - dp,
                d.reels.toFloat() / d.ringMax.coerceAtLeast(1), NightArt.moonTone(d.reels, d.ringMax),
                text = d.reels.toString(),
                caption = if (!caption) "" else if (d.limitOn) "of ${d.ringMax}" else "reels",
                font = font(ctx, 780, 80), small = font(ctx, 640, 100),
            )
            return bmp
        }

        /** Painted plants and windows by what they show: most stay the same from one update to the next. */
        private val habitPictures = object : LinkedHashMap<String, Bitmap>(32, 0.75f, true) {
            override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, Bitmap>?): Boolean = size > 60
        }

        /** The plant or window of habit [h] in 26 x 28 dp. Done several times a day: with the count so far. */
        @Synchronized
        private fun habitPicture(ctx: Context, h: Store.HabitItem, look: Look): Bitmap {
            // As in the app's garden.
            val kind = if (look == Look.GARDEN) (h.id % 6).toInt() else 0
            val form = if (look == Look.GARDEN) h.plant else 0
            val count = if (h.multi && !h.done && h.count > 0) h.count else 0
            val share = if (h.done) 1f else (count.toFloat() / h.target.coerceAtLeast(1)).coerceAtMost(0.95f)
            val key = "$look/$form/$kind/$count/$share"
            habitPictures[key]?.let { return it }

            val dp = ctx.resources.displayMetrics.density.coerceIn(1f, 3f)
            val bmp = Bitmap.createBitmap((26 * dp).roundToInt(), (28 * dp).roundToInt(), Bitmap.Config.ARGB_8888)
            val c = Canvas(bmp)
            c.scale(dp, dp)
            if (look == Look.LAKE) {
                LakeArt.window(c, share, if (count > 0) "$count" else "", font(ctx, 780, 80))
            } else {
                GardenArt.plant(c, 26f, 28f, form, kind, share)
            }
            if (count > 0 && look == Look.GARDEN) {
                val badge = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = WARM }
                val number = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    typeface = font(ctx, 800, 80)
                    color = Color.parseColor("#2A1508")
                    textAlign = Paint.Align.CENTER
                    textSize = if (count < 10) 10.5f else 9f
                }
                val wide = if (count < 10) 6.2f else 7.4f
                c.drawRoundRect(RectF(25.6f - 2 * wide, 15.4f, 25.6f, 27.8f), 6.2f, 6.2f, badge)
                c.drawText("$count", 25.6f - wide, 21.6f + number.textSize * 0.36f, number)
            }
            habitPictures[key] = bmp
            return bmp
        }

        /**
         * A count so far (3 of 8) for the notification cards (NotifCards): a green arc on a dark
         * track, the count in the middle.
         */
        fun habitRing(ctx: Context, count: Int, target: Int, sizeDp: Float): Bitmap {
            val dp = ctx.resources.displayMetrics.density.coerceIn(1f, 3f) * sizeDp / 22f
            val size = (22 * dp).roundToInt()
            val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
            val c = Canvas(bmp)
            val stroke = 2.4f * dp
            val inset = stroke / 2 + dp * 0.5f
            val oval = RectF(inset, inset, size - inset, size - inset)
            val track = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                strokeWidth = stroke
                color = TRACK
            }
            c.drawArc(oval, 0f, 360f, false, track)
            if (count > 0) {
                val arc = Paint(track).apply {
                    color = OverlayStyle.PISTA
                    strokeCap = Paint.Cap.ROUND
                }
                c.drawArc(oval, -90f, 360f * count.coerceAtMost(target) / target, false, arc)
            }
            val num = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                typeface = font(ctx, 760, 82)
                color = OverlayStyle.CHALK
                textAlign = Paint.Align.CENTER
                textSize = (if (count < 10) 10.5f else 8.5f) * dp
            }
            c.drawText("$count", size / 2f, size / 2f + num.textSize * 0.36f, num)
            return bmp
        }

        private val fonts = HashMap<Int, Typeface>()

        /**
         * The app's font (Bricolage Grotesque from the Flutter assets); own cache, any thread.
         * Also used by the full-screen alert (AlertActivity).
         */
        @Synchronized
        fun font(ctx: Context, weight: Int, width: Int): Typeface {
            val key = weight * 1000 + width
            fonts[key]?.let { return it }
            val tf = try {
                Typeface.Builder(ctx.assets, "flutter_assets/assets/fonts/BricolageGrotesque.ttf")
                    .setFontVariationSettings("'wght' $weight, 'wdth' $width")
                    .build()
            } catch (e: Exception) {
                null
            } ?: if (weight >= 600) Typeface.DEFAULT_BOLD else Typeface.DEFAULT
            fonts[key] = tf
            return tf
        }
    }
}
