package org.moonfin.nativevideo

import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlaybackException
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@OptIn(UnstableApi::class)
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28], manifest = Config.NONE)
class DamagedVideoPolicyTest {
    private val hour = 3_600_000L

    private fun playing() = DamagedVideoPolicy().apply {
        beginSource()
        onRenderedFirstFrame()
    }

    private fun DamagedVideoPolicy.next(
        position: Long,
        buffered: Long = position,
        damage: Boolean = true,
        wholeFile: Boolean = true,
        duration: Long = hour,
    ) = nextStartMs(damage, wholeFile, position, buffered, duration)

    @Test
    fun jumpsFiveSecondsPastTheDamageThenTenThenStops() {
        val policy = playing()
        assertEquals(65_000L, policy.next(60_000))
        // The new stretch is damaged too, and failed before a frame was drawn.
        assertEquals(75_000L, policy.next(60_000))
        assertNull(policy.next(75_000))
        policy.beginSource()
        policy.onRenderedFirstFrame()
        assertEquals(15_000L, policy.next(10_000))
    }

    @Test
    fun aSecondBadSpotLaterInTheFilmIsSkippedToo() {
        val policy = playing()
        policy.next(60_000)
        policy.onRenderedFirstFrame()
        assertEquals(610_000L, policy.next(600_000))
    }

    @Test
    fun damageMetFarAheadIsLeftUntilPlaybackIsNear() {
        assertNull(playing().next(60_000, buffered = 65_001))
        assertEquals(68_000L, playing().next(60_000, buffered = 63_000))
    }

    @Test
    fun aFileThatNeverDrewAFrameIsLeftToTheServer() {
        assertNull(DamagedVideoPolicy().apply { beginSource() }.next(0))
    }

    @Test
    fun otherErrorsStreamsAndTheVeryEndAreLeftAlone() {
        assertNull(playing().next(60_000, damage = false))
        assertNull(playing().next(60_000, wholeFile = false))
        assertNull(playing().next(hour - 5_500))
        assertNull(playing().next(60_000, duration = C.TIME_UNSET))
    }

    @Test
    fun onlyTheContainerOrTheVideoDecoderCountsAsDamage() {
        fun decoding(mime: String) = ExoPlaybackException.createForRenderer(
            IllegalStateException(), "renderer", 0,
            Format.Builder().setSampleMimeType(mime).build(), C.FORMAT_HANDLED, null, false,
            PlaybackException.ERROR_CODE_DECODING_FAILED,
        )
        assertTrue(DamagedVideoPolicy.isVideoDamage(decoding(MimeTypes.VIDEO_H265)))
        assertFalse(DamagedVideoPolicy.isVideoDamage(decoding(MimeTypes.AUDIO_E_AC3)))
        fun source(code: Int) = ExoPlaybackException.createForSource(java.io.IOException(), code)
        assertTrue(DamagedVideoPolicy.isVideoDamage(source(PlaybackException.ERROR_CODE_PARSING_CONTAINER_MALFORMED)))
        assertFalse(DamagedVideoPolicy.isVideoDamage(source(PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED)))
    }
}
