package com.ewbrother.app.art

import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import com.ewbrother.app.art.NightArt.col
import com.ewbrother.app.art.NightArt.fill
import com.ewbrother.app.art.NightArt.glow
import com.ewbrother.app.art.NightArt.hash
import com.ewbrother.app.art.NightArt.line
import com.ewbrother.app.art.NightArt.linear
import com.ewbrother.app.art.NightArt.mix
import com.ewbrother.app.art.NightArt.radial
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * The meadow below the village at night, and a small plant per habit: a flower (one of six kinds), a
 * little tree or a pineapple with a face, as in the app's garden
 * (lib/ui/features/habits/garden_scene.dart). For the home screen widget.
 * No state, any thread. Sizes are in the canvas's own units, like NightArt.
 */
object GardenArt {
    private const val GREEN = 0x4E9A48

    /** Grass from about [y] down to [h], with small flowers and fireflies. */
    fun meadow(c: Canvas, w: Float, h: Float, y: Float, seed: Int) {
        val hill = Path().apply {
            moveTo(0f, h)
            for (i in 0..40) {
                val x = w * i / 40
                lineTo(x, y - 3.5f * sin(x / 60 + 0.6f))
            }
            lineTo(w, h)
            close()
        }
        c.save()
        c.clipPath(hill)
        val top = y - 4
        c.drawRect(0f, top, w, h, linear(0f, top, 0f, h, 0f to col(0x1F4450), 0.35f to col(0x1A3B42), 1f to col(0x0F2628)))
        glow(c, w * 0.55f, y + 6, 150f, 0xFFB060, 0.10f) // the light of the windows
        val blade = line(0, 1f)
        val curve = Path()
        for (i in 0 until (w * (h - y) / 340).roundToInt()) {
            val t = hash(i, seed + 70)
            val x = hash(i, seed + 71) * w
            val foot = y + 4 + t * (h - y)
            val tall = 5 + 6 * t
            blade.color = col(if (i % 3 == 0) 0x2A5258 else 0x3F6E72, 0.55f)
            curve.reset()
            curve.moveTo(x, foot)
            curve.quadTo(x + 1, foot - tall * 0.6f, x + 4 - 8 * hash(i, seed + 72), foot - tall)
            c.drawPath(curve, blade)
        }
        val petal = fill(col(0x9FB0E0))
        val heart = fill(col(0xE0A030))
        for (i in 0 until (w * (h - y) / 5200).roundToInt()) {
            val x = hash(i, seed + 121) * w
            val at = y + 8 + hash(i, seed + 122) * (h - y - 12)
            for (k in 0 until 5) c.drawCircle(x + cos(k * 1.257f) * 1.5f, at + sin(k * 1.257f) * 1.5f, 1.1f, petal)
            c.drawCircle(x, at, 0.9f, heart)
        }
        val fly = fill(col(0xF6FFD0))
        for (i in 0 until (w * (h - y) / 9500).roundToInt()) {
            val x = hash(i, seed + 140) * w
            val at = y + 10 + hash(i, seed + 141) * (h - y - 18)
            glow(c, x, at, 10f, 0xE6FF8A, 0.55f)
            c.drawCircle(x, at, 1.2f, fly)
        }
        c.restore()
    }

    // ------------------------------------------------------------------ plants

    /*
     * A grown plant is about 80 units high, its foot at 0,0. [g]: how big (0 to 1), [o]: how far
     * its flowers are open.
     */

    /**
     * A plant in a box of [w] x [h]: [form] 0 flower number [kind], 1 tree, 2 pineapple. [share] of
     * today is done: it grows with it, from a sprout to full bloom with a warm light around it.
     */
    fun plant(c: Canvas, w: Float, h: Float, form: Int, kind: Int, share: Float) {
        val s = share.coerceIn(0f, 1f)
        val g = if (s >= 1f) 0.95f else 0.18f + 0.55f * s
        // The highest one, a sunflower in bloom, just fits; small ones are drawn larger.
        val size = h / 28 * when {
            form == 2 -> 0.33f
            form == 1 && g >= 0.24f -> (20f + 4.7f * s) / treeTall(g) // its crown stays in the picture
            else -> 0.236f + 0.24f * (1 - g)
        }
        c.save()
        c.translate(w / 2, h - 4 * h / 28)
        if (s >= 1f) glow(c, 0f, -h * 0.42f, h * 0.56f, 0xFFE48A, 0.42f)
        c.scale(size, size)
        val bed = Path().apply {
            moveTo(-24f, 2f)
            quadTo(0f, -15f, 24f, 2f)
            quadTo(0f, 8f, -24f, 2f)
        }
        c.drawPath(bed, linear(0f, -7f, 0f, 6f, 0f to col(0x7A5440), 1f to col(0x3A241A)))
        c.translate(0f, -4f)
        val o = if (s >= 1f) 1f else 0.45f
        when {
            form == 1 -> tree(c, g, s, kind)
            form == 2 -> pineapple(c, g, s, kind)
            g < 0.24f -> sprout(c, g)
            kind == 0 -> sunflower(c, g, o)
            kind == 1 -> lavender(c, g, o)
            kind == 2 -> tulips(c, g, o)
            kind == 3 -> roses(c, g, o)
            kind == 4 -> daisies(c, g, o)
            else -> bells(c, g, o)
        }
        c.restore()
    }

    private val LEAF = Path().apply {
        moveTo(0f, 0f)
        quadTo(0.42f, -1.5f, 1f, 0f)
        quadTo(0.42f, 1f, 0f, 0f)
    }
    private val PETAL = Path().apply {
        moveTo(0f, -0.15f)
        quadTo(-1f, -0.62f, 0f, -1f)
        quadTo(1f, -0.62f, 0f, -0.15f)
    }

    private fun turn(angle: Float): Float = angle * 180 / PI.toFloat()

    private fun leaf(c: Canvas, x: Float, y: Float, long: Float, angle: Float, rgb: Int, fat: Float) {
        c.save()
        c.translate(x, y)
        c.rotate(turn(angle))
        c.scale(long, long * fat)
        c.drawPath(
            LEAF,
            linear(0f, -0.8f, 0f, 0.6f, 0f to col(mix(rgb, 0xE8FFB0, 0.38f)), 0.55f to col(rgb), 1f to col(mix(rgb, 0x06281A, 0.40f))),
        )
        c.restore()
    }

    private fun stem(c: Canvas, h: Float, bend: Float, wide: Float, rgb: Int) {
        val path = Path().apply {
            moveTo(0f, 0f)
            quadTo(0f, -h * 0.5f, bend, -h)
        }
        c.drawPath(path, line(col(mix(rgb, 0xE8FFB0, 0.10f)), wide).apply { strokeCap = Paint.Cap.ROUND })
    }

    private fun ball(c: Canvas, x: Float, y: Float, r: Float, rgb: Int) {
        val light = radial(
            x - r * 0.35f, y - r * 0.4f, r * 1.5f,
            0f to col(mix(rgb, 0xFFFFFF, 0.42f)), 0.5f to col(rgb), 1f to col(mix(rgb, 0x1A0820, 0.45f)),
        )
        c.drawCircle(x, y, r, light)
    }

    /** [n] petals in a ring, [long] from the middle, half [wide] across. */
    private fun ring(c: Canvas, n: Int, long: Float, wide: Float, tip: Int, root: Int, first: Float, o: Float) {
        val paint = linear(0f, 0f, 0f, -1f, 0f to col(root), 1f to col(tip))
        for (i in 0 until n) {
            c.save()
            c.rotate(turn(first + i * 2 * PI.toFloat() / n))
            c.scale(wide, long * (0.55f + 0.45f * o))
            c.drawPath(PETAL, paint)
            c.restore()
        }
    }

    /** Light and dark colour of the blossoms of trees and pineapples, by plant number. */
    private val BLOSSOMS = arrayOf(
        0xFFD6E6 to 0xF07AA8, 0xFFFFFF to 0xE6D2F0, 0xFFE9A8 to 0xF2A63A,
        0xFFD2BC to 0xF0784E, 0xE6D8FF to 0x9A78E0, 0xFFC8C8 to 0xE0506A,
    )

    /** A little tree; its blossoms open with [share]. */
    private fun trunk(g: Float): Float = 60 * (1 - exp(-g * 2.9f))

    private fun crown(g: Float): Float = 12.5f + 12.5f * (g - 0.28f).coerceAtLeast(0f) / 0.72f

    /** From the foot of the bed to the highest leaf. */
    private fun treeTall(g: Float): Float = trunk(g) + 1.27f * crown(g) + 13f

    private fun tree(c: Canvas, g: Float, share: Float, kind: Int) {
        val h = trunk(g)
        val (tip, root) = BLOSSOMS[kind % BLOSSOMS.size]
        stem(c, h * 0.9f, 1f, 3f + 4f * g, 0x8A5E40)
        if (g < 0.24f) {
            for ((t, a) in listOf(0.5f to -0.5f, 0.62f to -2.6f, 0.86f to -0.9f, 0.9f to -2.2f)) {
                leaf(c, 0f, -h * t, 13f, a, GREEN, 0.42f)
            }
            return
        }
        val r = crown(g)
        val y = -h - r * 0.12f
        for ((dx, dy, k) in CROWN) ball(c, dx * r, y + dy * r, k * r, 0x3F8A44)
        for (i in 0 until 26) {
            val a = i * 2.4f
            val q = sqrt((i + 0.5f) / 26) * r
            leaf(c, cos(a) * q, y - r * 0.2f + sin(a) * q * 0.95f, 9f, a + 0.5f, if (i % 3 == 0) 0x8ACB5C else 0x56A048, 0.42f)
        }
        val open = fill(col(mix(tip, root, 0.3f)))
        val heart = fill(col(0xFFD050))
        for (i in 0 until (16 * share).roundToInt()) {
            val a = i * 2.4f + 0.6f
            val q = sqrt((i + 0.5f) / 16) * r
            val x = cos(a) * q
            val at = y - r * 0.2f + sin(a) * q * 0.95f
            for (k in 0 until 5) c.drawCircle(x + cos(k * 1.257f) * 2.6f, at + sin(k * 1.257f) * 2.6f, 2.1f, open)
            c.drawCircle(x, at, 1.4f, heart)
        }
    }

    /** The crown of a tree: x, y and radius of its parts, in crowns. */
    private val CROWN = listOf(
        Triple(-0.55f, 0.10f, 0.52f), Triple(0.55f, 0.05f, 0.52f), Triple(-0.30f, -0.42f, 0.50f),
        Triple(0.34f, -0.45f, 0.48f), Triple(0f, -0.05f, 0.62f), Triple(0f, -0.75f, 0.40f),
    )

    /** A pineapple with a face: asleep in the earth, awake from about a third of the day on, laughing when done. */
    private fun pineapple(c: Canvas, g: Float, share: Float, kind: Int) {
        val done = share >= 1f
        val awake = share >= 0.35f
        val k = 0.8f + 0.42f * g
        val w = 15 * k
        val h = 17 * k
        val rise = 0.34f + 0.66f * share
        val (tip, root) = BLOSSOMS[kind % BLOSSOMS.size]
        c.save()
        c.clipRect(-60f, -140f, 60f, 1f)
        c.translate(0f, -h * rise + 3 + (1 - rise) * h * 0.55f)
        val top = -h + 1.5f
        val long = 8 + 14 * share
        for (a in floatArrayOf(-2.75f, -0.39f, -2.15f, -1.0f)) leaf(c, 0f, top + 1, long, a, 0x5FB04E, 0.4f)
        if (done) {
            c.save()
            c.translate(0f, top - 13)
            ring(c, 8, 13 * k, 5 * k, tip, root, 0.2f, 1f)
            ball(c, 0f, 0f, 3.6f * k, 0xFFD050)
            c.restore()
        }
        val body = Path().apply {
            moveTo(0f, -h)
            cubicTo(w * 0.85f, -h, w * 1.12f, -h * 0.1f, w, h * 0.35f)
            cubicTo(w * 0.86f, h * 0.95f, -w * 0.86f, h * 0.95f, -w, h * 0.35f)
            cubicTo(-w * 1.12f, -h * 0.1f, -w * 0.85f, -h, 0f, -h)
            close()
        }
        c.drawPath(
            body,
            radial(-w * 0.4f, -h * 0.55f, h * 2.1f, 0f to col(0xD8FAC0), 0.35f to col(0xA6E38E), 0.75f to col(0x6DBB62), 1f to col(0x3F8A4C)),
        )
        c.save()
        c.clipPath(body)
        val skin = line(col(0x3F8A4C, 0.35f), 0.9f)
        for (i in -4..4) {
            c.drawLine(i * w * 0.5f - h, h, i * w * 0.5f + h, -h, skin)
            c.drawLine(i * w * 0.5f + h, h, i * w * 0.5f - h, -h, skin)
        }
        c.restore()
        val ink = line(col(0x1D2A1E), 2.2f * k).apply { strokeCap = Paint.Cap.ROUND }
        val y = -h * 0.14f
        for (side in floatArrayOf(-1f, 1f)) {
            val x = side * w * 0.38f
            when {
                done -> c.drawArc(RectF(x - 2.9f * k, y - 1.3f * k, x + 2.9f * k, y + 4.5f * k), 200f, 140f, false, ink)
                awake -> c.drawCircle(x, y, 2.2f * k, fill(col(0x1D2A1E)))
                else -> c.drawArc(RectF(x - 2.6f * k, y - 3.6f * k, x + 2.6f * k, y + 1.6f * k), 20f, 140f, false, ink)
            }
        }
        if (awake) c.drawArc(RectF(-3.4f * k, -h * 0.05f, 3.4f * k, h * 0.33f), 20f, 140f, false, ink)
        c.restore()
        // Earth in front of its feet.
        val earth = Path().apply {
            moveTo(-19f, 3f)
            quadTo(-12f, -3.4f, -3f, -1.6f)
            quadTo(6f, -4f, 19f, 3f)
            quadTo(0f, 8f, -19f, 3f)
        }
        c.drawPath(earth, linear(0f, -4f, 0f, 5f, 0f to col(0x6E4A36), 1f to col(0x3A241A)))
    }

    private fun sprout(c: Canvas, g: Float) {
        val h = 5 + 44 * g
        stem(c, h, 0.5f, 1.8f, GREEN)
        leaf(c, 0.5f, -h, 7 + 22 * g, -2.5f, GREEN, 0.42f)
        leaf(c, 0.5f, -h, 7 + 22 * g, -0.64f, GREEN, 0.42f)
    }

    private fun sunflower(c: Canvas, g: Float, o: Float) {
        val h = 74 * g
        stem(c, h, 2f, 2.2f + 1.6f * g, GREEN)
        for (i in 1..3) leaf(c, 0f, -h * i * 0.25f, (24 - 4 * i) * g, if (i % 2 == 1) -0.5f else -2.64f, GREEN, 0.42f)
        c.save()
        c.translate(2f, -h)
        val r = 11 + 10 * g
        ring(c, 16, r, r * 0.20f, 0xF09A14, 0xD87008, 0.2f, o)
        ring(c, 15, r * 0.86f, r * 0.19f, 0xFFD23C, 0xF09A14, 0f, o)
        ball(c, 0f, 0f, r * 0.42f, 0x6A3A18)
        c.restore()
    }

    private fun lavender(c: Canvas, g: Float, o: Float) {
        val n = 3 + (6 * g).roundToInt()
        for (i in 0 until n) {
            val f = (i - (n - 1) / 2f) / (n - 1)
            val h = (66 - 26 * abs(f) - 6 * hash(i, 2)) * g
            val bend = f * 46 * g
            stem(c, h, bend, 1.6f, 0x6A9A6A)
            val m = (4 + 8 * g).roundToInt()
            for (k in 0 until m) {
                val t = 1 - k * 0.045f
                val r = (1.2f + 2.1f * g) * (0.55f + 0.45f * o)
                val rgb = if (k % 2 == 1) 0xA478EA else 0x8458D0
                ball(c, bend * t * t - r * 0.85f, -h * t, r, rgb)
                ball(c, bend * t * t + r * 0.85f, -h * t + 1, r, rgb)
            }
        }
    }

    private val TULIPS = intArrayOf(0xF0485C, 0xF58A3A, 0xE85A9A)

    private fun tulips(c: Canvas, g: Float, o: Float) {
        val n = if (g < 0.45f) 1 else 3
        for (i in intArrayOf(1, 2, 0)) {
            if (i >= n) continue
            val f = floatArrayOf(0f, -0.34f, 0.34f)[i]
            val h = (62 - 30 * abs(f)) * g
            val bend = f * 46
            stem(c, h, bend, 2.6f, GREEN)
            leaf(c, 0f, 0f, 30 * g + 6, -1.92f + f * 1.4f, GREEN, 0.22f)
            leaf(c, 0f, 0f, 25 * g + 5, -1.15f + f * 1.4f, GREEN, 0.22f)
            val r = 7f + 7.5f * g
            val w = r * (0.62f + 0.30f * o)
            c.save()
            c.translate(bend, -h)
            c.rotate(turn(f * 0.8f))
            for ((dx, dark) in listOf(-0.45f to 0.18f, 0.45f to 0.30f, 0f to 0f)) {
                val rgb = mix(TULIPS[i], 0x40081C, dark)
                val cup = Path().apply {
                    moveTo(0f, r * 0.25f)
                    cubicTo(dx * w - w * 0.95f, r * 0.1f, dx * w - w * 0.75f, -r * 1.1f, dx * w * (1 + 0.6f * o), -r * 1.55f)
                    cubicTo(dx * w + w * 0.75f, -r * 1.1f, dx * w + w * 0.95f, r * 0.1f, 0f, r * 0.25f)
                }
                c.drawPath(cup, linear(0f, -r * 1.5f, 0f, r * 0.3f, 0f to col(mix(rgb, 0xFFE0C0, 0.35f)), 1f to col(rgb)))
            }
            c.restore()
        }
    }

    private fun roses(c: Canvas, g: Float, o: Float) {
        val h = 52 * g
        val r = 9 + 19 * g
        stem(c, h * 0.6f, 0f, 3f, 0x7A5A3A)
        val y = -h * 0.62f - r * 0.35f
        c.drawOval(RectF(-r, y - r * 0.88f, r, y + r * 0.88f), fill(col(0x1E4E30)))
        for (i in 0 until 26) {
            val a = i * 2.4f
            val q = sqrt(i / 26f)
            leaf(c, cos(a) * q * r, y + sin(a) * q * r * 0.9f, 8 + 6 * g, a + 0.4f, if (i % 3 == 0) 0x5AA850 else 0x3F8A44, 0.42f)
        }
        val n = (2 + 7 * g).roundToInt()
        for (i in 0 until n) {
            val a = i * 2.4f + 0.7f
            val q = sqrt((i + 0.4f) / n) * 0.8f
            ball(c, cos(a) * q * r, y + sin(a) * q * r * 0.9f, (4 + 3 * g) * (0.62f + 0.38f * o), 0xE8506E)
        }
    }

    private fun daisies(c: Canvas, g: Float, o: Float) {
        for (i in 0 until 6) leaf(c, (i - 2.5f) * 2, 0f, 15 * g + 6, -1.57f + (i - 2.5f) * 0.36f, GREEN, 0.2f)
        val n = if (g < 0.5f) 2 else 4
        for (i in 0 until n) {
            val f = (i - (n - 1) / 2f) / n
            val h = (62 - 28 * abs(f) - 10 * hash(i, 6)) * g
            val bend = f * 58 * g
            stem(c, h, bend, 1.7f, GREEN)
            c.save()
            c.translate(bend, -h)
            c.scale(1f, 0.9f)
            val r = 6.5f + 7.5f * g
            ring(c, 12, r, r * 0.22f, 0xFFFFFF, 0xD8E0F4, i.toFloat(), o)
            ball(c, 0f, 0f, r * 0.36f, 0xFFC63A)
            c.restore()
        }
    }

    private fun bells(c: Canvas, g: Float, o: Float) {
        val n = if (g < 0.5f) 1 else 3
        for (i in intArrayOf(1, 2, 0)) {
            if (i >= n) continue
            val f = floatArrayOf(0f, -1f, 1f)[i]
            val h = (72 - 15 * abs(f)) * g
            val bend = f * 15 * g
            stem(c, h, bend, 2.2f, GREEN)
            leaf(c, 0f, 0f, 27 * g + 5, -2.07f + f * 0.7f, GREEN, 0.30f)
            leaf(c, 0f, 0f, 24 * g + 5, -1.07f + f * 0.7f, GREEN, 0.30f)
            val m = max(2, (2 + 5 * g).roundToInt())
            for (k in m - 1 downTo 0) {
                val t = 1 - k * 0.11f
                val r = (2 + 4 * g) * (0.40f + 0.60f * k / m) * (0.7f + 0.3f * o) + 1
                c.save()
                c.translate(bend * t * t, -h * t)
                c.rotate(if (k % 2 == 1) -43f else 43f)
                val cup = Path().apply {
                    moveTo(-r * 0.35f, 0f)
                    cubicTo(-r * 0.9f, r * 0.5f, -r * 0.7f, r * 1.5f, -r * 1.05f, r * 2)
                    quadTo(0f, r * 2.45f, r * 1.05f, r * 2)
                    cubicTo(r * 0.7f, r * 1.5f, r * 0.9f, r * 0.5f, r * 0.35f, 0f)
                }
                c.drawPath(cup, linear(-r, 0f, r, 0f, 0f to col(0x9CC0FF), 1f to col(0x5A72DC)))
                c.restore()
            }
        }
    }
}
