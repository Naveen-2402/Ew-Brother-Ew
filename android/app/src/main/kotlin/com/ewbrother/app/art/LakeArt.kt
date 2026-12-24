package com.ewbrother.app.art

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RectF
import android.graphics.Typeface
import com.ewbrother.app.art.NightArt.arch
import com.ewbrother.app.art.NightArt.col
import com.ewbrother.app.art.NightArt.fill
import com.ewbrother.app.art.NightArt.glow
import com.ewbrother.app.art.NightArt.hash
import com.ewbrother.app.art.NightArt.linear
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * The lake in front of the village at night, and a window per habit. For the home screen widget.
 * No state, any thread. Sizes are in the canvas's own units, like NightArt.
 */
object LakeArt {
    /** How much longer the village is in the water than on land. */
    private const val STRETCH = 1.9f

    /**
     * The lake from [hz] down to [h], in front of the village already painted above it in [picture]
     * ([scale] pixels per unit): the village upside down, a streak of light below each lit window
     * ([lamps]: their x) and the moon's light in its colour [rgb] below [moonX].
     */
    fun lake(
        c: Canvas, picture: Bitmap, scale: Float, w: Float, h: Float, hz: Float, lamps: FloatArray, moonX: Float, rgb: Int,
    ) {
        val deep = h - hz
        c.save()
        c.clipRect(0f, hz, w, h)
        c.drawRect(0f, hz, w, h, fill(col(NightArt.TIDE.top)))

        // Three times smaller and back again: soft, as still water shows it.
        val shore = (hz * scale).roundToInt().coerceIn(1, picture.height)
        val above = Bitmap.createBitmap(picture, 0, 0, picture.width, shore)
        val soft = Bitmap.createScaledBitmap(above, max(1, picture.width / 3), max(1, shore / 3), true)
        c.save()
        c.translate(0f, hz)
        c.scale(1f, -1f)
        c.drawBitmap(soft, null, RectF(0f, -hz * STRETCH, w, 0f), Paint(Paint.FILTER_BITMAP_FLAG))
        c.restore()
        if (soft !== above) soft.recycle()
        if (above !== picture) above.recycle()
        c.drawRect(
            0f, hz, w, h,
            linear(0f, hz, 0f, h, 0f to col(0x0A1432, 0.12f), 0.45f to col(0x0A1638, 0.55f), 1f to col(0x081430)),
        )

        val light = PorterDuffXfermode(PorterDuff.Mode.ADD)
        val glare = 0.30f * min(1f, 24f / max(1, lamps.size))
        lamps.forEachIndexed { i, x ->
            val long = min(34 + 70 * hash(i, 302), deep * 0.9f)
            val streak = linear(0f, hz, 0f, hz + long, 0f to col(0xFFAA46, glare), 1f to col(0xFF963C, 0f))
            streak.xfermode = light
            c.drawRect(x - 1.6f, hz, x + 1.6f, hz + long, streak)
        }
        val spark = fill().apply { xfermode = light }
        for (i in 0 until (70 * deep / 230).roundToInt().coerceIn(24, 110)) {
            val t = hash(i, 311)
            val long = (8 + 20 * t) * (0.4f + hash(i, 312))
            val x = moonX + (hash(i, 313) - 0.5f) * (22 + 90 * t)
            val y = hz + min(8f, deep * 0.1f) + t * deep
            spark.color = col(rgb, 0.36f * (1 - t) + 0.05f)
            c.drawOval(x - long / 2, y - 0.8f, x + long / 2, y + 0.8f, spark)
        }
        for (i in 0 until (60 * deep / 230).roundToInt().coerceIn(12, 100)) {
            val t = hash(i, 321)
            val x = hash(i, 322) * w
            val y = hz + t * deep
            spark.color = col(0x8CB4F0, 0.10f)
            c.drawOval(x - 10 - 26 * t, y - 0.7f, x + 10 + 26 * t, y + 0.7f, spark)
        }
        c.restore()
        c.drawRect(0f, hz - 0.4f, w, hz + 0.4f, fill(col(0xC8DCFF, 0.25f)))
    }

    /**
     * A habit's window in a box of 26 x 28: dark, filled with light up to [share] of today, bright
     * when it's all done. [text]: the count so far, instead of the bars.
     */
    fun window(c: Canvas, share: Float, text: String, font: Typeface?) {
        val done = share >= 1f
        if (done) glow(c, 13f, 14f, 14f, 0xFFA040, 0.5f)
        c.save()
        c.translate(2f, 3f)
        val wood = fill(col(0x8A736C))
        c.drawPath(arch(2.5f, 1.5f, 19.5f, 20.5f, 8f), wood)
        c.save()
        c.clipPath(arch(4.5f, 3.5f, 17.5f, 18.5f, 6f))
        c.drawRect(4f, 3f, 18f, 19f, fill(col(0x141C38)))
        val high = 16 * share.coerceIn(0f, 1f)
        if (high > 0) c.drawRect(4f, 19 - high, 18f, 19f, fill(col(if (done) 0xFFCF6E else 0xC87820)))
        c.restore()
        if (text.isEmpty()) {
            c.drawRect(10.2f, 3f, 11.8f, 19f, wood)
            c.drawRect(4f, 10.2f, 18f, 11.8f, wood)
        } else {
            val number = fill(col(0xFFF8E8)).apply {
                textAlign = Paint.Align.CENTER
                typeface = font
                textSize = if (text.length < 2) 11.5f else 9.5f
            }
            c.drawText(text, 11f, 11.6f + number.textSize * 0.36f, number)
        }
        c.drawRect(1f, 19.5f, 21f, 21.5f, fill(col(0xA98C7A)))
        c.restore()
    }
}
