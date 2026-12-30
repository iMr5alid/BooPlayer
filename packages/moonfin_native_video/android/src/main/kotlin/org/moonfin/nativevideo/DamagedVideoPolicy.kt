package org.moonfin.nativevideo

import androidx.media3.common.PlaybackException
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlaybackException

/**
 * Jumps over a damaged stretch of a film instead of ending it, or having the
 * server transcode the rest.
 *
 * A bad sample leaves the extractor or the decoder failed for good, so the file
 * is opened again a little further on. Twice at most for one source, and only
 * while the failure is close to what is on screen: read-ahead can meet the
 * damage minutes early, and jumping then would lose good footage.
 *
 * The rules come from Silo's DamagedVideoRecovery.kt
 * (https://github.com/Silo-Server/silo-android, AGPL-3.0-or-later).
 *
 * The caller owns the player, so this stays a plain object a JVM test can drive.
 */
class DamagedVideoPolicy {
    private var skips = 0
    private var target = 0L
    private var frameSeen = false

    fun beginSource() {
        skips = 0
        target = 0L
        frameSeen = false
    }

    fun onRenderedFirstFrame() {
        frameSeen = true
    }

    /**
     * Where to open the file again after [error], or null to leave the error to
     * the other recoveries. [positionMs] is what is on screen and [bufferedMs]
     * how far loading got.
     */
    fun nextStartMs(
        isVideoDamage: Boolean,
        isWholeFile: Boolean,
        positionMs: Long,
        bufferedMs: Long,
        durationMs: Long,
    ): Long? {
        // Nothing drawn yet means the file won't play at all, which a transcode
        // answers and a jump doesn't.
        if (!isVideoDamage || !isWholeFile || !frameSeen && skips == 0) return null
        if (skips >= MAX_SKIPS || positionMs < 0 || durationMs <= 0) return null
        // After a skip that failed before its first frame, the position can
        // still be from before it.
        val position = if (!frameSeen) maxOf(target, positionMs) else positionMs
        val damage = maxOf(position, bufferedMs)
        if (damage - position > MAX_READ_AHEAD_MS) return null
        val next = damage + if (skips == 0) FIRST_SKIP_MS else SECOND_SKIP_MS
        if (next >= durationMs - END_MARGIN_MS) return null
        skips++
        target = next
        frameSeen = false
        return next
    }

    companion object {
        const val MAX_SKIPS = 2
        internal const val MAX_READ_AHEAD_MS = 5_000L
        private const val FIRST_SKIP_MS = 5_000L
        private const val SECOND_SKIP_MS = 10_000L
        private const val END_MARGIN_MS = 1_000L

        /** Whether [error] is the file's own damage rather than the network's or the device's. */
        @androidx.annotation.OptIn(UnstableApi::class)
        fun isVideoDamage(error: PlaybackException): Boolean = when (error.errorCode) {
            PlaybackException.ERROR_CODE_PARSING_CONTAINER_MALFORMED -> true
            PlaybackException.ERROR_CODE_DECODING_FAILED -> {
                val renderer = error as? ExoPlaybackException
                renderer?.type == ExoPlaybackException.TYPE_RENDERER &&
                    renderer.rendererFormat?.sampleMimeType?.startsWith("video/") == true
            }
            else -> false
        }
    }
}
