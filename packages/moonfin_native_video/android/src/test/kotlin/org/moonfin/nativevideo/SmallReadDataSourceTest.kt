package org.moonfin.nativevideo

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.TransferListener
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@androidx.annotation.OptIn(UnstableApi::class)
@RunWith(RobolectricTestRunner::class)
class SmallReadDataSourceTest {
    private val film = ByteArray(200_000) { (it * 31).toByte() }

    /** Hands over at most [most] bytes at a time and counts how often it's asked. */
    private inner class Film(private val most: Int) : DataSource {
        var reads = 0
        private var at = 0
        override fun addTransferListener(transferListener: TransferListener) = Unit
        override fun open(dataSpec: DataSpec): Long {
            at = dataSpec.position.toInt()
            return (film.size - at).toLong()
        }
        override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
            reads++
            if (at == film.size) return C.RESULT_END_OF_INPUT
            val count = minOf(length, most, film.size - at)
            film.copyInto(buffer, offset, at, at + count)
            at += count
            return count
        }
        override fun getUri(): Uri? = null
        override fun getResponseHeaders(): Map<String, List<String>> = mapOf("Content-Type" to listOf("video/x-matroska"))
        override fun close() = Unit
    }

    private fun DataSource.readAll(step: (Int) -> Int): ByteArray {
        val out = ByteArray(film.size)
        var at = 0
        var turn = 0
        while (at < out.size) {
            val count = read(out, at, minOf(step(turn++), out.size - at))
            if (count == C.RESULT_END_OF_INPUT) break
            at += count
        }
        return out.copyOf(at)
    }

    @Test
    fun `small reads come from memory and add up to the same film`() {
        val below = Film(most = 8_192)
        val source = SmallReadDataSource(below)
        source.open(DataSpec(Uri.EMPTY))
        assertArrayEquals(film, source.readAll { 1 + it % 8 })
        assertEquals(C.RESULT_END_OF_INPUT, source.read(ByteArray(4), 0, 4))
        assertEquals(film.size / 8_192 + 2, below.reads)
        assertEquals(listOf("video/x-matroska"), source.responseHeaders["Content-Type"])
    }

    @Test
    fun `large reads pass through and a new place starts clean`() {
        val source = SmallReadDataSource(Film(most = Int.MAX_VALUE))
        source.open(DataSpec(Uri.EMPTY))
        assertArrayEquals(film, source.readAll { if (it % 2 == 0) 3 else 70_000 })
        source.close()
        source.open(DataSpec(Uri.EMPTY, 1_000, C.LENGTH_UNSET.toLong()))
        val next = ByteArray(5)
        assertEquals(5, source.read(next, 0, 5))
        assertArrayEquals(film.copyOfRange(1_000, 1_005), next)
    }
}
