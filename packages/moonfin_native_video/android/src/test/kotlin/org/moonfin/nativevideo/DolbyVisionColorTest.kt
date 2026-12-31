package org.moonfin.nativevideo

import androidx.media3.common.C
import androidx.media3.common.ColorInfo
import androidx.media3.common.Format
import androidx.media3.common.MimeTypes
import org.junit.Assert.assertEquals
import org.junit.Assert.assertSame
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28], manifest = Config.NONE)
class DolbyVisionColorTest {
    private fun video(mime: String = MimeTypes.VIDEO_DOLBY_VISION, color: ColorInfo? = null) =
        Format.Builder().setSampleMimeType(mime).setCodecs("dvhe.08.06").setColorInfo(color).build()

    private fun color(transfer: Int, range: Int = C.COLOR_RANGE_LIMITED) = ColorInfo.Builder()
        .setColorSpace(C.COLOR_SPACE_BT2020).setColorTransfer(transfer).setColorRange(range).build()

    @Test
    fun `a track without color details opens as HDR`() {
        val color = video().withDolbyVisionColor().colorInfo!!
        assertEquals(C.COLOR_SPACE_BT2020, color.colorSpace)
        assertEquals(C.COLOR_TRANSFER_ST2084, color.colorTransfer)
        assertEquals(C.COLOR_RANGE_LIMITED, color.colorRange)
        assertEquals(25, color.hdrStaticInfo!!.size)
    }

    @Test
    fun `details the file does give are kept`() {
        val own = ByteArray(25) { 7 }
        val partial = ColorInfo.Builder().setColorRange(C.COLOR_RANGE_FULL).setHdrStaticInfo(own).build()
        val color = video(color = partial).withDolbyVisionColor().colorInfo!!
        assertEquals(C.COLOR_RANGE_FULL, color.colorRange)
        assertEquals(C.COLOR_TRANSFER_ST2084, color.colorTransfer)
        assertSame(own, color.hdrStaticInfo)
    }

    @Test
    fun `complete, HLG and ordinary tracks pass through`() {
        for (format in listOf(
            video(color = color(C.COLOR_TRANSFER_ST2084)),
            video(color = color(C.COLOR_TRANSFER_HLG)),
            video(mime = MimeTypes.VIDEO_H265),
        )) {
            assertSame(format, format.withDolbyVisionColor())
        }
    }
}
