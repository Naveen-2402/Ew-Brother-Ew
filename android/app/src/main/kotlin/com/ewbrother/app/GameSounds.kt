package com.ewbrother.app

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.SoundPool

/**
 * Short sounds for the Play tab's games. They play at media volume, mix with music, and stay quiet
 * when the phone is on silent or vibrate. Called on the main thread only.
 */
object GameSounds {
    private val files = mapOf(
        "pour" to R.raw.game_pour,
        "glass" to R.raw.game_glass,
        "no" to R.raw.game_no,
        "slide" to R.raw.game_slide,
        "thud" to R.raw.game_thud,
        "crack" to R.raw.game_crack,
        "splash" to R.raw.game_splash,
        "step" to R.raw.game_step,
        "clang" to R.raw.game_clang,
        "place" to R.raw.game_place,
        "tick" to R.raw.game_tick,
        "boom" to R.raw.game_boom,
        "paper" to R.raw.game_paper,
        "seal" to R.raw.game_seal,
        "win" to R.raw.game_win,
        "star" to R.raw.game_star,
    )
    private var pool: SoundPool? = null
    private val ids = HashMap<String, Int>()

    /** Reads the files in the background; a sound asked for before that is skipped. */
    fun load(ctx: Context) {
        if (pool != null) return
        val made = SoundPool.Builder()
            .setMaxStreams(4)
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_GAME)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build(),
            )
            .build()
        for ((name, res) in files) ids[name] = made.load(ctx, res, 1)
        pool = made
    }

    fun play(ctx: Context, name: String, rate: Float) {
        val audio = ctx.getSystemService(AudioManager::class.java) ?: return
        if (audio.ringerMode != AudioManager.RINGER_MODE_NORMAL) return
        load(ctx)
        val id = ids[name] ?: return
        pool?.play(id, 0.8f, 0.8f, 1, 0, rate.coerceIn(0.5f, 2f))
    }

    fun release() {
        pool?.release()
        pool = null
        ids.clear()
    }
}
