package com.ewbrother.app.art

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Shader
import com.ewbrother.app.art.NightArt.col
import com.ewbrother.app.art.NightArt.hash
import com.ewbrother.app.art.NightArt.mix
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Frozen ice, drawn in code: milky clouds and veins, hoarfrost creeping in from the edges, cracks,
 * air bubbles and a sheen. The home screen widget's habits and tasks stand on it (dark text).
 * No state, any thread. Sizes are in the canvas's own units, like NightArt.
 */
object IceArt {
    private const val DEEP = 0x7DB9D8
    private const val PALE = 0xEAF7FC

    /** Most pixels of the ice's texture: it is soft, so it can be stretched. */
    private const val TEXELS = 80_000f

    /** Smooth noise from 0 to 1. */
    private fun noise(x: Float, y: Float, seed: Int): Float {
        val i = floor(x).toInt()
        val j = floor(y).toInt()
        val f = x - i
        val g = y - j
        val a = f * f * (3 - 2 * f)
        val b = g * g * (3 - 2 * g)
        val p = seed * 57
        val q = seed * 131
        val top = hash(i + p, j + q) * (1 - a) + hash(i + 1 + p, j + q) * a
        val low = hash(i + p, j + 1 + q) * (1 - a) + hash(i + 1 + p, j + 1 + q) * a
        return top * (1 - b) + low * b
    }

    /** Noise in three sizes. */
    private fun cloud(x: Float, y: Float, seed: Int): Float =
        0.55f * noise(x, y, seed) + 0.29f * noise(x * 2.1f, y * 2.1f, seed + 1) + 0.16f * noise(x * 4.3f, y * 4.3f, seed + 2)

    private fun smooth(from: Float, to: Float, x: Float): Float {
        val t = ((x - from) / (to - from)).coerceIn(0f, 1f)
        return t * t * (3 - 2 * t)
    }

    /** Fine bright lines where the noise crosses its middle. */
    private fun vein(x: Float, y: Float, seed: Int): Float = (1 - abs(2 * noise(x, y, seed) - 1)).pow(9)

    /**
     * A sheet of ice of [w] x [h]. A little of what lies under it shows through where it is clear.
     * [frostTop]: hoarfrost along the top edge too, not only at the sides and the bottom.
     */
    fun sheet(c: Canvas, w: Float, h: Float, seed: Int, frostTop: Boolean) {
        texture(c, w, h, seed, frostTop)
        // The sheen of the moon.
        val sheen = Paint(Paint.ANTI_ALIAS_FLAG or Paint.DITHER_FLAG)
        sheen.shader = LinearGradient(
            w * 0.05f, 0f, w * 0.75f, h,
            whites(0f, 0f, 0.22f, 0.05f, 0.18f, 0f),
            floatArrayOf(0f, 0.32f, 0.42f, 0.50f, 0.56f, 0.62f),
            Shader.TileMode.CLAMP,
        )
        c.drawRect(0f, 0f, w, h, sheen)
        bubbles(c, w, h, seed + 80)
        crack(c, w * 0.99f, h * 0.30f, 2.7f, w * 0.52f, 3, 1.2f, 0.62f, 0)
        crack(c, w * 0.02f, h * 0.94f, -0.35f, w * 0.30f, 23, 1f, 0.55f, 0)
        crack(c, w * 0.42f, 2f, 1.2f, h * 0.34f, 33, 0.9f, 0.45f, 0)
    }

    private fun whites(vararg alpha: Float) = IntArray(alpha.size) { col(0xFFFFFF, alpha[it]) }

    private fun texture(c: Canvas, w: Float, h: Float, seed: Int, frostTop: Boolean) {
        val k = min(1f, sqrt(TEXELS / max(1f, w * h)))
        val tw = (w * k).roundToInt().coerceAtLeast(1)
        val th = (h * k).roundToInt().coerceAtLeast(1)
        val pixels = IntArray(tw * th)
        for (j in 0 until th) {
            for (i in 0 until tw) {
                val x = i / k
                val y = j / k
                // Everything is bent by slow noise, so nothing looks like a grid.
                val bx = noise(x / 38, y / 38, seed + 9) * 1.6f
                val by = noise(x / 38, y / 38, seed + 19) * 1.6f
                val grain = cloud(x / 5, y / 5, seed + 30)
                var milk = smooth(0.38f, 0.72f, cloud(x / 62 + bx, y / 34 + by, seed)) * 0.85f + (grain - 0.5f) * 0.16f
                milk += vein(x / 30 + bx * 1.4f, y / 22 + by * 1.4f, seed + 40) * 0.34f
                milk += vein(x / 13 + bx * 2, y / 10 + by * 2, seed + 50) * 0.13f
                milk = milk.coerceIn(0f, 1f)
                var edge = min(min(x, w - x), h - y)
                if (frostTop) edge = min(edge, y)
                val frost = if (edge > 40) 0f else smooth(24f, 0f, edge + (cloud(x / 9, y / 9, seed + 60) - 0.5f) * 30)
                val rgb = mix(mix(DEEP, PALE, milk), 0xFFFFFF, frost * 0.8f * min(1f, 0.65f + 0.5f * grain))
                pixels[j * tw + i] = col(rgb, 0.80f + 0.20f * min(1f, max(milk * 1.1f, frost)))
            }
        }
        val picture = Bitmap.createBitmap(pixels, tw, th, Bitmap.Config.ARGB_8888)
        c.drawBitmap(picture, null, RectF(0f, 0f, w, h), Paint(Paint.FILTER_BITMAP_FLAG or Paint.DITHER_FLAG))
        picture.recycle()
    }

    /** A jagged crack from ([x], [y]) at [angle] (radians) with side cracks; the main one catches light on one side. */
    private fun crack(
        c: Canvas, x: Float, y: Float, angle: Float, length: Float, seed: Int, width: Float, alpha: Float, depth: Int,
    ) {
        val n = max(3, (length / 11).roundToInt())
        val xs = FloatArray(n + 1)
        val ys = FloatArray(n + 1)
        xs[0] = x
        ys[0] = y
        var a = angle
        for (i in 0 until n) {
            a += (hash(i, seed) - 0.5f) * 0.75f
            xs[i + 1] = xs[i] + cos(a) * length / n
            ys[i + 1] = ys[i] + sin(a) * length / n
            if (depth < 2 && hash(i, seed + 1) > 0.72f) {
                val turn = (if (hash(i, seed + 2) > 0.5f) 1 else -1) * (0.5f + 0.5f * hash(i, seed + 3))
                crack(
                    c, xs[i + 1], ys[i + 1], a + turn, length * (0.28f + 0.3f * hash(i, seed + 4)),
                    seed + i * 7 + 11, width * 0.6f, alpha * 0.75f, depth + 1,
                )
            }
        }
        if (depth == 0) {
            val facet = Path()
            for (i in 0 until n) {
                val dx = xs[i + 1] - xs[i]
                val dy = ys[i + 1] - ys[i]
                val far = (5 + 9 * hash(i, seed + 5)) * (1 - 0.7f * i / n) / max(0.01f, hypot(dx, dy))
                val ox = -dy * far
                val oy = dx * far
                facet.reset()
                facet.moveTo(xs[i], ys[i])
                facet.lineTo(xs[i + 1], ys[i + 1])
                facet.lineTo(xs[i + 1] + ox, ys[i + 1] + oy)
                facet.lineTo(xs[i] + ox, ys[i] + oy)
                facet.close()
                val fade = Paint(Paint.ANTI_ALIAS_FLAG)
                fade.shader = LinearGradient(
                    xs[i], ys[i], xs[i] + ox, ys[i] + oy,
                    col(0xFFFFFF, alpha * 0.42f), col(0xFFFFFF, 0f), Shader.TileMode.CLAMP,
                )
                c.drawPath(facet, fade)
            }
        }
        val line = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeCap = Paint.Cap.ROUND
        }
        for (i in 0 until n) {
            line.strokeWidth = width * (1 - i / (n + 1f)) + 0.25f
            line.color = col(0x2A6A94, alpha * 0.35f)
            c.drawLine(xs[i] + 0.7f, ys[i] + 0.9f, xs[i + 1] + 0.7f, ys[i + 1] + 0.9f, line)
            line.color = col(0xFFFFFF, alpha)
            c.drawLine(xs[i], ys[i], xs[i + 1], ys[i + 1], line)
        }
    }

    /** Air frozen on its way up, in short strings. */
    private fun bubbles(c: Canvas, w: Float, h: Float, seed: Int) {
        val inside = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = col(0xFFFFFF, 0.13f) }
        val rim = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = col(0xFFFFFF, 0.42f)
            style = Paint.Style.STROKE
            strokeWidth = 0.5f
        }
        val shine = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = col(0xFFFFFF, 0.5f) }
        for (i in 0 until 16) {
            for (k in 0 until 2 + (hash(i, seed + 2) * 4).toInt()) {
                val r = (0.7f + 2.3f * hash(i * 9 + k, seed + 3)) * (1 - k * 0.13f)
                val x = hash(i, seed) * w + (hash(i * 9 + k, seed + 4) - 0.5f) * 5
                val y = hash(i, seed + 1) * h + k * 5.5f
                c.drawCircle(x, y, r, inside)
                c.drawCircle(x, y, r, rim)
                c.drawCircle(x - r * 0.35f, y - r * 0.35f, r * 0.25f, shine)
            }
        }
    }

    /** Snow lying along a shore at [y], about 5 units above it and 7 below. */
    fun snow(c: Canvas, w: Float, y: Float) {
        val bank = Path()
        bank.moveTo(0f, y - 3)
        for (i in 0..40) bank.lineTo(w * i / 40, y - 2.5f - 3 * noise(i / 3f, 1f, 5))
        for (i in 40 downTo 0) bank.lineTo(w * i / 40, y + 2 + 5 * noise(i / 2.2f, 2f, 6))
        bank.close()
        val white = Paint(Paint.ANTI_ALIAS_FLAG)
        white.shader = LinearGradient(0f, y - 5, 0f, y + 7, col(0xFFFFFF), col(0xB9D8EA), Shader.TileMode.CLAMP)
        c.drawPath(bank, white)
    }
}
