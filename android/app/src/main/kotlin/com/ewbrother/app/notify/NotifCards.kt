package com.ewbrother.app.notify

import android.app.Notification
import android.app.PendingIntent
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews
import com.ewbrother.app.R
import com.ewbrother.app.data.Keys
import com.ewbrother.app.data.LogicalDay
import com.ewbrother.app.data.Store
import com.ewbrother.app.overlay.OverlayStyle
import com.ewbrother.app.widget.TodayWidget
import kotlin.math.roundToInt

/**
 * Designed notifications (Settings > Designed notifications, on by default): the app's own card
 * inside Android's frame (DecoratedCustomViewStyle), with its background, a ring, the user's
 * words, a facts line, day dots or a bar chart and tap-to-tick rows. Buttons stay normal
 * notification actions (Notifier adds them), so they also show on the heads-up, the lock
 * screen and watches. Two layouts serve every kind: res/layout/notif_small.xml (collapsed) and
 * notif_card.xml (expanded). Off: Notifier's plain text notifications.
 */
object NotifCards {

    /** The switch as last read on the IO thread, for the alert notification built on the main thread. */
    @Volatile
    var lastOn = true
        private set

    fun on(store: Store): Boolean = (store.get(Keys.DESIGNED_NOTIFS) != "0").also { lastOn = it }

    /** A tap-to-tick row (morning top 3, evening habits). */
    class Row(val text: String, val tap: PendingIntent)

    class Card(
        val bg: Int,
        val title: String,
        val sub: String? = null,
        val facts: String? = null,
        val ring: Bitmap? = null,
        val pic: Bitmap? = null,
        val rows: List<Row> = emptyList(),
    )

    /** Puts [card] on [b] in place of the plain text and action buttons. */
    fun apply(ctx: Context, b: Notification.Builder, card: Card) {
        b.setStyle(Notification.DecoratedCustomViewStyle())
            .setCustomContentView(small(ctx, card))
            .setCustomBigContentView(big(ctx, card))
    }

    /**
     * The focus timer while it runs: the night village (daylight for a break) with a large
     * countdown. Collapsed, Android's own header counts down.
     */
    fun countdown(ctx: Context, b: Notification.Builder, isBreak: Boolean, title: String, till: String, leftMs: Long) {
        val v = RemoteViews(ctx.packageName, R.layout.notif_focus)
        v.setImageViewResource(R.id.n_art, if (isBreak) R.drawable.notif_art_day else R.drawable.notif_art_night)
        v.setTextViewText(R.id.n_title, title)
        v.setTextViewText(R.id.n_sub, till)
        v.setChronometerCountDown(R.id.n_clock, true)
        v.setChronometer(R.id.n_clock, SystemClock.elapsedRealtime() + leftMs, null, true)
        b.setStyle(Notification.DecoratedCustomViewStyle()).setCustomBigContentView(v)
    }

    private fun small(ctx: Context, card: Card): RemoteViews {
        val v = RemoteViews(ctx.packageName, R.layout.notif_small)
        v.setInt(R.id.n_root, "setBackgroundResource", card.bg)
        image(v, R.id.n_icon, card.ring) // none: Android's own small icon is enough
        v.setTextViewText(R.id.n_title, card.title)
        v.setTextViewText(R.id.n_text, card.sub ?: card.facts ?: card.rows.firstOrNull()?.text ?: "")
        return v
    }

    private fun big(ctx: Context, card: Card): RemoteViews {
        val v = RemoteViews(ctx.packageName, R.layout.notif_card)
        v.setInt(R.id.n_root, "setBackgroundResource", card.bg)
        v.setTextViewText(R.id.n_title, card.title)
        text(v, R.id.n_sub, card.sub)
        text(v, R.id.n_facts, card.facts)
        image(v, R.id.n_ring, card.ring)
        image(v, R.id.n_pic, card.pic)
        ROWS.forEachIndexed { i, (row, icon, label) ->
            val r = card.rows.getOrNull(i)
            v.setViewVisibility(row, if (r == null) View.GONE else View.VISIBLE)
            if (r != null) {
                v.setImageViewResource(icon, R.drawable.ic_w_circle)
                v.setTextViewText(label, r.text)
                v.setOnClickPendingIntent(row, r.tap)
            }
        }
        return v
    }

    private fun text(v: RemoteViews, id: Int, s: String?) {
        v.setViewVisibility(id, if (s.isNullOrBlank()) View.GONE else View.VISIBLE)
        if (!s.isNullOrBlank()) v.setTextViewText(id, s)
    }

    private fun image(v: RemoteViews, id: Int, bmp: Bitmap?) {
        v.setViewVisibility(id, if (bmp == null) View.GONE else View.VISIBLE)
        if (bmp != null) v.setImageViewBitmap(id, bmp)
    }

    private val ROWS = listOf(
        Triple(R.id.n_row1, R.id.n_row1_icon, R.id.n_row1_text),
        Triple(R.id.n_row2, R.id.n_row2_icon, R.id.n_row2_text),
        Triple(R.id.n_row3, R.id.n_row3_icon, R.id.n_row3_text),
    )

    // ------------------------------------------------------------------ pictures

    /** The habit's ring: today's count for a count habit, else the days done of the last 7. */
    fun habitRing(ctx: Context, count: Int, target: Int): Bitmap = TodayWidget.habitRing(ctx, count, target, 44f)

    private fun dp(ctx: Context) = ctx.resources.displayMetrics.density.coerceIn(1f, 3f)

    /**
     * Seven day dots, oldest left, today right: filled pista when done, an outline when due and
     * not done, a small dim dot on rest and paused days (they aren't misses).
     */
    fun dots(ctx: Context, p: Store.HabitProgress, today: String): Bitmap {
        val dp = dp(ctx)
        val cell = 26 * dp
        val bmp = Bitmap.createBitmap((cell * 7).roundToInt(), (30 * dp).roundToInt(), Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        val fill = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = OverlayStyle.PISTA }
        val ring = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 1.6f * dp
            color = OverlayStyle.TEXT_MUTED_APP
        }
        val rest = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = OverlayStyle.TEXT_MUTED_APP and 0x66FFFFFF }
        val letter = label(ctx, dp)
        for (i in 0 until 7) {
            val x = cell * i + cell / 2
            when {
                p.last7[i] -> c.drawCircle(x, 8 * dp, 6 * dp, fill)
                p.due7[i] -> c.drawCircle(x, 8 * dp, 6 * dp, ring)
                else -> c.drawCircle(x, 8 * dp, 2.5f * dp, rest)
            }
            c.drawText(dayLetter(LogicalDay.minusDays(today, 6 - i)), x, 28 * dp, letter)
        }
        return bmp
    }

    /** Seven bars (reels a day, oldest left), the highest day full height, with day letters. */
    fun bars(ctx: Context, values: IntArray, today: String): Bitmap {
        val dp = dp(ctx)
        val cell = 34 * dp
        val chart = 56 * dp
        val bmp = Bitmap.createBitmap((cell * 7).roundToInt(), (chart + 16 * dp).roundToInt(), Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        val max = (values.maxOrNull() ?: 0).coerceAtLeast(1)
        val bar = Paint(Paint.ANTI_ALIAS_FLAG)
        val letter = label(ctx, dp)
        for (i in 0 until 7) {
            val x = cell * i + cell / 2
            val h = (chart - 4 * dp) * values[i] / max + 4 * dp
            bar.color = if (i == 6) OverlayStyle.HALDI else OverlayStyle.SKY
            c.drawRoundRect(RectF(x - 9 * dp, chart - h, x + 9 * dp, chart), 4 * dp, 4 * dp, bar)
            c.drawText(dayLetter(LogicalDay.minusDays(today, 6 - i)), x, chart + 13 * dp, letter)
        }
        return bmp
    }

    private fun label(ctx: Context, dp: Float) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        typeface = TodayWidget.font(ctx, 600, 100)
        color = OverlayStyle.TEXT_MUTED_APP
        textAlign = Paint.Align.CENTER
        textSize = 10f * dp
    }

    /** "M" ... "S" for a day key. */
    private fun dayLetter(day: String): String {
        val bit = LogicalDay.weekBit(day) // Sunday = 1 ... Saturday = 64
        return "SMTWTFS"[Integer.numberOfTrailingZeros(bit)].toString()
    }
}
