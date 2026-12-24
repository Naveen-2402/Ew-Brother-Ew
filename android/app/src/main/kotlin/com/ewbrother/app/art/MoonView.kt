package com.ewbrother.app.art

import android.animation.ValueAnimator
import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import android.os.SystemClock
import android.view.View
import com.ewbrother.app.overlay.OverlayStyle
import kotlin.math.min
import kotlin.math.sin

/**
 * The countdown of the pause screen: a moon that fills up while you wait, the seconds on it and a
 * thin ring that runs out. Its light grows and shrinks slowly, one breath every 5 seconds.
 * It is redrawn only when [progress] changes. The light reaches outside the view, so the parents
 * must not clip their children.
 */
class MoonView(context: Context) : View(context) {
    /** 1.0 = the wait has just started, 0.0 = it is over. */
    var progress: Float = 1f
        set(value) {
            field = value.coerceIn(0f, 1f)
            invalidate()
        }

    var label: String = ""

    private val still = !ValueAnimator.areAnimatorsEnabled()
    private val opened = SystemClock.uptimeMillis()
    private val font = OverlayStyle.font(context, 780, 80)
    private val light = Paint(Paint.ANTI_ALIAS_FLAG or Paint.DITHER_FLAG).apply {
        shader = RadialGradient(
            0f, 0f, 1f,
            intArrayOf(NightArt.col(0xEBD9A8, 0.34f), NightArt.col(0xEBD9A8, 0.12f), NightArt.col(0xEBD9A8, 0f)),
            floatArrayOf(0f, 0.5f, 1f), Shader.TileMode.CLAMP,
        )
    }
    private val ring = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeCap = Paint.Cap.ROUND
    }
    private val box = RectF()

    override fun onDraw(canvas: Canvas) {
        val size = min(width, height).toFloat()
        if (size <= 0) return
        val x = width / 2f
        val y = height / 2f
        val r = size * 0.415f
        val breath = if (still) 0f else sin((SystemClock.uptimeMillis() - opened) / 1000f * 1.2566f)
        canvas.save()
        canvas.translate(x, y)
        val reach = r * (2.1f + 0.35f * breath)
        canvas.scale(reach, reach)
        canvas.drawCircle(0f, 0f, 1f, light)
        canvas.restore()

        NightArt.moon(canvas, x, y, r, 1 - progress, NightArt.CREAM, label, font = font)

        val stroke = size * 0.024f
        val out = size / 2 - stroke / 2
        ring.strokeWidth = stroke
        ring.color = NightArt.col(0xBED2FA, 0.25f)
        canvas.drawCircle(x, y, out, ring)
        if (progress > 0f) {
            ring.color = NightArt.col(0xFFE9B0)
            box.set(x - out, y - out, x + out, y + out)
            canvas.drawArc(box, -90f, 360f * progress, false, ring)
        }
    }
}
