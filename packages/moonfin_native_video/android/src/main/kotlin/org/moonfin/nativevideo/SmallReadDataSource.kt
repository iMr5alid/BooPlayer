package org.moonfin.nativevideo

import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec

/**
 * Answers an extractor's small reads from memory.
 *
 * Media3's Matroska extractor reads its index one to eight bytes at a time, and
 * each of those goes through every layer underneath with its locks. A remux with
 * dozens of picture subtitles has an index of several megabytes, which keeps a
 * television's processor busy for seconds before the film starts.
 *
 * Large reads go straight through, so the film itself isn't copied twice, and no
 * read waits for more than the layer below has ready.
 *
 * From Silo's SmallReadDataSource.kt
 * (https://github.com/Silo-Server/silo-android, AGPL-3.0-or-later).
 */
@UnstableApi
internal class SmallReadDataSource(private val upstream: DataSource) : DataSource by upstream {
    private val held = ByteArray(HELD_BYTES)
    private var position = 0
    private var limit = 0

    override fun open(dataSpec: DataSpec): Long {
        position = 0
        limit = 0
        return upstream.open(dataSpec)
    }

    // Delegation leaves Java's default methods behind, and Media3 picks an
    // extractor by these headers.
    override fun getResponseHeaders(): Map<String, List<String>> = upstream.responseHeaders

    override fun read(target: ByteArray, offset: Int, length: Int): Int {
        if (length == 0) return 0
        if (position == limit) {
            if (length >= held.size) return upstream.read(target, offset, length)
            val count = upstream.read(held, 0, held.size)
            if (count <= 0) return count
            position = 0
            limit = count
        }
        val count = minOf(length, limit - position)
        held.copyInto(target, offset, position, position + count)
        position += count
        return count
    }

    override fun close() {
        position = 0
        limit = 0
        upstream.close()
    }

    class Factory(private val upstream: DataSource.Factory) : DataSource.Factory {
        override fun createDataSource(): DataSource = SmallReadDataSource(upstream.createDataSource())
    }

    private companion object {
        const val HELD_BYTES = 32 * 1024
    }
}
