package org.moonfin.nativevideo

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class FrozenPictureWatchTest {
    private val watch = FrozenPictureWatch().apply { beginSource() }
    private var counters = Any()
    private var nowMs = 0L
    private var positionMs = 60_000L

    /** Plays [seconds] on with [frames] shown in all, and gives what it asked for. */
    private fun play(seconds: Int, frames: Int, durationMs: Long = 7_200_000L): List<FrozenPictureWatch.Step> =
        (1..seconds).mapNotNull {
            nowMs += 1_000
            positionMs += 1_000
            watch.sample(nowMs, true, positionMs, durationMs, frames, counters)
        }

    @Test
    fun `a picture that moves after a pause is left alone`() {
        watch.onRenderedFirstFrame()
        watch.onResumed()
        assertTrue(watch.watching)
        play(1, frames = 100)
        assertEquals(emptyList<Any>(), play(1, frames = 124))
        assertFalse(watch.watching)
    }

    @Test
    fun `a frozen one gets a step back, then a fresh start, and no more`() {
        watch.onRenderedFirstFrame()
        watch.onResumed()
        assertEquals(listOf(FrozenPictureWatch.Step.STEP_BACK), play(6, frames = 100))
        positionMs -= FrozenPictureWatch.STEP_BACK_MS
        assertEquals(listOf(FrozenPictureWatch.Step.REOPEN), play(7, frames = 100))
        // The film opened again with a decoder that counts from zero.
        counters = Any()
        assertEquals(emptyList<Any>(), play(20, frames = 0))
        assertFalse(watch.watching)
        watch.onResumed()
        assertFalse(watch.watching)
    }

    @Test
    fun `waiting for data doesn't count as frozen`() {
        watch.onRenderedFirstFrame()
        watch.onResumed()
        play(4, frames = 100)
        nowMs += 30_000
        assertNull(watch.sample(nowMs, false, positionMs, 0, 100, counters))
        assertEquals(emptyList<Any>(), play(4, frames = 100))
    }

    @Test
    fun `a film that has yet to show a frame, and its last seconds, are left alone`() {
        watch.onResumed()
        assertFalse(watch.watching)
        watch.onRenderedFirstFrame()
        watch.onResumed()
        assertEquals(emptyList<Any>(), play(20, frames = 100, durationMs = positionMs + 4_000))
    }
}
