package com.ewbrother.app.art

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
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
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin

/**
 * What an alert shows while it rings; picked (or drawn by lot) when it is made. The database keeps
 * the index: only add at the end. The same four are in Dart's AlertLook.
 */
enum class AlertLook {
    LIGHTHOUSE, ROOSTER, OWL, LANTERNS;

    companion object {
        fun of(index: Int): AlertLook = entries.getOrElse(index) { LIGHTHOUSE }
    }
}

/**
 * The part of the drawing that is on the screen, in the drawing's own units. The things that matter
 * stand between x 0 and 360 and y 185 and 530, wherever the clock and the title leave that room;
 * the picture goes on to the edges. [px]: pixels per unit.
 */
class AlertFrame(val left: Float, val top: Float, val right: Float, val bottom: Float, val px: Float) {
    val wide get() = right - left
}

/**
 * One picture of the alert screen, from far to near: [back] and [front] stand still and are painted
 * once, [between] and [over] move ([t] = seconds since the picture came up). It keeps its paints, so
 * a frame makes no new gradients. Made and painted once on a thread of its own, moved on the main one.
 */
abstract class AlertScene(protected val f: AlertFrame) {
    /** Whether [front] paints anything. */
    open val hasFront = true

    abstract fun back(c: Canvas)
    open fun front(c: Canvas) {}
    open fun between(c: Canvas, t: Float) {}
    abstract fun over(c: Canvas, t: Float)

    protected fun page(c: Canvas, p: Paint, from: Float = f.top, to: Float = f.bottom) {
        c.drawRect(f.left, from, f.right, to, p)
    }

    protected fun stars(c: Canvas, n: Int, to: Float, strength: Float, seed: Int = 0) {
        val p = fill()
        for (i in 0 until n) {
            p.color = col(if (hash(i, seed + 3) > 0.7f) 0xFFE6C4 else 0xDCE8FF, (0.2f + 0.7f * hash(i, seed)) * strength)
            val y = f.top + hash(i, seed + 2).pow(1.2f) * (to - f.top)
            c.drawCircle(f.left + hash(i, seed + 1) * f.wide, y, 0.35f + 0.8f * hash(i, seed + 4).pow(2), p)
        }
    }

    companion object {
        /** The seconds a picture stands at when the phone's animations are off. */
        const val STILL = 62.2f

        /** The colours of the sky before the picture is ready: top and bottom. */
        fun plain(look: AlertLook): Pair<Int, Int> = when (look) {
            AlertLook.LIGHTHOUSE -> 0x070F2A to 0x16305C
            AlertLook.ROOSTER -> 0x2A2A66 to 0x7A4A8C
            AlertLook.OWL -> 0x0A1626 to 0x143640
            AlertLook.LANTERNS -> 0x0C1030 to 0x2A2560
        }

        fun of(look: AlertLook, f: AlertFrame): AlertScene = when (look) {
            AlertLook.LIGHTHOUSE -> Lighthouse(f)
            AlertLook.ROOSTER -> Rooster(f)
            AlertLook.OWL -> Owl(f)
            AlertLook.LANTERNS -> Lanterns(f)
        }
    }
}

// ---------------------------------------------------------------------------- tools

private val ADD = PorterDuffXfermode(PorterDuff.Mode.ADD)

private fun smooth(from: Float, to: Float, v: Float): Float {
    val t = ((v - from) / (to - from)).coerceIn(0f, 1f)
    return t * t * (3 - 2 * t)
}

private fun degrees(radians: Float) = (radians * 180 / PI).toFloat()

/** A closed shape through x, y, x, y, ... */
private fun shape(vararg p: Float) = Path().apply {
    moveTo(p[0], p[1])
    for (i in 2 until p.size step 2) lineTo(p[i], p[i + 1])
    close()
}

private fun round(l: Float, t: Float, w: Float, h: Float) = RectF(l, t, l + w, t + h)

private inline fun Canvas.at(x: Float, y: Float, turn: Float = 0f, sx: Float = 1f, sy: Float = sx, draw: () -> Unit) {
    save()
    translate(x, y)
    if (turn != 0f) rotate(turn)
    scale(sx, sy)
    draw()
    restore()
}

/** A soft light that moves: painted once, then only stamped. */
private class Light(rgb: Int) {
    private val dot: Bitmap = Bitmap.createBitmap(SIZE, SIZE, Bitmap.Config.ARGB_8888).also {
        val r = SIZE / 2f
        Canvas(it).drawCircle(r, r, r, radial(r, r, r, 0f to col(rgb), 0.45f to col(rgb, 0.32f), 1f to col(rgb, 0f)))
    }
    private val paint = Paint(Paint.FILTER_BITMAP_FLAG).apply { xfermode = ADD }
    private val box = RectF()

    fun draw(c: Canvas, x: Float, y: Float, r: Float, alpha: Float) {
        if (alpha <= 0.004f || r <= 0f) return
        paint.alpha = (alpha.coerceAtMost(1f) * 255).toInt()
        box.set(x - r, y - r, x + r, y + r)
        c.drawBitmap(dot, null, box, paint)
    }

    private companion object {
        const val SIZE = 96
    }
}

private fun fir(c: Canvas, x: Float, base: Float, h: Float, p: Paint) {
    for (k in 0 until 3) {
        val y = base - h * k * 0.27f
        val half = h * (0.34f - 0.08f * k)
        c.drawPath(shape(x - half, y, x, y - h * 0.52f, x + half, y), p)
    }
}

// ---------------------------------------------------------------------------- the lighthouse

/** A lighthouse on its rock in a rough sea: the light goes round, waves break, a paper boat rides them. */
private class Lighthouse(f: AlertFrame) : AlertScene(f) {

    /** A row of steep waves with foam on their crests, running to the left. */
    private inner class Wave(
        private val y: Float, private val high: Float, private val long: Float, private val phase: Float,
        private val speed: Float, top: Int, deep: Int, private val foam: Float,
    ) {
        private val body = linear(0f, y - high, 0f, y + 90, 0f to col(top), 1f to col(deep))
        private val path = Path()

        fun at(x: Float, t: Float): Float {
            val a = x / long + phase + t * speed
            return y - high * ((0.5f + 0.5f * sin(a)).pow(2.2f) + 0.25f * sin(a * 2.3f + phase))
        }

        fun draw(c: Canvas, t: Float) {
            path.rewind()
            path.moveTo(f.left, f.bottom)
            var x = f.left
            while (x < f.right + STEP) {
                path.lineTo(x, at(x, t))
                x += STEP
            }
            path.lineTo(x, f.bottom)
            path.close()
            c.drawPath(path, body)
            // Foam where the crest is steepest, thicker towards its top.
            x = f.left
            while (x < f.right) {
                val g = (0.5f + 0.5f * sin(x / long + phase + t * speed)).pow(3)
                if (g > 0.12f) {
                    crest.color = col(0xE2F4FF, foam * g)
                    crest.strokeWidth = 0.6f + 2.6f * g
                    c.drawLine(x, at(x, t) + 0.6f, x + STEP, at(x + STEP, t) + 0.6f, crest)
                }
                x += STEP
            }
            // Small ripples on its face.
            path.rewind()
            for (i in 0 until 16) {
                val rx = f.left + hash(i, y.toInt()) * f.wide
                val ry = at(rx, t) + 8 + hash(i, y.toInt() + 1) * 34
                path.moveTo(rx - 9, ry + 2)
                path.quadTo(rx, ry - 2, rx + 10, ry + 1)
            }
            c.drawPath(path, ripple)
        }
    }

    private val crest = line(0, 1f)
    private val ripple = line(col(0xC8E8FF, 0.11f), 1f)
    private val far = listOf(
        Wave(462f, 9f, 26f, 0.4f, 0.7f, 0x3E6A92, 0x1E4470, 0.35f),
        Wave(478f, 13f, 34f, 2.2f, 0.9f, 0x2E5C88, 0x173A64, 0.5f),
    )
    private val near = Wave(502f, 17f, 42f, 4.4f, 1.1f, 0x24507E, 0x10294E, 0.75f)
    private val nearest = listOf(
        Wave(548f, 14f, 52f, 1.2f, 1.0f, 0x1A416E, 0x0B1C3C, 0.55f),
        Wave(610f, 12f, 60f, 3.6f, 0.8f, 0x133258, 0x081530, 0.28f),
    )
    private val shade = linear(0f, 590f, 0f, 800f, 0f to col(0x070F28, 0f), 0.5f to col(0x070F28, 0.72f), 1f to col(0x060C20, 0.9f))
    private val beam = radial(LX, LY, 330f, 0f to col(0xFFE296, 0.30f), 0.5f to col(0xFFCE78, 0.12f), 1f to col(0xFFC86E, 0f))
        .apply { xfermode = ADD }
    private val cone = Path()
    private val lamp = Light(0xFFC860)
    private val white = Light(0xFFF0C0)
    private val drop = fill()
    private val gull = line(col(0xF0F6FF, 0.85f), 1.8f).apply { strokeCap = Paint.Cap.ROUND }
    private val wings = Path()
    private val hull = fill(col(0xF6EEDC))
    private val sail = fill(col(0xE2D6C0))
    private val fold = fill(col(0xC8B8A6))
    private val hullShape = shape(-19f, 0f, 19f, 0f, 12f, 10f, -12f, 10f)
    private val sailShape = shape(-10f, 0f, 0f, -15f, 10f, 0f)
    private val foldShape = shape(0f, -15f, 10f, 0f, 0f, 0f)

    override fun back(c: Canvas) {
        page(c, linear(0f, f.top, 0f, 470f, 0f to col(0x070F2A), 0.5f to col(0x16305C), 0.85f to col(0x3C5E8C), 1f to col(0x6E86A8)))
        stars(c, 170, 360f, 0.9f)
        for (i in 0 until 9) {
            glow(c, f.left + hash(i, 41) * f.wide, 330 + hash(i, 42) * 110, 70 + 40 * hash(i, 43), 0x7A8AC0, 0.10f)
        }
    }

    override fun between(c: Canvas, t: Float) {
        // Two beams, one behind the other: long at the sides, short and wide towards you.
        for (k in 0..1) {
            val a = t * TURN + k * PI.toFloat()
            val side = cos(a)
            val bright = abs(side).pow(0.6f)
            if (bright < 0.05f) continue
            beam.alpha = (bright * 255).toInt()
            val x = LX + side * 520
            val y = LY - side * 84
            for (q in 0 until 4) {
                val half = (66 + 40 * max(0f, sin(a))) * (1 - q * 0.22f)
                cone.rewind()
                cone.moveTo(LX, LY)
                cone.lineTo(x, y - half)
                cone.lineTo(x, y + half)
                cone.close()
                c.drawPath(cone, beam)
            }
        }
        far.forEach { it.draw(c, t) }
    }

    override fun front(c: Canvas) {
        c.drawPath(
            shape(94f, 522f, 106f, 486f, 122f, 476f, 132f, 458f, 156f, 452f, 204f, 450f, 226f, 458f, 236f, 474f, 256f, 482f, 268f, 522f),
            linear(0f, 450f, 0f, 520f, 0f to col(0x5A5670), 1f to col(0x1E2038)),
        )
        c.drawPath(shape(132f, 458f, 156f, 452f, 150f, 480f, 126f, 490f), fill(col(0xFFE6BE, 0.12f)))
        c.drawPath(shape(204f, 450f, 226f, 458f, 216f, 486f, 200f, 470f), fill(col(0x060818, 0.25f)))
        // The keeper's hut.
        c.drawRect(208f, 430f, 242f, 458f, fill(col(0xB8A8A8)))
        c.drawPath(shape(204f, 431f, 225f, 414f, 246f, 431f), fill(col(0x8A3E48)))
        glow(c, 225f, 444f, 20f, 0xFFA840, 0.6f)
        c.drawRect(220f, 438f, 230f, 449f, fill(col(0xFFDC90)))
        c.drawRect(224.5f, 438f, 225.5f, 449f, fill(col(0x3C1E28, 0.7f)))
        // The tower, wider towards its foot.
        c.save()
        c.clipPath(shape(LX - 13, 262f, LX + 13, 262f, LX + 25, 456f, LX - 25, 456f))
        c.drawRect(140f, 250f, 220f, 460f, fill(col(0xEFE6DC)))
        val red = fill(col(0xC84A4A))
        for (y in intArrayOf(286, 342, 398)) c.drawRect(140f, y.toFloat(), 220f, y + 28f, red)
        c.drawRect(
            140f, 250f, 220f, 460f,
            linear(LX - 24, 0f, LX + 24, 0f, 0f to col(0x141032, 0.30f), 0.35f to col(0xFFFFFF, 0.10f), 1f to col(0x0E0C2C, 0.66f)),
        )
        c.restore()
        for ((y, on) in listOf(276f to true, 322f to true, 380f to false)) {
            if (on) glow(c, LX, y + 5, 14f, 0xFFB050, 0.6f)
            c.drawRoundRect(round(LX - 3.4f, y, 6.8f, 11f), 3.4f, 3.4f, fill(col(if (on) 0xFFDC90 else 0x2A2A4C)))
        }
        c.drawRoundRect(round(LX - 6, 434f, 12f, 20f), 6f, 6f, fill(col(0x3A2430)))
        // The gallery, the lamp room and its cap.
        val dark = fill(col(0x2A2440))
        c.drawRect(LX - 20, 256f, LX + 20, 262f, dark)
        val rail = line(col(0x4A4468), 1.3f)
        for (q in -18..18 step 6) c.drawLine(LX + q, 256f, LX + q, 247f, rail)
        c.drawLine(LX - 19, 247f, LX + 19, 247f, rail)
        glow(c, LX, LY, 110f, 0xFFC860, 0.45f)
        c.drawRect(LX - 10, 224f, LX + 10, 256f, fill(col(0xFFF6D4)))
        val bar = line(col(0x2A2440), 1.6f)
        for (q in floatArrayOf(-10f, -3.4f, 3.4f, 10f)) c.drawLine(LX + q, 224f, LX + q, 256f, bar)
        val cap = Path().apply {
            moveTo(LX - 14, 225f)
            quadTo(LX - 10, 208f, LX, 206f)
            quadTo(LX + 10, 208f, LX + 14, 225f)
            close()
        }
        c.drawPath(cap, linear(LX - 14, 0f, LX + 14, 0f, 0f to col(0xD05A54), 1f to col(0x6A2438)))
        c.drawCircle(LX, 204f, 2.6f, fill(col(0xE8C878)))
    }

    override fun over(c: Canvas, t: Float) {
        // The lamp, and a flash each time a beam looks straight at you.
        val facing = abs(sin(t * TURN)).pow(14)
        lamp.draw(c, LX, LY, 70 + 90 * facing, 0.40f + 0.45f * facing)
        white.draw(c, LX, LY, 34 + 40 * facing, 0.75f)

        // The boat rides the wave behind the near one.
        val by = near.at(BOAT, t) - 5
        val tilt = degrees((near.at(BOAT + 9, t) - near.at(BOAT - 9, t)) / 18) * 0.7f
        c.at(BOAT, by, tilt) {
            c.drawPath(hullShape, hull)
            c.drawPath(sailShape, sail)
            c.drawPath(foldShape, fold)
        }
        near.draw(c, t)
        // Spray, thrown up on both sides of the rock.
        for (i in 0 until 46) {
            val d = if (i % 2 == 0) -1 else 1
            val k = (t / 2.4f + (if (d > 0) 0.45f else 0f) + 0.16f * hash(i, 81)) % 1f
            val x = 180 + d * (72 + 26 * hash(i, 83) + 22 * k)
            val y = 500 - (60 + 70 * hash(i, 85)) * k + 78 * k * k
            drop.color = col(0xECF8FF, (0.3f + 0.6f * hash(i, 82)) * (1 - k) * min(1f, k * 8))
            c.drawCircle(x, y, 0.7f + 1.7f * hash(i, 84), drop)
        }
        nearest.forEach { it.draw(c, t) }
        page(c, shade, 590f)
        for (i in 0 until 3) {
            val s = floatArrayOf(1f, 0.7f, 0.85f)[i]
            val x = floatArrayOf(66f, 92f, 300f)[i] + 16 * sin(t * 0.22f + i)
            val y = floatArrayOf(262f, 276f, 302f)[i] + 5 * sin(t * 0.5f + i * 2)
            val beat = 4 + 3 * sin(t * 3.2f + i * 1.7f)
            wings.rewind()
            wings.moveTo(-10f, -beat)
            wings.quadTo(-4f, -beat - 4, 0f, 0f)
            wings.quadTo(4f, -beat - 4, 10f, -beat)
            c.at(x, y, 0f, s) { c.drawPath(wings, gull) }
        }
    }

    private companion object {
        const val LX = 180f
        const val LY = 236f
        const val BOAT = 58f
        const val STEP = 5f

        /** Radians a second: once round in about 7 s. */
        const val TURN = 0.9f
    }
}

// ---------------------------------------------------------------------------- the rooster

/** A rooster crows on a village roof while the sun comes up behind him. */
private class Rooster(f: AlertFrame) : AlertScene(f) {
    private val rays = Path().apply {
        for (i in 0 until 36) {
            val a = (i * PI / 18).toFloat()
            moveTo(0f, 0f)
            lineTo(700 * cos(a - 0.055f), 700 * sin(a - 0.055f))
            lineTo(700 * cos(a + 0.055f), 700 * sin(a + 0.055f))
            close()
        }
    }
    private val ray = radial(0f, 0f, 430f, 0f to col(0xFFDC8C, 0.42f), 0.55f to col(0xFFAA6E, 0.15f), 1f to col(0xFF966E, 0f))
        .apply { xfermode = ADD }
    private val sun = radial(0f, -20f, 110f, 0f to col(0xFFFBE2), 0.6f to col(0xFFE28A), 1f to col(0xFFB84A))
    private val warm = Light(0xFFC060)
    private val before = fill()
    private val cloud = Path().apply {
        addOval(RectF(-46f, -7f, 46f, 7f), Path.Direction.CW)
        addOval(RectF(-34f, -14f, 6f, 2f), Path.Direction.CW)
        addOval(RectF(-5f, -14f, 29f, 0f), Path.Direction.CW)
    }
    private val mist = linear(0f, -14f, 0f, 8f, 0f to col(0xFFECDC, 0.75f), 1f to col(0xFFA082, 0.45f))

    private class Feather(val path: Path, val paint: Paint)

    private val tail = TAIL.map { (x, y, bend, rgb) ->
        val path = Path().apply {
            moveTo(-14f, -14f)
            cubicTo(-26f, -46 - bend * 2, x * 0.72f, y - 14, x, y)
            cubicTo(x * 0.80f, y + 16, -34f, -18f, -16f, 0f)
            close()
        }
        Feather(path, linear(x, y, -14f, 0f, 0f to col(mix(rgb, 0xFFE0A0, 0.25f)), 1f to col(mix(rgb, 0x101830, 0.35f))))
    }
    private val body = Path().apply {
        moveTo(-24f, -22f)
        cubicTo(-22f, 8f, 4f, 18f, 20f, 4f)
        cubicTo(34f, -10f, 30f, -34f, 28f, -54f)
        cubicTo(27f, -68f, 36f, -72f, 33f, -80f)
        cubicTo(28f, -88f, 14f, -86f, 12f, -74f)
        cubicTo(8f, -50f, -6f, -32f, -24f, -22f)
        close()
    }
    private val coat = linear(-20f, 0f, 34f, 0f, 0f to col(0x7A2E2A), 0.45f to col(0xC85A34), 1f to col(0xF0A04A))
    private val hackle = List(34) { i ->
        val t = hash(i, 7)
        val x = 12 + 18 * hash(i, 8)
        val path = Path().apply {
            moveTo(x, -78 + t * 34)
            quadTo(x - 4, -60 + t * 34, x - 13 * t - 3, -44 + t * 36)
        }
        Feather(path, line(col(mix(0xFFD070, 0xD0602A, t), 0.8f), 1.7f))
    }
    private val wing = Path().apply {
        moveTo(10f, -22f)
        cubicTo(-4f, -32f, -22f, -20f, -34f, -12f)
        cubicTo(-20f, 8f, 6f, 8f, 12f, -8f)
        close()
    }
    private val wingCoat = linear(-30f, 0f, 12f, 0f, 0f to col(0x1E4A5C), 0.6f to col(0x8A3428), 1f to col(0xB84A30))
    private val quills = Path().apply {
        for (k in 0 until 4) {
            moveTo(6f - k * 3, -16f + k * 5)
            quadTo(-10f, -14f + k * 5, -27f + k * 4, -9 + k * 3.6f)
        }
    }
    private val quill = line(col(0xFFDCA0, 0.35f), 1.1f)
    private val comb = Path().apply {
        moveTo(11f, -80f)
        cubicTo(4f, -96f, 14f, -98f, 16f, -90f)
        cubicTo(16f, -104f, 26f, -102f, 26f, -92f)
        cubicTo(30f, -102f, 38f, -96f, 33f, -84f)
        quadTo(22f, -90f, 11f, -80f)
        close()
    }
    private val red = fill(col(0xE23A40))
    private val wattle = RectF(29f, -70f, 37f, -54f)
    private val beakTop = shape(32f, -81f, 49f, -86f, 35f, -74f)
    private val beakLow = shape(33f, -76f, 46f, -75f, 33f, -69f)
    private val gold = fill(col(0xFFC850))
    private val amber = fill(col(0xD8903A))
    private val ink = fill(col(0x1A1020))
    private val white = fill(col(0xFFFFFF))
    private val leg = line(col(0xE8A040), 2.8f).apply { strokeCap = Paint.Cap.ROUND }
    private val call = line(0, 1f).apply { strokeCap = Paint.Cap.ROUND }
    private val ring = RectF()

    override fun back(c: Canvas) {
        page(
            c,
            linear(
                0f, f.top, 0f, 500f,
                0f to col(0x2A2A66), 0.28f to col(0x7A4A8C), 0.55f to col(0xE07A78), 0.8f to col(0xFFB66A), 1f to col(0xFFE2A0),
            ),
        )
        stars(c, 54, 130f, 0.55f)
    }

    override fun between(c: Canvas, t: Float) {
        val rise = 1 - (1 - min(1f, t / 6)).pow(3)
        // Not quite day yet.
        if (rise < 1) {
            before.color = col(0x1E1440, 0.45f * (1 - rise))
            page(c, before, to = HILLS)
        }
        c.at(180f, 404 + 84 * (1 - rise)) {
            c.at(0f, 0f, t * 1.6f) {
                ray.alpha = ((0.35f + 0.65f * rise) * 255).toInt()
                c.drawPath(rays, ray)
            }
            warm.draw(c, 0f, 0f, 215 + 10 * sin(t * 1.4f), 0.55f)
            c.drawCircle(0f, 0f, 96f, sun)
        }
        for (i in 0 until 4) {
            c.at(CLOUDS[i * 3] + 14 * sin(t * 0.12f + i * 2), CLOUDS[i * 3 + 1], 0f, CLOUDS[i * 3 + 2]) { c.drawPath(cloud, mist) }
        }
    }

    override fun front(c: Canvas) {
        c.save()
        c.translate(f.left, 0f)
        NightArt.hills(c, f.wide, HILLS, 1.5f, MORNING, 3)
        c.restore()
        page(c, fill(col(0x5C3A5A)), HILLS, 488f)
        NightArt.houses(c, f.left - 8, f.right + 24, 486f, 1.5f, 14, 0.45f)
        page(c, linear(0f, 486f, 0f, 570f, 0f to col(0x5A3A56), 1f to col(0x3A2040)), 486f)

        // The roof he stands on, tile by tile.
        val far = 1200f // the slope goes on past both sides of any screen
        val drop = 104f / 160 * far
        val roof = shape(
            150 - far, 456 + drop, 150f, 456f, 212f, 456f, 212 + far, 456 + drop,
            212 + far, max(f.bottom, 456 + drop), 150 - far, max(f.bottom, 456 + drop),
        )
        c.drawPath(roof, linear(0f, 456f, 0f, 700f, 0f to col(0xA8484A), 0.4f to col(0x6A2C44), 1f to col(0x2A1634)))
        c.save()
        c.clipPath(roof)
        val tile = fill()
        val edge = line(col(0x280A1E, 0.35f), 1f)
        var row = 0
        while (458 + row * 13.4f < f.bottom) {
            val y = 458 + row * 13.4f
            val shade = mix(0xD0645A, 0x5A2440, min(1f, row / 12f))
            var x = floor(f.left / TILE) * TILE - (row % 2) * TILE / 2
            var i = 0
            while (x < f.right) {
                tile.color = col(mix(shade, 0x2A1030, 0.35f * hash(i + 9, row)), 0.9f)
                ring.set(x, y - TILE / 2, x + TILE, y + TILE / 2)
                c.drawArc(ring, 0f, 180f, true, tile)
                c.drawArc(ring, 0f, 180f, false, edge)
                x += TILE
                i++
            }
            row++
        }
        page(c, linear(0f, 520f, 0f, 640f, 0f to col(0x22102E, 0f), 1f to col(0x22102E, 0.88f)), 520f)
        c.restore()
        c.drawRoundRect(round(144f, 450f, 74f, 9f), 4.5f, 4.5f, linear(0f, 450f, 0f, 459f, 0f to col(0xF0A070), 1f to col(0x8A3A44)))
    }

    override fun over(c: Canvas, t: Float) {
        val at = t % CYCLE
        val crow = smooth(0f, 0.35f, at) * (1 - smooth(1.7f, 2.1f, at))
        c.at(174f, 424f, 0f, 1.3f) {
            for (d in FEET) {
                c.drawLine(d, 9f, d + 1, 26f, leg)
                c.drawLine(d - 6, 27f, d + 9, 27f, leg)
            }
            // Up on his toes, chest out, for every call.
            c.save()
            c.translate(4f, 16f)
            c.rotate(-7 * crow)
            c.scale(1 - 0.02f * crow, 1 + 0.05f * crow + 0.008f * sin(t * 2.6f))
            c.translate(-4f, -16f)
            tail.forEachIndexed { i, q ->
                c.at(-14f, -10f, 3 * sin(t * 1.7f + i * 0.5f) - 5 * crow) {
                    c.translate(14f, 10f)
                    c.drawPath(q.path, q.paint)
                }
            }
            c.drawPath(body, coat)
            c.save()
            c.clipPath(body)
            hackle.forEach { c.drawPath(it.path, it.paint) }
            c.restore()
            c.at(8f, -14f, (10 + 7 * sin(t * 16)) * crow) {
                c.translate(-8f, 14f)
                c.drawPath(wing, wingCoat)
                c.drawPath(quills, quill)
            }
            c.drawPath(comb, red)
            c.drawOval(wattle, red)
            c.at(33f, -75f, 26 * crow) {
                c.translate(-33f, 75f)
                c.drawPath(beakLow, amber)
            }
            c.at(33f, -77f, -14 * crow) {
                c.translate(-33f, 77f)
                c.drawPath(beakTop, gold)
            }
            c.drawCircle(26f, -78f, 2.3f, ink)
            c.drawCircle(26.8f, -78.7f, 0.8f, white)
            // The call itself.
            if (crow > 0.02f) {
                for (i in 0 until 4) {
                    val k = (t * 0.9f + i / 4f) % 1f
                    val r = 12 + 44 * k
                    ring.set(44 - r, -82 - r, 44 + r, -82 + r)
                    for (soft in 1 downTo 0) {
                        call.color = col(0xFFFAE2, crow * (1 - k) * min(1f, k * 6) * (if (soft == 1) 0.25f else 1f))
                        call.strokeWidth = if (soft == 1) 6f else 2.2f
                        c.drawArc(ring, -45f, 60f, false, call)
                    }
                }
            }
            c.restore()
        }
    }

    private data class Plume(val x: Float, val y: Float, val bend: Float, val rgb: Int)

    private companion object {
        const val HILLS = 462f
        const val TILE = 17.6f

        /** Seconds from one call to the next. */
        const val CYCLE = 3.4f
        val FEET = floatArrayOf(-2f, 9f)
        val MORNING = NightArt.Night(0, 0, 0xC47868, 0x8A4E6E, 0x5C3A5A, 0x5A3A56, 0x3A2040)
        val CLOUDS = floatArrayOf(56f, 238f, 1f, 306f, 214f, 1.15f, 322f, 330f, 0.8f, 30f, 352f, 0.8f)
        val TAIL = listOf(
            Plume(-62f, -74f, 0f, 0x2E6A6A), Plume(-70f, -54f, 1f, 0x1E4A5C), Plume(-66f, -34f, 2f, 0x3A8A6A),
            Plume(-54f, -88f, 3f, 0x4AA07A), Plume(-58f, -18f, 4f, 0x24485A),
        )
    }
}

// ---------------------------------------------------------------------------- the owl

/** An owl in front of the moon wakes up and opens her wings; other eyes blink in the dark wood. */
private class Owl(f: AlertFrame) : AlertScene(f) {
    override val hasFront = false

    private val feather = Path().apply {
        moveTo(8f, -4f)
        quadTo(52f, -20f, 98f, -2f)
        quadTo(56f, 15f, 8f, 13f)
        close()
    }
    private val plumes = List(2) { i ->
        linear(8f, 0f, 98f, 0f, 0f to col(0x6A4A44), 0.7f to col(if (i == 1) 0xA88468 else 0x8A6656), 1f to col(0xE0C4A0))
    }
    private val outline = line(col(0x281822, 0.55f), 1.2f)
    private val body = Path().apply {
        moveTo(-17f, -40f)
        lineTo(-13f, -52f)
        quadTo(0f, -45f, 13f, -52f)
        lineTo(17f, -40f)
        cubicTo(25f, -18f, 18f, 4f, 0f, 4f)
        cubicTo(-18f, 4f, -25f, -18f, -17f, -40f)
        close()
    }
    private val coat = linear(-20f, 0f, 20f, 0f, 0f to col(0x8A6A58), 0.5f to col(0x6A4E48), 1f to col(0x3A2C38))
    private val belly = fill(col(0xC8AE94))
    private val bellyBox = RectF(-11f, -27f, 11f, 1f)
    private val scales = Path().apply {
        for (r in 0 until 4) {
            for (k in -1..1) {
                val x = k * 6f + (r % 2) * 3 - 1.5f
                val y = -22f + r * 6
                addArc(RectF(x - 2.6f, y - 2.6f, x + 2.6f, y + 2.6f), 0f, 180f)
            }
        }
    }
    private val scale = line(col(0x5A3C36, 0.7f), 1.3f)
    private val disc = fill(col(0xE4D2BC))
    private val iris = fill(col(0xFFC850))
    private val pupil = fill(col(0x1A1020))
    private val glint = fill(col(0xFFFFFF, 0.9f))
    private val lid = line(col(0x4A3238), 1.8f).apply { strokeCap = Paint.Cap.ROUND }
    private val beak = fill(col(0xF0A850))
    private val beakShape = shape(-3f, -31f, 3f, -31f, 0f, -25f)
    private val claw = line(col(0xE8A048), 2.4f).apply { strokeCap = Paint.Cap.ROUND }
    private val stare = Light(0xFFC850)
    private val spark = Light(0xE6FF8A)
    private val sparkCore = fill()
    private val eye = fill(col(0xFFE890))
    private val dot = fill(col(0x10181C))
    private val arc = RectF()

    override fun back(c: Canvas) {
        page(c, linear(0f, f.top, 0f, 800f, 0f to col(0x0A1626), 0.35f to col(0x143640), 0.65f to col(0x16383E), 1f to col(0x071218)))
        stars(c, 96, 210f, 0.8f)
        glow(c, 180f, 322f, 250f, 0xBFE8D0, 0.35f)
        NightArt.moon(c, 180f, 322f, 118f, 1f, NightArt.MoonTone(0xFFFDEB, 0xE8E2B4, 0xA8B08A))
        // Three rows of firs, mist between them; lower in the middle, so the moon stays free.
        for (row in 0 until 3) {
            val y = 440f + row * 52
            val tree = fill(col(mix(0x2A5A5C, 0x0A1C24, (row + 1) / 3f)))
            var x = f.left - 24 + hash(0, 50 + row) * 30
            var i = 0
            while (x < f.right + 30) {
                val side = min(1.3f, abs(x - 180) / 180)
                fir(c, x, y + 44, 110 + 110 * side + 40 * hash(i, 60 + row), tree)
                x += 32 + 20 * hash(i, 70 + row)
                i++
            }
            // Solid below; the nearest row from behind the branch down.
            page(c, tree, if (row == 2) 474f else y + 4)
            page(
                c,
                linear(0f, y - 40, 0f, y + 60, 0f to col(0x82C8BE, 0f), 0.6f to col(0x82C8BE, 0.16f - 0.04f * row), 1f to col(0x82C8BE, 0f)),
                y - 40, y + 60,
            )
        }
        page(c, linear(0f, 540f, 0f, 660f, 0f to col(0x061016, 0f), 1f to col(0x061016, 0.92f)), 540f)
        trunk(c, f.left - 2, 3)
        trunk(c, f.right + 6, 8)
        branch(c)
        for ((x, s, rgb) in listOf(Triple(f.left + 20, 1.3f, 0x6AE8D0), Triple(f.right - 18, 1.4f, 0xF08AC0))) {
            mushroom(c, x, f.bottom - 8, s, rgb)
        }
    }

    private fun trunk(c: Canvas, x: Float, seed: Int) {
        val w = 45f
        val h = f.bottom - f.top
        val path = Path().apply {
            moveTo(x - w * 0.5f, f.top)
            cubicTo(x - w * 0.42f, f.top + h * 0.4f, x - w * 0.6f, f.top + h * 0.7f, x - w * 1.05f, f.bottom)
            lineTo(x + w * 1.05f, f.bottom)
            cubicTo(x + w * 0.6f, f.top + h * 0.7f, x + w * 0.42f, f.top + h * 0.4f, x + w * 0.5f, f.top)
            close()
        }
        c.drawPath(path, linear(x - w * 0.6f, 0f, x + w * 0.6f, 0f, 0f to col(0x0C1420), 0.5f to col(0x24303A), 1f to col(0x0A101C)))
        c.save()
        c.clipPath(path)
        val bark = Path()
        for (i in 0 until 34) {
            val y = f.top + i * h / 34
            val a = x - w * 0.5f + hash(i, seed) * w
            bark.rewind()
            bark.moveTo(a, y)
            bark.quadTo(a + 4 * (hash(i, seed + 1) - 0.5f), y + 16, a + 3 * (hash(i, seed + 2) - 0.5f), y + 34)
            c.drawPath(bark, line(if (i % 2 == 1) col(0x789696, 0.14f) else col(0, 0.35f), 1.6f))
        }
        c.restore()
    }

    private fun branch(c: Canvas) {
        val wood = line(col(0x1E1A1C), 19f).apply { strokeCap = Paint.Cap.ROUND }
        c.drawPath(Path().apply { moveTo(f.right + 12, 470f); quadTo(250f, 446f, 72f, 466f) }, wood)
        wood.strokeWidth = 10f
        c.drawPath(Path().apply { moveTo(112f, 462f); quadTo(76f, 456f, 46f, 432f) }, wood)
        c.drawPath(Path().apply { moveTo(f.right, 461f); quadTo(250f, 438f, 80f, 458f) }, line(col(0xB4DCBE, 0.35f), 2f))
        val leaf = fill(col(0x3E8A62))
        for (i in LEAVES.indices step 4) {
            c.at(LEAVES[i], LEAVES[i + 1], degrees(LEAVES[i + 2]), LEAVES[i + 3]) { c.drawOval(RectF(-1f, -4.4f, 19f, 4.4f), leaf) }
        }
    }

    private fun mushroom(c: Canvas, x: Float, y: Float, s: Float, rgb: Int) {
        glow(c, x, y - 10 * s, 30 * s, rgb, 0.42f)
        c.at(x, y, 0f, s) {
            c.drawPath(shape(-2.6f, 0f, -2f, -11f, 2f, -11f, 2.6f, 0f), fill(col(0xD8E4E0)))
            val cap = Path().apply {
                moveTo(-9f, -10f)
                quadTo(-7f, -20f, 0f, -20f)
                quadTo(7f, -20f, 9f, -10f)
                quadTo(0f, -7f, -9f, -10f)
                close()
            }
            c.drawPath(cap, linear(0f, -20f, 0f, -8f, 0f to col(mix(rgb, 0xFFFFFF, 0.45f)), 1f to col(rgb)))
        }
    }

    override fun over(c: Canvas, t: Float) {
        // Asleep for a moment, then the eyes, then the wings.
        val awake = smooth(0.5f, 0.85f, t)
        val spread = smooth(0.8f, 1.6f, t)
        val blink = if (t % 4.2f < 0.16f && t > 2) 0f else 1f
        val beat = 0.09f * sin(t * 5.2f) * spread
        for (d in SIDES) {
            c.at(180f, 372f, 0f, d * 1.62f, 1.62f) {
                for (k in 5 downTo 0) {
                    val open = -0.95f + k * 0.24f
                    val shut = 1.15f + k * 0.05f
                    val angle = shut + (open - shut) * spread + beat * (1.3f - k * 0.16f)
                    c.at(0f, 0f, degrees(angle), 1 - k * 0.06f, 1f) {
                        c.drawPath(feather, plumes[k % 2])
                        c.drawPath(feather, outline)
                    }
                }
            }
        }
        c.at(180f, 440f, 0f, 2.62f, 2.62f * (1 + 0.012f * sin(t * 2.4f))) {
            for (x in CLAWS) c.drawLine(x, 3f, x, 7f, claw)
            c.drawPath(body, coat)
            c.drawOval(bellyBox, belly)
            c.drawPath(scales, scale)
            for (d in SIDES) {
                val x = d * 7.4f
                c.drawCircle(x, -35f, 8f, disc)
                val open = awake * blink
                if (open < 0.1f) {
                    arc.set(x - 4.6f, -41.1f, x + 4.6f, -31.9f)
                    c.drawArc(arc, 17f, 146f, false, lid)
                } else {
                    stare.draw(c, x, -35f, 18f, 0.5f * open)
                    c.at(x, -35f, 0f, 1f, open) {
                        c.drawCircle(0f, 0f, 5.8f, iris)
                        c.drawCircle(0.8f * sin(t * 0.9f), 0f, 3f, pupil)
                        c.drawCircle(1.6f, -1.8f, 0.9f, glint)
                    }
                }
            }
            c.drawPath(beakShape, beak)
        }
        for (i in 0 until 4) {
            val s = EYES[i * 3 + 2]
            val left = EYES[i * 3]
            val x = if (left < 180) f.left + left else f.right - (360 - left)
            val open = if ((t + i * 1.3f) % 5.2f < 0.18f) 0f else smooth(1f + i * 0.5f, 1.3f + i * 0.5f, t)
            if (open < 0.05f) continue
            for (d in SIDES) {
                stare.draw(c, x + d * 6 * s, EYES[i * 3 + 1], 10 * s, 0.55f * open)
                c.at(x + d * 6 * s, EYES[i * 3 + 1], 0f, s, s * open) {
                    c.drawCircle(0f, 0f, 3f, eye)
                    c.drawCircle(0f, 0f, 1.3f, dot)
                }
            }
        }
        for (i in 0 until 26) {
            val x = f.left + 26 + hash(i, 21) * (f.wide - 52) + 12 * sin(t * 0.5f + i * 2.1f)
            val y = 210 + hash(i, 22) * 380 + 9 * sin(t * 0.7f + i * 1.3f)
            if ((x - 180).pow(2) + (y - 340).pow(2) < 150 * 150) continue // not in front of the moon and her
            val on = 0.35f + 0.65f * (0.5f + 0.5f * sin(t * 1.9f + i * 2.7f))
            spark.draw(c, x, y, 11f, 0.6f * on)
            sparkCore.color = col(0xF6FFD0, on)
            c.drawCircle(x, y, 1.3f, sparkCore)
        }
    }

    private companion object {
        val SIDES = floatArrayOf(-1f, 1f)
        val CLAWS = floatArrayOf(-7f, -3f, 3f, 7f)

        /** x, y, turn, size. */
        val LEAVES = floatArrayOf(
            46f, 430f, -2.2f, 1.5f, 52f, 438f, 2.8f, 1.3f, 74f, 462f, 2.2f, 1.4f,
            100f, 456f, -1.7f, 1.2f, 290f, 448f, -1.1f, 1.3f, 318f, 452f, -2f, 1.1f,
        )

        /** x, y, size of the other eyes. */
        val EYES = floatArrayOf(36f, 262f, 1f, 330f, 286f, 0.8f, 316f, 540f, 1f, 52f, 566f, 0.8f)
    }
}

// ---------------------------------------------------------------------------- the sky lanterns

/** Paper lanterns rise from the village over the lake; the big one in front carries the bell. */
private class Lanterns(f: AlertFrame) : AlertScene(f) {
    private val shadeWide = 84f
    private val shadeTall = 100f

    /** One lantern, painted large once; every lantern in the picture is this one. */
    private val paper: Bitmap = run {
        val k = BIG * f.px
        val bmp = Bitmap.createBitmap(max(1, (shadeWide * k).toInt()), max(1, (shadeTall * k).toInt()), Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        c.scale(k, k)
        c.translate(shadeWide / 2, shadeTall / 2)
        val shape = Path().apply {
            moveTo(-22f, -32f)
            cubicTo(-14f, -42f, 14f, -42f, 22f, -32f)
            cubicTo(31f, -12f, 27f, 14f, 18f, 32f)
            lineTo(-18f, 32f)
            cubicTo(-27f, 14f, -31f, -12f, -22f, -32f)
            close()
        }
        c.drawPath(
            shape,
            linear(0f, 32f, 0f, -42f, 0f to col(0xFFF4C0), 0.3f to col(0xFFC862), 0.7f to col(0xF08A44), 1f to col(0xB84E3A)),
        )
        c.save()
        c.clipPath(shape)
        val rib = line(col(0x782814, 0.28f), 1.2f)
        for (x in floatArrayOf(-13f, 0f, 13f)) {
            c.drawPath(Path().apply { moveTo(x * 0.8f, -42f); quadTo(x * 1.7f, -6f, x * 0.8f, 34f) }, rib)
        }
        c.drawRect(-32f, -20f, 32f, 44f, radial(0f, 30f, 34f, 0f to col(0xFFFFEC, 0.95f), 1f to col(0xFFE696, 0f)))
        c.restore()
        c.drawRoundRect(round(-18f, 31f, 36f, 3.4f), 1.7f, 1.7f, fill(col(0x7A3A28)))
        c.drawOval(RectF(-3.2f, 28f, 3.2f, 38f), fill(col(0xFFFDE8)))
        bmp
    }
    private val paperBox = RectF(-shadeWide / 2, -shadeTall / 2, shadeWide / 2, shadeTall / 2)
    private val image = Paint(Paint.FILTER_BITMAP_FLAG)
    private val fire = Light(0xFF9A40)
    private val small = Light(0xFFA850)
    private val core = fill()
    private val glint = fill()
    private val print = fill(col(0x7A281C, 0.82f))
    private val bell = Path().apply {
        moveTo(-13f, 8f)
        quadTo(-9f, 4f, -9f, -4f)
        quadTo(-9f, -13f, 0f, -14f)
        quadTo(9f, -13f, 9f, -4f)
        quadTo(9f, 4f, 13f, 8f)
        close()
    }
    private val clapper = RectF(-3f, 7.6f, 3f, 13.6f)

    override fun back(c: Canvas) {
        page(c, linear(0f, f.top, 0f, LAKE, 0f to col(0x0C1030), 0.5f to col(0x2A2560), 0.85f to col(0x7A4A7C), 1f to col(0xC87A74)))
        stars(c, 190, 400f, 0.9f)
    }

    /** One lantern at x, y; [size] 1 = 64 units high. */
    private fun lantern(c: Canvas, x: Float, y: Float, size: Float, turn: Float, alpha: Float, flame: Float) {
        c.at(x, y, turn, size) {
            fire.draw(c, 0f, 6f, 72f, 0.55f * alpha * flame)
            image.alpha = (alpha * 255).toInt()
            c.drawBitmap(paper, null, paperBox, image)
        }
    }

    /** Rising from [HIGH] + [ROOM] (behind the houses) to [HIGH], over and over. */
    private fun climb(y: Float, t: Float, speed: Float): Float = HIGH + (((y - HIGH - t * speed) % ROOM) + ROOM) % ROOM

    override fun between(c: Canvas, t: Float) {
        for (i in 0 until 60) {
            val y = climb(HIGH + hash(i, 31) * ROOM, t, 3 + 3 * hash(i, 34))
            val x = f.left + hash(i, 32) * f.wide + 5 * sin(t * 0.3f + i)
            val s = 0.07f + 0.10f * hash(i, 33)
            val a = smooth(HIGH, HIGH + 40, y)
            small.draw(c, x, y, 70 * s, 0.7f * a)
            core.color = col(0xFFD890, a)
            c.drawOval(x - 22 * s, y - 30 * s, x + 22 * s, y + 30 * s, core)
        }
        for (i in SOME.indices step 3) {
            val size = SOME[i + 2]
            val y = climb(SOME[i + 1], t, 5 + 7 * size)
            val x = SOME[i] + 7 * sin(t * 0.45f + i)
            lantern(c, x, y, size, 5 * sin(t * 0.6f + i), smooth(HIGH, HIGH + 40, y), 0.85f + 0.15f * sin(t * 5 + i))
        }
    }

    override fun front(c: Canvas) {
        c.save()
        c.translate(f.left, 0f)
        NightArt.hills(c, f.wide, LAKE, 1.4f, EVENING, 3)
        c.restore()
        val lit = NightArt.houses(c, f.left + 14, f.right - 6, LAKE, 1.05f, 4, 0.8f)
        page(
            c,
            linear(0f, LAKE, 0f, 800f, 0f to col(0x8A5674), 0.16f to col(0x4A3A70), 0.5f to col(0x1E2150), 1f to col(0x0C1030)),
            LAKE,
        )
        val shine = linear(0f, LAKE, 0f, LAKE + 46, 0f to col(0xFFBE64, 0.40f), 1f to col(0xFF963C, 0f))
        for (x in lit) c.drawRect(x - 1.5f, LAKE, x + 1.5f, LAKE + 46, shine)
        for (i in 0 until 130) {
            val k = hash(i, 5).pow(1.3f)
            glint.color = col(0xFFBE82, 0.34f * (1 - k * 0.8f))
            val x = f.left + hash(i, 6) * f.wide
            val y = LAKE + 3 + k * 240
            c.drawOval(x - 5 - 16 * k, y - 0.8f - 0.5f * k, x + 5 + 16 * k, y + 0.8f + 0.5f * k, glint)
        }
        page(c, linear(0f, 560f, 0f, 680f, 0f to col(0x0C0E2C, 0f), 1f to col(0x0C0E2C, 0.6f)), 560f)
    }

    override fun over(c: Canvas, t: Float) {
        // The big one's light on the water.
        for (i in 0 until 16) {
            val k = i / 16f
            val half = (34 - 14 * k) * (0.6f + 0.4f * sin(t * 1.9f + i * 2.3f))
            val x = 180 + 5 * sin(t * 1.1f + i * 1.7f)
            val y = LAKE + 6 + k * 78
            glint.color = col(0xFFBA60, 0.34f * (1 - k))
            c.drawOval(x - half, y - 1.4f, x + half, y + 1.4f, glint)
        }
        // It comes up over the houses, then hovers.
        val up = 1 - (1 - min(1f, t / 2.4f)).pow(3)
        val y = 344 + 120 * (1 - up) + 5 * sin(t * 0.9f)
        val x = 180 + 4 * sin(t * 0.55f)
        val turn = 2.4f * sin(t * 0.75f)
        val flame = 0.95f + 0.08f * sin(t * 7) + 0.06f * sin(t * 11.3f)
        lantern(c, x, y, BIG, turn, up, flame)
        c.at(x, y, turn, BIG) {
            // The bell on its paper swings: the alert is ringing.
            c.translate(0f, -17f)
            c.rotate(9 * sin(t * 5.4f))
            c.translate(0f, 15f)
            print.alpha = (210 * up).toInt()
            c.drawPath(bell, print)
            c.drawArc(clapper, 0f, 180f, true, print)
            c.drawCircle(0f, -15.4f, 2f, print)
        }
    }

    private companion object {
        const val LAKE = 520f
        const val BIG = 2.55f

        /** Where the lanterns fade out, and how far below it they start (hidden by the houses). */
        const val HIGH = 165f
        const val ROOM = 380f
        val EVENING = NightArt.Night(0, 0, 0xA8647A, 0x54406C, 0x2C2850, 0x1E2150, 0x0C1030)

        /** x, y, size of the middle ones. */
        val SOME = floatArrayOf(
            60f, 266f, 0.52f, 300f, 240f, 0.62f, 104f, 206f, 0.34f, 256f, 186f, 0.28f,
            324f, 346f, 0.74f, 34f, 392f, 0.70f, 104f, 452f, 0.42f, 266f, 452f, 0.46f,
        )
    }
}
