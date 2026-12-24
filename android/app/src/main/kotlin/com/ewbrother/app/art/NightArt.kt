package com.ewbrother.app.art

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Shader
import android.graphics.Typeface
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.sin

/**
 * The village at night, drawn in code: sky, hills, houses, a moon that fills up and the bell tower.
 * Shared by the pause screen, the alert screen and the home screen widget. No state, any thread.
 * All sizes are in the canvas's own units (dp after the caller has scaled it). Colours are 0xRRGGBB.
 */
object NightArt {

    class Night(val top: Int, val mid: Int, val low: Int, val hillA: Int, val hillB: Int, val ground: Int, val deep: Int)

    /** Calm blue: the pause and the widget. */
    val TIDE = Night(0x070D22, 0x16264C, 0x47588C, 0x22305A, 0x142041, 0x0E1830, 0x080E1E)

    /** Late dusk: the questions and the alert. */
    val DUSK = Night(0x0F0A1E, 0x2A1C46, 0x6E4668, 0x3A2750, 0x231836, 0x181024, 0x0D0915)

    class MoonTone(val bright: Int, val body: Int, val dark: Int)

    val CREAM = MoonTone(0xFFFBEA, 0xEBD9A8, 0xB99A62)
    val AMBER = MoonTone(0xFFE9B8, 0xFFB547, 0xB8641C)
    val BLOOD = MoonTone(0xFFC0A8, 0xFF5E57, 0x8E1F2C)

    /** Same steps as OverlayStyle.progressColor: under 60% of the limit, to 85%, after. */
    fun moonTone(total: Int, limit: Int): MoonTone {
        val ratio = total.toFloat() / limit.coerceAtLeast(1)
        return when {
            ratio < 0.6f -> CREAM
            ratio < 0.85f -> AMBER
            else -> BLOOD
        }
    }

    private const val INK = 0x2A1508
    private const val PAPER = 0xF6EFE2
    private val LIGHT = PorterDuffXfermode(PorterDuff.Mode.ADD)

    // ------------------------------------------------------------------ tools

    /** A steady "random" number from 0 to 1. */
    fun hash(a: Int, b: Int): Float {
        var h = a * 374761393 + b * 668265263
        h = (h xor (h ushr 13)) * 1274126177
        h = h xor (h ushr 16)
        return (h and 0xffff) / 65536f
    }

    fun col(rgb: Int, alpha: Float = 1f): Int =
        ((alpha.coerceIn(0f, 1f) * 255).roundToInt() shl 24) or (rgb and 0xFFFFFF)

    fun mix(a: Int, b: Int, t: Float): Int {
        fun part(shift: Int): Int =
            (((a shr shift) and 255) * (1 - t) + ((b shr shift) and 255) * t).roundToInt() shl shift
        return part(16) or part(8) or part(0)
    }

    private fun fill(color: Int = col(0)) = Paint(Paint.ANTI_ALIAS_FLAG or Paint.DITHER_FLAG).apply { this.color = color }

    private fun line(color: Int, width: Float) = fill(color).apply {
        style = Paint.Style.STROKE
        strokeWidth = width
    }

    private fun linear(x0: Float, y0: Float, x1: Float, y1: Float, vararg stops: Pair<Float, Int>) = fill().apply {
        shader = LinearGradient(
            x0, y0, x1, y1,
            IntArray(stops.size) { stops[it].second }, FloatArray(stops.size) { stops[it].first }, Shader.TileMode.CLAMP,
        )
    }

    private fun radial(x: Float, y: Float, r: Float, vararg stops: Pair<Float, Int>) = fill().apply {
        shader = RadialGradient(
            x, y, r,
            IntArray(stops.size) { stops[it].second }, FloatArray(stops.size) { stops[it].first }, Shader.TileMode.CLAMP,
        )
    }

    fun glow(c: Canvas, x: Float, y: Float, r: Float, rgb: Int, alpha: Float) {
        val p = radial(x, y, r, 0f to col(rgb, alpha), 0.45f to col(rgb, alpha * 0.32f), 1f to col(rgb, 0f))
        p.xfermode = LIGHT
        c.drawCircle(x, y, r, p)
    }

    // ------------------------------------------------------------------ the scene

    /** Sky with the milky way and stars, down to the horizon [hz]. */
    fun sky(c: Canvas, w: Float, hz: Float, n: Night, seed: Int) {
        c.drawRect(0f, 0f, w, hz + 1, linear(0f, 0f, 0f, hz, 0f to col(n.top), 0.55f to col(n.mid), 1f to col(n.low)))
        for (i in 0 until 9) {
            val t = i / 8f
            glow(
                c,
                w * (0.95f - 0.95f * t) + (hash(i, seed) - 0.5f) * 40,
                hz * (0.05f + 0.75f * t) + (hash(i, seed + 1) - 0.5f) * 30,
                46 + 34 * hash(i, seed + 2),
                if (i % 2 == 1) 0x6A5CC0 else 0x3E6CB8,
                0.13f,
            )
        }
        val star = fill()
        for (i in 0 until (w * hz / 400).roundToInt()) {
            val x = hash(i, seed + 3) * w
            val y = hash(i, seed + 4).pow(1.25f) * hz * 0.94f
            val big = hash(i, seed + 5)
            val a = (0.35f + 0.65f * hash(i, seed + 6)) * (1 - 0.7f * y / hz)
            star.color = col(if (hash(i, seed + 7) > 0.7f) 0xFFE6C4 else 0xDCE8FF, a)
            c.drawCircle(x, y, 0.35f + 0.75f * big * big, star)
            if (big > 0.955f) glow(c, x, y, 6f, 0xBFD4FF, 0.5f * a)
        }
    }

    private fun ridge(t: Float, seed: Int): Float =
        0.5f + 0.28f * sin(t * 3.1f + seed) + 0.15f * sin(t * 7.3f + seed * 2.1f) + 0.07f * sin(t * 17 + seed)

    /** Two ranges of hills with fir trees, standing on [hz]. [s] = size. */
    fun hills(c: Canvas, w: Float, hz: Float, s: Float, n: Night, seed: Int) {
        val path = Path()
        for (k in 1..2) {
            val rgb = if (k == 1) n.hillA else n.hillB
            val h = (if (k == 1) 30 else 17) * s
            path.reset()
            path.moveTo(0f, hz + 2)
            for (i in 0..48) {
                val x = w * i / 48
                path.lineTo(x, hz - h * ridge(x / (110 * s), seed + k * 3))
            }
            path.lineTo(w, hz + 2)
            path.close()
            c.drawPath(path, linear(0f, hz - h, 0f, hz, 0f to col(mix(rgb, n.low, 0.22f)), 1f to col(rgb)))
        }
        val fir = fill(col(mix(n.hillB, 0x02040A, 0.35f)))
        for (i in 0 until floor(w / (9 * s)).toInt()) {
            if (hash(i, seed + 20) < 0.34f) continue
            val x = (i + hash(i, seed + 21)) * 9 * s
            val base = hz - 17 * s * ridge(x / (110 * s), seed + 6) + 3 * s
            val h = (7 + 9 * hash(i, seed + 22)) * s
            for (k in 0 until 3) {
                val y = base - h * k * 0.27f
                val half = h * (0.34f - 0.08f * k)
                path.reset()
                path.moveTo(x - half, y)
                path.lineTo(x, y - h * 0.52f)
                path.lineTo(x + half, y)
                path.close()
                c.drawPath(path, fir)
            }
        }
    }

    private val WALLS = intArrayOf(0x6E5E78, 0x7C6468, 0x5E6488, 0x80705E)
    private val ROOFS = intArrayOf(0x4A3358, 0x5A3440, 0x32406C, 0x3C3A5C)

    /** A row of houses from [x0] to [x1], standing on [y]. [lit] = share of windows with the light on. */
    fun houses(c: Canvas, x0: Float, x1: Float, y: Float, s: Float, seed: Int, lit: Float) {
        val windows = ArrayList<FloatArray>()
        val roofPath = Path()
        var x = x0
        var i = 0
        while (true) {
            val w = (17 + 11 * hash(i, seed + 30)) * s
            val h = (15 + 13 * hash(i, seed + 31)) * s
            if (x + w > x1) break
            val kind = floor(hash(i, seed + 32) * 4).toInt() // 1 tower, 2 flat top, 3 round roof
            val tw = if (kind == 1) w * 0.62f else w
            val th = if (kind == 1) h * 1.45f else h
            val wall = WALLS[floor(hash(i, seed + 33) * 4).toInt()]
            val roof = ROOFS[floor(hash(i, seed + 34) * 4).toInt()]
            if (hash(i, seed + 35) > 0.45f) {
                c.drawRect(x + tw * 0.68f, y - th - 9 * s, x + tw * 0.68f + 3.2f * s, y - th + s, fill(col(mix(wall, 0, 0.45f))))
            }
            c.drawRect(
                x, y - th, x + tw, y + 1,
                linear(x, 0f, x + tw, 0f, 0f to col(mix(wall, 0x0A0C1C, 0.28f)), 1f to col(mix(wall, 0x0A0C1C, 0.62f))),
            )
            val eave = 2 * s
            val rh = (if (kind == 1) 13f else if (kind == 2) 6f else 9.5f) * s
            val top = y - th
            roofPath.reset()
            roofPath.moveTo(x - eave, top)
            if (kind == 3) {
                roofPath.quadTo(x, top - rh * 1.7f, x + tw / 2, top - rh * 1.15f)
                roofPath.quadTo(x + tw, top - rh * 1.7f, x + tw + eave, top)
            } else {
                roofPath.lineTo(x + tw * (if (kind == 2) 0.2f else 0.5f), top - rh)
                if (kind == 2) roofPath.lineTo(x + tw * 0.8f, top - rh)
                roofPath.lineTo(x + tw + eave, top)
            }
            roofPath.close()
            c.drawPath(
                roofPath,
                linear(x, top - rh, x + tw, top, 0f to col(mix(roof, 0xB8C4F0, 0.30f)), 1f to col(mix(roof, 0, 0.30f))),
            )
            val cols = max(1, floor(tw / (7.5f * s)).toInt())
            val rows = max(1, floor((th - 4 * s) / (8 * s)).toInt())
            for (r in 0 until rows) {
                for (k in 0 until cols) windows += floatArrayOf(x + tw * (k + 0.5f) / cols, top + (5 + 8 * r) * s)
            }
            x += tw + (if (kind == 1) 4f else 2.5f + 5 * hash(i, seed + 37)) * s
            i++
        }
        val on = (windows.size * lit).roundToInt()
        val frame = fill(col(0x2A2030, 0.8f))
        val dark = fill(col(0x141A30))
        val warm = fill(col(0xFFD680))
        val hot = fill(col(0xFFF4CC))
        windows.sortedBy { it[1] }.forEachIndexed { k, p ->
            val (wx, wy) = p
            if (k < on) glow(c, wx, wy, 8 * s, 0xFFA040, 0.42f)
            c.drawRect(wx - 1.7f * s, wy - 2.1f * s, wx + 1.7f * s, wy + 2.1f * s, if (k < on) warm else dark)
            if (k < on) c.drawRect(wx - 1.1f * s, wy - 1.4f * s, wx + 1.1f * s, wy + 0.3f * s, hot)
            c.drawRect(wx - 0.3f * s, wy - 2.1f * s, wx + 0.3f * s, wy + 2.1f * s, frame)
        }
    }

    /** Grass from [hz] down. */
    fun ground(c: Canvas, w: Float, h: Float, hz: Float, n: Night) {
        c.drawRect(0f, hz, w, h, linear(0f, hz, 0f, h, 0f to col(n.ground), 1f to col(n.deep)))
        val blade = line(0, 1f)
        for (i in 0 until 120) {
            val t = hash(i, 70)
            val y = hz + t * t * 70
            val x = hash(i, 71) * w
            blade.color = col(mix(n.ground, n.low, 0.35f), 0.5f * (1 - t))
            c.drawLine(x, y, x + 2 - 4 * hash(i, 72), y - 3 - 3 * t, blade)
        }
    }

    /**
     * Still water from [hz] down, mirroring what is already in [picture] above it.
     * [scale] = pixels of [picture] per canvas unit.
     */
    fun water(c: Canvas, picture: Bitmap, scale: Float, w: Float, h: Float, hz: Float, n: Night) {
        val horizon = (hz * scale).toInt().coerceIn(1, picture.height)
        val tall = min(horizon, ((h - hz) * scale / 0.62f).toInt()).coerceAtLeast(1)
        val above = Bitmap.createBitmap(picture, 0, horizon - tall, picture.width, tall)
        c.save()
        c.clipRect(0f, hz, w, h)
        c.save()
        c.translate(0f, hz)
        c.scale(1f, -0.62f)
        c.drawBitmap(above, null, RectF(0f, -tall / scale, w, 0f), Paint(Paint.FILTER_BITMAP_FLAG))
        c.restore()
        if (above !== picture) above.recycle()
        c.drawRect(
            0f, hz, w, h,
            linear(0f, hz, 0f, h, 0f to col(n.ground, 0.5f), 0.35f to col(n.ground, 0.8f), 1f to col(n.deep)),
        )
        val ripple = fill()
        for (i in 0 until 70) {
            val t = hash(i, 60)
            val y = hz + 4 + t * t * (h - hz)
            val long = (8 + 46 * hash(i, 61)) * (0.4f + t)
            val x = hash(i, 62) * w - long / 2
            ripple.color = col(0xAFC4F4, 0.10f * (1 - 0.6f * t))
            c.drawRect(x, y, x + long, y + 1, ripple)
        }
        c.restore()
        c.drawRect(0f, hz - 1, w, hz + 3, linear(0f, hz - 1, 0f, hz + 3, 0f to col(0x060A16, 0.9f), 1f to col(0x060A16, 0f)))
    }

    // ------------------------------------------------------------------ the moon

    // Craters: x, y, size, in moon radii.
    private val CRATERS = floatArrayOf(
        -0.38f, -0.28f, 0.24f, 0.30f, -0.42f, 0.15f, 0.42f, 0.22f, 0.22f, -0.12f, 0.46f, 0.18f,
        -0.55f, 0.24f, 0.11f, 0.05f, -0.08f, 0.10f, 0.14f, 0.72f, 0.09f, -0.18f, -0.66f, 0.10f,
    )

    private fun craters(c: Canvas, x: Float, y: Float, r: Float, rgb: Int, alpha: Float) {
        val hole = fill(col(rgb, alpha))
        val floor = fill(col(0xFFFFFF, alpha * 0.22f))
        for (i in CRATERS.indices step 3) {
            val cx = x + CRATERS[i] * r
            val cy = y + CRATERS[i + 1] * r
            val s = CRATERS[i + 2] * r
            c.drawCircle(cx, cy, s, hole)
            c.drawCircle(cx + s * 0.16f, cy + s * 0.18f, s * 0.8f, floor)
        }
    }

    /**
     * A moon of radius [r] with the share [full] of it lit, growing from the right edge. [text] (and
     * [caption] under it) stand on it, light on the dark part and dark on the lit part.
     */
    fun moon(
        c: Canvas, x: Float, y: Float, r: Float, full: Float, tone: MoonTone,
        text: String = "", caption: String = "", font: Typeface? = null, small: Typeface? = null,
    ) {
        c.drawCircle(x, y, r, radial(x - r * 0.3f, y - r * 0.35f, r * 1.5f, 0f to col(0x39487A), 1f to col(0x141B38)))
        craters(c, x, y, r, 0x0A1028, 0.22f)
        val f = full.coerceIn(0f, 1f)
        val k = 1 - 2 * f
        val lit = Path()
        lit.arcTo(RectF(x - r, y - r, x + r, y + r), -90f, 180f, true)
        val half = max(abs(k) * r, 0.01f * r)
        lit.arcTo(RectF(x - half, y - r, x + half, y + r), 90f, if (k > 0) -180f else 180f, false)
        lit.close()
        if (f > 0f) {
            c.save()
            c.clipPath(lit)
            c.drawCircle(
                x, y, r,
                radial(x + r * 0.25f, y - r * 0.3f, r * 1.45f, 0f to col(tone.bright), 0.55f to col(tone.body), 1f to col(tone.dark)),
            )
            craters(c, x, y, r, tone.dark, 0.26f)
            c.restore()
        }
        c.drawCircle(x, y, r * 0.985f, line(col(tone.bright, 0.55f), r * 0.03f))
        if (text.isEmpty()) return

        val big = fill().apply {
            textAlign = Paint.Align.CENTER
            typeface = font
            textSize = r * (if (caption.isEmpty()) 1.25f else 1f) * when (text.length) {
                in 0..1 -> 0.80f
                2 -> 0.74f
                3 -> 0.62f
                else -> 0.48f
            }
        }
        val under = fill().apply {
            textAlign = Paint.Align.CENTER
            typeface = small ?: font
            textSize = r * 0.27f
        }
        val middle = if (caption.isEmpty()) y else y - r * 0.10f
        fun write(rgb: Int) {
            big.color = col(rgb)
            under.color = col(rgb)
            c.drawText(text, x, middle + big.textSize * 0.36f, big)
            if (caption.isNotEmpty()) c.drawText(caption, x, y + r * 0.42f + under.textSize * 0.36f, under)
        }
        write(PAPER)
        if (f > 0f) {
            c.save()
            c.clipPath(lit)
            write(INK)
            c.restore()
        }
    }

    // ------------------------------------------------------------------ a window (habits on the widget)

    /** A small window in a [size] box, lit from the sill up to [share], with [text] on the glass. */
    fun window(c: Canvas, size: Float, share: Float, text: String, font: Typeface?) {
        c.save()
        c.scale(size / 22, size / 22)
        val wood = fill(col(0x6E5A58))
        c.drawPath(arch(2.5f, 1.5f, 19.5f, 20.5f, 8f), wood)
        val glass = arch(4.5f, 3.5f, 17.5f, 18.5f, 6f)
        c.save()
        c.clipPath(glass)
        c.drawRect(4f, 3f, 18f, 19f, fill(col(0x1A2444)))
        val h = 16 * share.coerceIn(0f, 1f)
        if (h > 0) c.drawRect(4f, 19 - h, 18f, 19f, linear(0f, 19 - h, 0f, 19f, 0f to col(0xD88A2C), 1f to col(0xB8641C)))
        c.restore()
        val number = fill(col(0xFFF8E8)).apply {
            textAlign = Paint.Align.CENTER
            typeface = font
            textSize = if (text.length < 2) 11.5f else 9.5f
        }
        c.drawText(text, 11f, 11.6f + number.textSize * 0.36f, number)
        c.drawRect(1f, 19.5f, 21f, 21.5f, fill(col(0x8E7466)))
        c.restore()
    }

    /** A box with a round top. */
    private fun arch(l: Float, t: Float, r: Float, b: Float, round: Float) = Path().apply {
        addRoundRect(RectF(l, t, r, b), floatArrayOf(round, round, round, round, 1f, 1f, 1f, 1f), Path.Direction.CW)
    }

    // ------------------------------------------------------------------ the bell tower

    /*
     * The tower is 220 units high and 142 wide with x = 0 in the middle, base at y = 220.
     * Draw [towerBack], [bell], then [towerFront].
     */
    const val TOWER = 220f
    private const val LEFT = -58f
    private const val RIGHT = 58f
    private const val FLOOR = 158f
    private const val CEILING = 62f

    private fun bricks(c: Canvas, x: Float, y: Float, w: Float, h: Float, seed: Int) {
        c.save()
        c.clipRect(x, y, x + w, y + h)
        val gap = line(col(0x140C1E, 0.42f), 1f)
        val pale = fill(col(0xFFDCB4, 0.07f))
        var row = 0
        while (row * 9 < h) {
            val top = y + row * 9
            c.drawLine(x, top, x + w, top, gap)
            var bx = x - (if (row % 2 == 1) 9 else 0)
            var k = 0
            while (bx < x + w) {
                if (hash(row * 31 + k, seed) > 0.7f) c.drawRect(bx, top, bx + 18, top + 9, pale)
                c.drawLine(bx, top, bx, top + 9, gap)
                bx += 18
                k++
            }
            row++
        }
        c.restore()
    }

    /** The shaft and the lit room the bell hangs in. */
    fun towerBack(c: Canvas) {
        glow(c, 0f, 112f, 110f, 0xFFA040, 0.40f)
        c.drawRect(LEFT, CEILING, RIGHT, FLOOR, linear(0f, CEILING, 0f, FLOOR, 0f to col(0x1A1026), 1f to col(0x7A3F1C)))
        c.drawRect(
            -50f, FLOOR + 10, 50f, TOWER,
            linear(-50f, 0f, 50f, 0f, 0f to col(0x9A8798), 0.5f to col(0x75657C), 1f to col(0x3E3450)),
        )
        bricks(c, -50f, FLOOR + 10, 100f, TOWER - FLOOR - 10, 3)
        glow(c, 0f, 196f, 22f, 0xFFA040, 0.5f)
        c.drawPath(arch(-6f, 186f, 6f, 206f, 6f), fill(col(0xFFD680)))
        val bar = fill(col(0x3E3450))
        c.drawRect(-0.8f, 186f, 0.8f, 206f, bar)
        c.drawRect(-6f, 196f, 6f, 197.5f, bar)
    }

    /** The bell, turned by [angle] (radians). */
    fun bell(c: Canvas, angle: Float) {
        val degrees = (angle * 180 / PI).toFloat()
        c.save()
        c.translate(0f, 74f)
        c.rotate(degrees)
        c.save()
        c.rotate(-degrees * 1.9f)
        c.drawLine(0f, 20f, 0f, 62f, line(col(0x5A3A1A), 3f))
        c.drawCircle(0f, 66f, 6.5f, radial(-2f, 64f, 9f, 0f to col(0xFFE2A0), 1f to col(0x8A5520)))
        c.restore()
        val body = Path().apply {
            moveTo(-9f, 6f)
            cubicTo(-24f, 12f, -22f, 40f, -34f, 56f)
            quadTo(0f, 64f, 34f, 56f)
            cubicTo(22f, 40f, 24f, 12f, 9f, 6f)
            quadTo(0f, 1f, -9f, 6f)
            close()
        }
        c.drawPath(
            body,
            linear(
                -34f, 0f, 34f, 0f,
                0f to col(0x8A4F16), 0.25f to col(0xFFD98A), 0.42f to col(0xFFF3C8), 0.62f to col(0xE8A038), 1f to col(0x6A380E),
            ),
        )
        c.save()
        c.clipPath(body)
        val band = Path()
        for ((y, bend, width) in listOf(Triple(22f, 2.5f, 2f), Triple(27f, 2.5f, 1f), Triple(46f, 5f, 2.4f))) {
            band.reset()
            band.moveTo(-36f, y)
            band.quadTo(0f, y + 2 * bend, 36f, y)
            c.drawPath(band, line(col(0x5A300C, 0.55f), width))
        }
        c.restore()
        c.drawCircle(0f, 2f, 5f, fill(col(0x5A3A1A)))
        c.restore()
    }

    /** The beam, the front wall with its arch, the ledges and the roof. */
    fun towerFront(c: Canvas) {
        c.drawRect(LEFT, 68f, RIGHT, 77f, linear(0f, 68f, 0f, 78f, 0f to col(0x7A5030), 1f to col(0x3A2210)))
        val opening = Path().apply {
            moveTo(-42f, FLOOR)
            lineTo(-42f, 104f)
            arcTo(RectF(-42f, 62f, 42f, 146f), 180f, 180f, false)
            lineTo(42f, FLOOR)
        }
        val wall = Path().apply {
            addRect(LEFT - 4, CEILING, RIGHT + 4, FLOOR, Path.Direction.CW)
            op(Path(opening).apply { close() }, Path.Op.DIFFERENCE)
        }
        c.drawPath(wall, linear(LEFT, 0f, RIGHT, 0f, 0f to col(0xA48EA0), 0.5f to col(0x7C6A82), 1f to col(0x443856)))
        c.save()
        c.clipPath(wall)
        bricks(c, LEFT - 4, CEILING, RIGHT - LEFT + 8, FLOOR - CEILING, 5)
        c.restore()
        c.drawPath(opening, line(col(0xFFC46E, 0.55f), 2.4f))
        ledge(c, FLOOR, 10f)
        ledge(c, CEILING - 7, 8f)

        val roof = Path().apply {
            moveTo(LEFT - 13, CEILING - 7)
            quadTo(-20f, 40f, 0f, 4f)
            quadTo(20f, 40f, RIGHT + 13, CEILING - 7)
            close()
        }
        c.drawPath(roof, linear(LEFT, 0f, RIGHT, 0f, 0f to col(0x8C78C0), 0.45f to col(0x5A4688), 1f to col(0x2A2048)))
        c.save()
        c.clipPath(roof)
        val tile = line(col(0x0F081E, 0.4f), 1f)
        val row = Path()
        for (y in 12 until 56 step 7) {
            row.reset()
            row.moveTo(LEFT - 14, y + 3f)
            row.quadTo(0f, y + 9f, RIGHT + 14, y + 3f)
            c.drawPath(row, tile)
        }
        c.restore()
        c.drawCircle(0f, 3.5f, 3.5f, fill(col(0xFFD680)))
    }

    private fun ledge(c: Canvas, y: Float, out: Float) {
        c.drawRoundRect(
            LEFT - out, y, RIGHT + out, y + 11, 2f, 2f,
            linear(LEFT, 0f, RIGHT, 0f, 0f to col(0xC8B0B0), 0.5f to col(0x94809A), 1f to col(0x544668)),
        )
        c.drawRect(LEFT - out, y + 8, RIGHT + out, y + 11, fill(col(0x0F0819, 0.35f)))
    }
}
