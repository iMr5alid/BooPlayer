package org.moonfin.nativevideo

import java.nio.ByteBuffer
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Test

class Hdr10PlusSeiTest {
    private val hdr10Plus = byteArrayOf(0xB5.toByte(), 0, 0x3C, 0, 1, 4, 1, 9)
    private val stop = byteArrayOf(0x80.toByte())
    private val parameters = nal(32, byteArrayOf(1, 2, 3))
    private val picture = nal(1, ByteArray(4_000) { (it % 250 + 4).toByte() })
    private val dolbyVision = nal(62, byteArrayOf(7, 8, 9))

    @Test
    fun `the metadata goes and the picture with its Dolby Vision data stays`() {
        assertStripped(
            parameters + picture + dolbyVision,
            parameters + nal(39, message(4, hdr10Plus) + stop) + picture + dolbyVision,
        )
    }

    @Test
    fun `other messages in the same place are kept`() {
        val light = message(137, byteArrayOf(1, 0, 0, 4, 5))
        assertStripped(
            nal(39, light + stop) + picture,
            nal(39, message(4, hdr10Plus) + light + stop) + picture,
        )
    }

    @Test
    fun `a message with escaped zeros is understood`() {
        val escaped = byteArrayOf(4, 9, 0xB5.toByte(), 0, 0x3C, 0, 1, 4, 0, 0, 3, 1)
        assertStripped(picture, nal(39, escaped + stop) + picture)
    }

    @Test
    fun `captions and anything unreadable are left alone`() {
        assertUntouched(nal(39, message(4, byteArrayOf(0xB5.toByte(), 0, 0x31, 0, 1, 4, 1)) + stop) + picture)
        assertUntouched(nal(39, byteArrayOf(4, 20, 0xB5.toByte())) + picture)
        assertUntouched(byteArrayOf(0, 0, 0, 4, 0x4e, 1, 4, 0))
        assertUntouched(parameters + picture)
        assertUntouched(ByteArray(0))
    }

    @Test
    fun `nothing behind the start of the picture is read as metadata`() {
        assertUntouched(picture + nal(39, message(4, hdr10Plus) + stop))
    }

    private fun assertStripped(expected: ByteArray, sample: ByteArray) {
        val buffer = direct(sample)
        assertEquals(true, Hdr10PlusSei.strip(buffer))
        assertEquals(0, buffer.position())
        assertArrayEquals(expected, ByteArray(buffer.remaining()).also { buffer.get(it) })
    }

    private fun assertUntouched(sample: ByteArray) {
        val buffer = direct(sample)
        assertEquals(false, Hdr10PlusSei.strip(buffer))
        assertArrayEquals(sample, ByteArray(buffer.remaining()).also { buffer.get(it) })
    }

    // As a decoder's input is: outside the heap, with room to spare.
    private fun direct(sample: ByteArray): ByteBuffer =
        ByteBuffer.allocateDirect(sample.size + 64).put(sample).apply { flip() }

    private fun message(type: Int, body: ByteArray): ByteArray =
        byteArrayOf(type.toByte(), body.size.toByte()) + body

    private fun nal(type: Int, body: ByteArray): ByteArray =
        byteArrayOf(0, 0, 0, 1, (type shl 1).toByte(), 1) + body
}
