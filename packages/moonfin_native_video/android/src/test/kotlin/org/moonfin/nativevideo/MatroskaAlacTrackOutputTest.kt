package org.moonfin.nativevideo

import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.extractor.DiscardingTrackOutput
import androidx.media3.extractor.ExtractorOutput
import androidx.media3.extractor.SeekMap
import androidx.media3.extractor.TrackOutput
import java.nio.ByteBuffer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Test

/** The timing cases come from Silo's test of the same name. */
@OptIn(UnstableApi::class)
class MatroskaAlacTrackOutputTest {
    private val times = mutableListOf<Long>()
    private val recorder = object : TrackOutput by DiscardingTrackOutput() {
        override fun sampleMetadata(
            timeUs: Long,
            flags: Int,
            size: Int,
            offset: Int,
            cryptoData: TrackOutput.CryptoData?,
        ) {
            times += timeUs
        }
    }
    private val config = ByteBuffer.allocate(36).putInt(36).putInt(0x616c6163).putInt(0)
        .putInt(4096).putInt(32, 48000).array()
    private val alac = Format.Builder().setSampleMimeType(MimeTypes.AUDIO_ALAC)
        .setSampleRate(48000).setInitializationData(listOf(config)).build()

    private fun TrackOutput.emit(timeUs: Long) = sampleMetadata(timeUs, 0, 1, 0, null)

    @Test
    fun repeatedBlockTimesMoveOnByTheFrameLength() {
        val track = MatroskaAlacTrackOutput(recorder)
        track.format(alac)
        repeat(4) { track.emit(0) }
        track.emit(341_000)
        assertEquals(listOf(0L, 85_333L, 170_666L, 256_000L, 341_000L), times)
    }

    @Test
    fun otherCodecsKeepTheirTimes() {
        for (other in listOf(
            alac.buildUpon().setSampleMimeType(MimeTypes.AUDIO_AAC).build(),
            alac.buildUpon().setInitializationData(listOf(byteArrayOf())).build(),
        )) {
            times.clear()
            val track = MatroskaAlacTrackOutput(recorder)
            track.format(other)
            repeat(2) { track.emit(7) }
            assertEquals(listOf(7L, 7L), times)
        }
    }

    @Test
    fun aSeekBackToTheSameBlockIsNotARepeat() {
        val video = DiscardingTrackOutput()
        val output = MatroskaAlacExtractorOutput(object : ExtractorOutput {
            override fun track(id: Int, type: Int): TrackOutput = if (type == C.TRACK_TYPE_AUDIO) recorder else video
            override fun endTracks() = Unit
            override fun seekMap(seekMap: SeekMap) = Unit
        })
        assertSame(video, output.track(1, C.TRACK_TYPE_VIDEO))
        val audio = output.track(2, C.TRACK_TYPE_AUDIO)
        audio.format(alac)
        audio.emit(341_000)
        output.onSeek()
        audio.emit(341_000)
        assertEquals(listOf(341_000L, 341_000L), times)
    }
}
