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

/**
 * The picture behind a ringing alert ([AlertLook]). It shows plain sky colours at once and paints the
 * parts that stand still on its own thread, so the screen is never late. With animations turned off
 * it is a still picture.
 */
class AlertSceneView @JvmOverloads constructor(context: Context, attrs: AttributeSet? = null) : View(context, attrs) {

    private class Picture(val scene: AlertScene, val frame: AlertFrame, val back: Bitmap, val front: Bitmap?)

    var look = AlertLook.LIGHTHOUSE
        set(value) {
            if (value == field) return
            field = value
            picture = null
            paintPicture()
        }

    private val still = !ValueAnimator.areAnimatorsEnabled()
    private var stageTop = 0f
    private var stageBottom = 0f
    private var picture: Picture? = null
    private var shownAt = 0L
    private var job = 0
    private val painter = Runnable { startPainting() }
    private val plain = Paint(Paint.DITHER_FLAG)
    private val image = Paint(Paint.FILTER_BITMAP_FLAG)
    private val box = RectF()

    /** The room the screen leaves between the date and the title, px from the top of this view. */
    fun stage(top: Float, bottom: Float) {
        if (abs(top - stageTop) < 1 && abs(bottom - stageBottom) < 1) return
        stageTop = top
        stageBottom = bottom
        paintPicture()
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w, h, oldw, oldh)
        paintPicture()
    }

    private fun paintPicture() {
        val w = width
        val h = height
        if (w <= 0 || h <= 0) return
        val (top, bottom) = AlertScene.plain(look)
        plain.shader = LinearGradient(0f, 0f, 0f, h.toFloat(), NightArt.col(top), NightArt.col(bottom), Shader.TileMode.CLAMP)
        invalidate()
        // The size, the stage and the look come in one go: paint once, after all of them.
        job++
        removeCallbacks(painter)
        post(painter)
    }

    private fun startPainting() {
        val w = width
        val h = height
        val which = look
        val foot = if (stageBottom > 0) stageBottom else h * 0.62f
        val room = if (stageBottom > 0) stageBottom - stageTop else h * 0.42f
        // As large as the room allows, and never wider than the screen.
        val px = min(w / WIDE, room / TALL).coerceAtLeast(w / WIDE * 0.35f)
        val frame = AlertFrame(
            left = WIDE / 2 - w / 2f / px,
            top = GROUND - foot / px,
            right = WIDE / 2 + w / 2f / px,
            bottom = GROUND + (h - foot) / px,
            px = px,
        )
        val number = job
        thread(name = "alert-scene") {
            val done = try {
                val scene = AlertScene.of(which, frame)
                Picture(scene, frame, layer(w, h, frame) { scene.back(it) }, if (scene.hasFront) layer(w, h, frame) { scene.front(it) } else null)
            } catch (e: OutOfMemoryError) {
                null // the plain sky stays
            }
            post {
                if (number == job && done != null) {
                    // Painted again for a new size: go on where it was.
                    if (picture == null) shownAt = SystemClock.uptimeMillis()
                    picture = done
                    invalidate()
                }
            }
        }
    }

    private fun layer(w: Int, h: Int, f: AlertFrame, draw: (Canvas) -> Unit): Bitmap {
        val shrink = min(1f, 1800f / max(w, h))
        val bmp = Bitmap.createBitmap(max(1, (w * shrink).toInt()), max(1, (h * shrink).toInt()), Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        c.scale(shrink, shrink)
        enter(c, f)
        draw(c)
        return bmp
    }

    /** From pixels to the drawing's units. */
    private fun enter(c: Canvas, f: AlertFrame) {
        c.scale(f.px, f.px)
        c.translate(-f.left, -f.top)
    }

    override fun onDraw(canvas: Canvas) {
        val w = width.toFloat()
        val h = height.toFloat()
        val p = picture
        if (p == null) {
            canvas.drawRect(0f, 0f, w, h, plain)
            return
        }
        val since = SystemClock.uptimeMillis() - shownAt
        val t = if (still) AlertScene.STILL else since / 1000f
        box.set(0f, 0f, w, h)
        canvas.drawBitmap(p.back, null, box, image)
        canvas.save()
        enter(canvas, p.frame)
        p.scene.between(canvas, t)
        canvas.restore()
        p.front?.let { canvas.drawBitmap(it, null, box, image) }
        canvas.save()
        enter(canvas, p.frame)
        p.scene.over(canvas, t)
        canvas.restore()
        if (still) return
        if (since < FADE_MS) {
            plain.alpha = (255 * (1 - since / FADE_MS)).toInt()
            canvas.drawRect(0f, 0f, w, h, plain)
            plain.alpha = 255
        }
        postInvalidateOnAnimation()
    }

    private companion object {
        // The drawing: this wide, its things this tall, standing on this line.
        const val WIDE = 360f
        const val TALL = 345f
        const val GROUND = 530f
        const val FADE_MS = 300f
    }
}
