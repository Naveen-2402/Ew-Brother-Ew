package com.ewbrother.app.art

import android.animation.ValueAnimator
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Shader
import android.os.SystemClock
import android.util.AttributeSet
import android.view.View
import kotlin.concurrent.thread
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/**
 * The village at night behind the pause screen and the alert screen. It shows plain sky colours at
 * once and paints the picture on its own thread, so the screen is never late. Only the moonlight on
 * the water moves; it stops after a minute, and never starts with animations turned off.
 */
class NightSceneView @JvmOverloads constructor(context: Context, attrs: AttributeSet? = null) : View(context, attrs) {

    var night: NightArt.Night = NightArt.DUSK

    /** Water that mirrors the houses, or grass. */
    var water = false

    /** A moon in the sky on the right. Without it the light on the water is in the middle. */
    var moon = false

    /** Where the houses stand, in px from the top; 0 = at 70% of the height. */
    var horizon = 0f
        set(value) {
            if (abs(value - field) < 1f) return
            field = value
            paintPicture()
        }

    private val density = resources.displayMetrics.density
    private val still = !ValueAnimator.areAnimatorsEnabled()
    private val opened = SystemClock.uptimeMillis()
    private var picture: Bitmap? = null
    private var pictureAt = 0L
    private var job = 0
    private val plain = Paint(Paint.DITHER_FLAG)
    private val image = Paint(Paint.FILTER_BITMAP_FLAG)
    private val shine = Paint(Paint.ANTI_ALIAS_FLAG)
    private val box = RectF()

    private fun horizonPx(h: Int): Float = if (horizon > 0) horizon.coerceIn(h * 0.2f, h * 0.95f) else h * 0.70f

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w, h, oldw, oldh)
        paintPicture()
    }

    private fun paintPicture() {
        val w = width
        val h = height
        if (w <= 0 || h <= 0) return
        val n = night
        val hz = horizonPx(h)
        plain.shader = LinearGradient(
            0f, 0f, 0f, hz,
            intArrayOf(NightArt.col(n.top), NightArt.col(n.mid), NightArt.col(n.low)), floatArrayOf(0f, 0.55f, 1f),
            Shader.TileMode.CLAMP,
        )
        val number = ++job
        val withWater = water
        val withMoon = moon
        thread(name = "night-scene") {
            val done = try {
                draw(w, h, hz, n, withWater, withMoon)
            } catch (e: OutOfMemoryError) {
                null // the plain sky stays
            }
            post {
                if (number == job && done != null) {
                    if (picture == null) pictureAt = SystemClock.uptimeMillis()
                    picture = done
                    invalidate()
                }
            }
        }
    }

    private fun draw(w: Int, h: Int, hzPx: Float, n: NightArt.Night, withWater: Boolean, withMoon: Boolean): Bitmap {
        val shrink = min(1f, 1800f / max(w, h))
        val bmp = Bitmap.createBitmap(max(1, (w * shrink).toInt()), max(1, (h * shrink).toInt()), Bitmap.Config.ARGB_8888)
        val scale = density * shrink
        val c = Canvas(bmp)
        c.scale(scale, scale)
        val dw = bmp.width / scale
        val dh = bmp.height / scale
        val hz = hzPx / density
        NightArt.sky(c, dw, hz, n, 3)
        if (withMoon) {
            NightArt.glow(c, moonX(dw), dh * MOON_Y, 75f, 0xEBD9A8, 0.36f)
            NightArt.moon(c, moonX(dw), dh * MOON_Y, 30f, 0.8f, NightArt.CREAM)
        }
        NightArt.hills(c, dw, hz, 1.5f, n, 3)
        NightArt.houses(c, 6f, dw - 6, hz, if (withWater) 1.55f else 1.25f, 21, 0.55f)
        if (withWater) NightArt.water(c, bmp, scale, dw, dh, hz, n) else NightArt.ground(c, dw, dh, hz, n)
        return bmp
    }

    private fun moonX(w: Float): Float = w * (if (moon) 0.82f else 0.5f)

    override fun onDraw(canvas: Canvas) {
        val w = width.toFloat()
        val h = height.toFloat()
        val hz = horizonPx(height)
        val now = SystemClock.uptimeMillis()
        val shown = if (still) 1f else ((now - pictureAt) / 250f).coerceIn(0f, 1f)
        val p = picture
        if (p == null || shown < 1f) {
            canvas.drawColor(NightArt.col(night.ground))
            canvas.drawRect(0f, 0f, w, hz, plain)
        }
        if (p == null) return
        image.alpha = (255 * shown).toInt()
        box.set(0f, 0f, w, h)
        canvas.drawBitmap(p, null, box, image)
        val age = now - opened
        val moving = !still && water && age < STOP_AFTER_MS
        if (water) moonlight(canvas, moonX(w), hz, h, if (still) 1f else min(age, STOP_AFTER_MS) / 1000f, shown)
        if (moving || shown < 1f) postInvalidateDelayed(33)
    }

    /** The moon's path on the water: short strokes that drift. */
    private fun moonlight(canvas: Canvas, x: Float, hz: Float, h: Float, time: Float, alpha: Float) {
        for (i in 0 until 26) {
            val t = (i + 0.5f) / 26
            val y = hz + 4 * density + t * (h - hz) * 0.8f
            val cx = x + sin(time * 1.3f + i * 1.7f) * 4 * (1 + t) * density
            val half = max(1f, (16 + 34 * t) * (0.55f + 0.45f * sin(time * 2.1f + i * 2.3f))) * density
            val tall = (1.1f + 1.2f * t) * density
            shine.color = NightArt.col(0xFFF0C8, 0.34f * (1 - t) * alpha)
            canvas.drawOval(cx - half, y - tall, cx + half, y + tall, shine)
        }
    }

    private companion object {
        const val MOON_Y = 0.14f
        const val STOP_AFTER_MS = 60_000L
    }
}
