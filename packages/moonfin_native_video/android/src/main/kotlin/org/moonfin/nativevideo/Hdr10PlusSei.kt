package org.moonfin.nativevideo

import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer

/**
 * Takes the HDR10+ metadata out of a Dolby Vision profile 8 sample on its way to
 * a Dolby Vision decoder. Some Fire TV decoders fail on a picture that carries
 * both, and one that shows Dolby Vision has no use for the other.
 *
 * Only an Annex-B sample is touched, and only messages signed as HDR10+. The
 * picture's own data comes after them, so the search ends where that begins
 * instead of reading through every frame.
 *
 * The rules come from Silo's DolbyVisionHdr10PlusSanitizer.kt
 * (https://github.com/Silo-Server/silo-android, AGPL-3.0-or-later).
 */
internal object Hdr10PlusSei {
    /** Cuts the metadata out of [data] in place. True when there was any. */
    fun strip(data: ByteBuffer): Boolean {
        val start = data.position()
        val end = data.limit()
        if (startCodeAt(data, start, end) == 0) return false

        // Everything ahead of the picture, without what gets cut. Null until
        // something is.
        var kept: ByteArrayOutputStream? = null
        var nal = start
        while (nal < end) {
            val code = startCodeAt(data, nal, end)
            val header = nal + code
            if (header + NAL_HEADER_BYTES > end) break
            val type = (data.get(header).toInt() ushr 1) and 0x3f
            // A picture slice. What follows it is the picture and its Dolby
            // Vision data.
            if (type < FIRST_NON_PICTURE_TYPE) break
            val next = nextStartCode(data, header, end)
            val left = if (type == PREFIX_SEI) withoutHdr10Plus(data, header + NAL_HEADER_BYTES, next) else null
            if (left == null) {
                kept?.write(data, nal, next)
            } else {
                val out = kept ?: ByteArrayOutputStream().also {
                    it.write(data, start, nal)
                    kept = it
                }
                if (left.isNotEmpty()) {
                    out.write(data, nal, header + NAL_HEADER_BYTES)
                    out.write(escaped(left))
                }
            }
            nal = next
        }
        val front = kept?.toByteArray() ?: return false

        // The front got shorter, so the rest moves up against it.
        val rest = data.duplicate().apply {
            limit(end)
            position(nal)
        }
        val target = data.duplicate().apply {
            limit(end)
            position(start)
        }
        target.put(front)
        target.put(rest.slice())
        data.limit(target.position())
        data.position(start)
        return true
    }

    /**
     * The SEI message bytes between [from] and [to] with the HDR10+ ones gone,
     * empty when no other message is left, or null when there was none to take
     * or the bytes make no sense.
     */
    private fun withoutHdr10Plus(data: ByteBuffer, from: Int, to: Int): ByteArray? {
        val sei = unescaped(data, from, to)
        val left = ByteArrayOutputStream(sei.size)
        var removed = false
        var keptMessage = false
        var at = 0
        while (at < sei.size) {
            if (sei[at] == STOP_BIT) {
                left.write(sei, at, sei.size - at)
                break
            }
            val message = at
            val (type, sizeAt) = extendedValue(sei, at) ?: return null
            val (size, bodyAt) = extendedValue(sei, sizeAt) ?: return null
            if (bodyAt + size > sei.size) return null
            at = bodyAt + size
            if (type == REGISTERED_USER_DATA && isHdr10Plus(sei, bodyAt, size)) {
                removed = true
            } else {
                left.write(sei, message, at - message)
                keptMessage = true
            }
        }
        if (!removed) return null
        return if (keptMessage) left.toByteArray() else ByteArray(0)
    }

    private fun isHdr10Plus(sei: ByteArray, bodyAt: Int, size: Int): Boolean =
        size > SIGNATURE.size &&
            SIGNATURE.indices.all { sei[bodyAt + it] == SIGNATURE[it] } &&
            sei[bodyAt + SIGNATURE.size] in 0..1

    /** A value written as a run of 0xFF and a last byte, and where it ends. */
    private fun extendedValue(sei: ByteArray, from: Int): Pair<Int, Int>? {
        var value = 0
        var at = from
        while (at < sei.size) {
            val byte = sei[at++].toInt() and 0xff
            value += byte
            if (byte != 0xff) return value to at
        }
        return null
    }

    /** The length of the start code at [at], or zero when there is none. */
    private fun startCodeAt(data: ByteBuffer, at: Int, end: Int): Int {
        if (at + 3 > end || data.get(at) != ZERO || data.get(at + 1) != ZERO) return 0
        if (data.get(at + 2) == ONE) return 3
        return if (at + 4 <= end && data.get(at + 2) == ZERO && data.get(at + 3) == ONE) 4 else 0
    }

    private fun nextStartCode(data: ByteBuffer, from: Int, end: Int): Int {
        for (at in from until end) if (startCodeAt(data, at, end) != 0) return at
        return end
    }

    private fun unescaped(data: ByteBuffer, from: Int, to: Int): ByteArray {
        val out = ByteArrayOutputStream((to - from).coerceAtLeast(0))
        var zeros = 0
        for (at in from until to) {
            val byte = data.get(at).toInt() and 0xff
            if (zeros >= 2 && byte == 3 && at + 1 < to && (data.get(at + 1).toInt() and 0xff) <= 3) {
                zeros = 0
                continue
            }
            out.write(byte)
            zeros = if (byte == 0) zeros + 1 else 0
        }
        return out.toByteArray()
    }

    private fun escaped(sei: ByteArray): ByteArray {
        val out = ByteArrayOutputStream(sei.size + 8)
        var zeros = 0
        for (value in sei) {
            val byte = value.toInt() and 0xff
            if (zeros >= 2 && byte <= 3) {
                out.write(3)
                zeros = 0
            }
            out.write(byte)
            zeros = if (byte == 0) zeros + 1 else 0
        }
        return out.toByteArray()
    }

    private fun ByteArrayOutputStream.write(data: ByteBuffer, from: Int, to: Int) {
        for (at in from until to) write(data.get(at).toInt())
    }

    private const val ZERO: Byte = 0
    private const val ONE: Byte = 1
    private const val STOP_BIT: Byte = 0x80.toByte()
    private const val NAL_HEADER_BYTES = 2
    private const val FIRST_NON_PICTURE_TYPE = 32
    private const val PREFIX_SEI = 39
    private const val REGISTERED_USER_DATA = 4

    // The country and maker codes HDR10+ (ST 2094-40) is registered under.
    private val SIGNATURE = byteArrayOf(0xB5.toByte(), 0x00, 0x3C, 0x00, 0x01, 0x04)
}
