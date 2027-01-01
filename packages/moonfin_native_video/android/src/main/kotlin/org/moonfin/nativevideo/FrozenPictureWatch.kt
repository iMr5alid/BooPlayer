package org.moonfin.nativevideo

/**
 * Notices a picture that stays frozen after a pause while the sound plays on.
 *
 * Some televisions come back from a pause with a decoder that never shows
 * another frame. The player sees nothing wrong, since its clock is the sound.
 * A small step back wakes most of them. Opening the film again at the same spot
 * is the second try, and there is no third.
 *
 * The rules come from Silo's PostResumeVideoStallDetector.kt
 * (https://github.com/Silo-Server/silo-android, AGPL-3.0-or-later).
 *
 * The caller owns the player, so this stays a plain object a JVM test can drive.
 */
class FrozenPictureWatch {
    enum class Step { STEP_BACK, REOPEN }

    private enum class Stage { IDLE, RESUMED, STEPPED_BACK, REOPENED, SPENT }

    private var stage = Stage.IDLE
    private var frameSeen = false
    private var startOver = false
    private var sinceMs = 0L
    private var fromPositionMs = 0L
    private var fromFrames = 0
    private var fromCounters: Any? = null

    /** Whether there is anything left to look out for. */
    val watching: Boolean get() = stage != Stage.IDLE && stage != Stage.SPENT

    fun beginSource() {
        stage = Stage.IDLE
        frameSeen = false
    }

    fun onRenderedFirstFrame() {
        frameSeen = true
    }

    /** The viewer pressed play after a pause. */
    fun onResumed() {
        if (!frameSeen || stage == Stage.SPENT) return
        if (stage == Stage.IDLE) stage = Stage.RESUMED
        startOver = true
    }

    /**
     * Looks at the player once, about every second while [watching]. [frames]
     * is how many it has shown by its own [counters], which a reopened decoder
     * replaces. Returns what to try, if it's time for that.
     */
    fun sample(
        nowMs: Long,
        playing: Boolean,
        positionMs: Long,
        durationMs: Long,
        frames: Int,
        counters: Any,
    ): Step? {
        if (!watching) return null
        // Paused or buffering, where no frame is due. Time counts from when it
        // plays again.
        if (!playing) {
            startOver = true
            return null
        }
        // The last seconds may have no picture of their own.
        if (durationMs > 0 && durationMs - positionMs <= END_GUARD_MS) return null
        if (startOver || counters !== fromCounters || frames < fromFrames || positionMs < fromPositionMs) {
            begin(stage, nowMs, positionMs, frames, counters)
            return null
        }
        if (frames > fromFrames) {
            stage = Stage.IDLE
            return null
        }
        if (positionMs - fromPositionMs < MIN_ADVANCE_MS || nowMs - sinceMs < GRACE_MS) return null
        return when (stage) {
            Stage.RESUMED -> Step.STEP_BACK.also { begin(Stage.STEPPED_BACK, nowMs, positionMs, frames, counters) }
            Stage.STEPPED_BACK -> Step.REOPEN.also { begin(Stage.REOPENED, nowMs, positionMs, frames, counters) }
            else -> {
                stage = Stage.SPENT
                null
            }
        }
    }

    private fun begin(next: Stage, nowMs: Long, positionMs: Long, frames: Int, counters: Any) {
        stage = next
        startOver = false
        sinceMs = nowMs
        fromPositionMs = positionMs
        fromFrames = frames
        fromCounters = counters
    }

    companion object {
        const val SAMPLE_MS = 1_000L
        const val STEP_BACK_MS = 250L
        private const val GRACE_MS = 5_000L
        private const val MIN_ADVANCE_MS = 750L
        private const val END_GUARD_MS = 5_000L
    }
}
