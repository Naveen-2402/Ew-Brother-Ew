package com.ewbrother.app.art

import android.animation.ValueAnimator
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.os.SystemClock
import android.util.AttributeSet
import android.view.View
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/**
 * The alert screen's bell tower: the bell swings and waves of light run out on both sides. It stands
 * on the bottom edge of the view. With animations turned off it is a still picture.
 */
class BellTowerView @JvmOverloads constructor(context: Context, attrs: AttributeSet? = null) : View(context, attrs) {
    private val still = !ValueAnimator.areAnimatorsEnabled()
    private val opened = SystemClock.uptimeMillis()
    private var back: Bitmap? = null
    private var front: Bitmap? = null
    private val image = Paint(Paint.FILTER_BITMAP_FLAG)
    private val wave = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
    }
    private val box = RectF()

    /** Px per unit of the drawing (NightArt.TOWER units high). */
    private var unit = 0f

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w, h, oldw, oldh)
        val density = resources.displayMetrics.density
        // The light around the tower is as wide as it is high, so both sides count.
        unit = min(min(h.toFloat(), MAX_HEIGHT * density), w.toFloat()) / NightArt.TOWER
        back = null
        front = null
        if (unit <= 0f) return
        back = layer { NightArt.towerBack(it) }
        front = layer { NightArt.towerFront(it) }
    }

    /** The parts that don't move, painted once: a square with the tower in the middle. */
    private fun layer(draw: (Canvas) -> Unit): Bitmap? {
        val side = max(1, (NightArt.TOWER * unit).toInt())
        return try {
            val bmp = Bitmap.createBitmap(side, side, Bitmap.Config.ARGB_8888)
            val c = Canvas(bmp)
            c.scale(unit, unit)
            c.translate(NightArt.TOWER / 2, 0f)
            draw(c)
            bmp
        } catch (e: OutOfMemoryError) {
            null
        }
    }

    override fun onDraw(canvas: Canvas) {
        if (unit <= 0f) return
        val time = if (still) 1f else (SystemClock.uptimeMillis() - opened) / 1000f
        val half = NightArt.TOWER / 2
        canvas.save()
        canvas.translate(width / 2f, height - NightArt.TOWER * unit)
        canvas.scale(unit, unit)
        for (i in 0 until 4) {
            val t = (time * 0.55f + i / 4f) % 1f
            val r = 100 * (0.55f + 1.15f * t)
            val alpha = (1 - t) * min(1f, t * 6)
            box.set(-r, 112 - r, r, 112 + r)
            for (soft in 1 downTo 0) {
                wave.color = NightArt.col(0xFFC36A, alpha * (if (soft == 1) 0.12f else 0.6f))
                wave.strokeWidth = (if (soft == 1) 9f else 2.6f) * (1 - 0.4f * t)
                canvas.drawArc(box, -35.5f, 71f, false, wave)
                canvas.drawArc(box, 144.5f, 71f, false, wave)
            }
        }
        box.set(-half, 0f, half, NightArt.TOWER)
        back?.let { canvas.drawBitmap(it, null, box, image) }
        NightArt.bell(canvas, if (still) 0.24f else 0.32f * sin(time * 5.4f))
        front?.let { canvas.drawBitmap(it, null, box, image) }
        canvas.restore()
        if (!still) postInvalidateOnAnimation()
    }

    private companion object {
        const val MAX_HEIGHT = 250f
    }
}
