package org.moonfin.nativevideo

import androidx.media3.common.C
import androidx.media3.common.ColorInfo
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.extractor.TrackOutput
import java.nio.ByteBuffer
import java.nio.ByteOrder

/**
 * Fills in the HDR color details of a Dolby Vision track that came without
 * them, which Matroska files often do.
 *
 * Android sets the decoder up before it sees a frame. With no color details it
 * opens as SDR, so the screen or the TV never enters HDR. The details are the
 * ones every PQ Dolby Vision stream has. A base layer that says it is
 * something else, like profile 8.4's HLG, is left alone.
 *
 * From Silo's DolbyVisionColorInfoExtractorsFactory.kt
 * (https://github.com/Silo-Server/silo-android, AGPL-3.0-or-later).
 */
@UnstableApi
internal class DolbyVisionColorTrackOutput(private val output: TrackOutput) : TrackOutput by output {
    override fun format(format: Format) = output.format(format.withDolbyVisionColor())
}

@UnstableApi
internal fun Format.withDolbyVisionColor(): Format {
    if (sampleMimeType != MimeTypes.VIDEO_DOLBY_VISION) return this
    val current = colorInfo
    val transfer = current?.colorTransfer ?: Format.NO_VALUE
    if (transfer != Format.NO_VALUE && transfer != C.COLOR_TRANSFER_ST2084) return this
    if (current != null &&
        current.colorSpace == C.COLOR_SPACE_BT2020 &&
        transfer == C.COLOR_TRANSFER_ST2084 &&
        current.colorRange != Format.NO_VALUE
    ) {
        return this
    }
    val repaired = (current?.buildUpon() ?: ColorInfo.Builder())
        .setColorSpace(C.COLOR_SPACE_BT2020)
        .setColorTransfer(C.COLOR_TRANSFER_ST2084)
        .setColorRange(
            current?.colorRange?.takeIf { it != Format.NO_VALUE } ?: C.COLOR_RANGE_LIMITED,
        )
        .setHdrStaticInfo(current?.hdrStaticInfo ?: defaultHdrStaticInfo())
        .build()
    return buildUpon().setColorInfo(repaired).build()
}

/**
 * CTA-861.3 static metadata for a P3-D65 master at 1000 nits. It only gets the
 * decoder started: the Dolby Vision data in the stream is what each frame is
 * shown by.
 */
private fun defaultHdrStaticInfo(): ByteArray =
    ByteBuffer.allocate(25).order(ByteOrder.LITTLE_ENDIAN).apply {
        put(0) // Static metadata type 1.
        putShort(34_000.toShort()) // Red x 0.680
        putShort(16_000) // Red y 0.320
        putShort(13_250) // Green x 0.265
        putShort(34_500.toShort()) // Green y 0.690
        putShort(7_500) // Blue x 0.150
        putShort(3_000) // Blue y 0.060
        putShort(15_635) // White x 0.3127
        putShort(16_450) // White y 0.3290
        putShort(1_000) // Brightest 1000 nits
        putShort(50) // Darkest 0.005 nits
        putShort(1_000) // MaxCLL
        putShort(400) // MaxFALL
    }.array()
