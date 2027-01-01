package org.moonfin.nativevideo

import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.audio.AudioOffloadSupport
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.audio.ForwardingAudioSink
import kotlin.math.abs

/**
 * What the sound needs for a speed other than 1x to take effect.
 *
 * Only decoded sound can play faster or slower. Dolby or DTS sent to a receiver
 * as it is, and tunneled sound, stay at 1x, and the picture follows the sound,
 * so choosing a speed did nothing on a TV with a receiver. While another speed
 * is on, this device decodes the sound itself, and at 1x it goes out untouched
 * again. Sound nothing here can decode stays as it is.
 *
 * The rules come from Silo's PlaybackSpeedAudioPolicy.kt
 * (https://github.com/Silo-Server/silo-android, AGPL-3.0-or-later).
 */
object SpeedAudioPolicy {
    fun needsDecodedAudio(speed: Float): Boolean = speed.isFinite() && abs(speed - 1f) > 0.001f

    fun shouldDecode(format: Format, needed: Boolean, decodesHere: (String) -> Boolean): Boolean {
        val mime = format.sampleMimeType ?: return false
        return needed && MimeTypes.isAudio(mime) && mime != MimeTypes.AUDIO_RAW && decodesHere(mime)
    }
}

/**
 * Turns down a bitstream while [shouldDecode] says so, which sends the track to
 * a decoder. [onTurnedDown] hears of one the output could have taken, so it can
 * have it back at 1x.
 */
@UnstableApi
class SpeedDecodeAudioSink(
    delegate: AudioSink,
    private val shouldDecode: (Format) -> Boolean,
    private val onTurnedDown: () -> Unit,
) : ForwardingAudioSink(delegate) {
    override fun supportsFormat(format: Format): Boolean =
        super.supportsFormat(format) && !turnsDown(format)

    override fun getFormatSupport(format: Format): Int {
        val support = super.getFormatSupport(format)
        return if (support != AudioSink.SINK_FORMAT_UNSUPPORTED && turnsDown(format)) {
            AudioSink.SINK_FORMAT_UNSUPPORTED
        } else {
            support
        }
    }

    override fun getFormatOffloadSupport(format: Format): AudioOffloadSupport =
        if (shouldDecode(format)) AudioOffloadSupport.DEFAULT_UNSUPPORTED else super.getFormatOffloadSupport(format)

    private fun turnsDown(format: Format): Boolean = shouldDecode(format).also { if (it) onTurnedDown() }
}
