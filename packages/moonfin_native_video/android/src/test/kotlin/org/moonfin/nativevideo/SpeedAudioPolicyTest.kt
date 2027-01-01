package org.moonfin.nativevideo

import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

@androidx.annotation.OptIn(UnstableApi::class)
class SpeedAudioPolicyTest {
    private fun format(mime: String) = Format.Builder().setSampleMimeType(mime).build()

    @Test
    fun `only another speed needs decoded sound`() {
        assertFalse(SpeedAudioPolicy.needsDecodedAudio(1f))
        assertTrue(SpeedAudioPolicy.needsDecodedAudio(1.25f))
        assertTrue(SpeedAudioPolicy.needsDecodedAudio(0.75f))
        assertFalse(SpeedAudioPolicy.needsDecodedAudio(Float.NaN))
    }

    @Test
    fun `a bitstream is decoded only while speed needs it and something here can`() {
        val dolby = format(MimeTypes.AUDIO_E_AC3_JOC)
        assertTrue(SpeedAudioPolicy.shouldDecode(dolby, needed = true) { true })
        assertFalse(SpeedAudioPolicy.shouldDecode(dolby, needed = false) { true })
        assertFalse(SpeedAudioPolicy.shouldDecode(dolby, needed = true) { false })
        assertFalse(SpeedAudioPolicy.shouldDecode(format(MimeTypes.AUDIO_RAW), needed = true) { true })
    }
}
