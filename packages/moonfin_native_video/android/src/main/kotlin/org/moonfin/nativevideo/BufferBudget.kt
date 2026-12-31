package org.moonfin.nativevideo

import androidx.annotation.OptIn
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.DefaultLoadControl

/**
 * How much of a stream the player keeps in memory.
 *
 * A 4K remux runs through 10 MB a second, so what it can ride out on a weak
 * connection comes down to bytes. Half the app's heap goes to the film when
 * the heap can still keep [HEAP_RESERVE_BYTES] for everything else, which
 * Dolby Vision needs most.
 *
 * The numbers follow Silo's PlaybackBufferPolicy.kt
 * (https://github.com/Silo-Server/silo-android, AGPL-3.0-or-later).
 */
@OptIn(UnstableApi::class)
internal object BufferBudget {
    private const val MB = 1024L * 1024

    const val HEAP_RESERVE_BYTES = 144 * MB
    const val MAX_BYTES = 192 * MB

    /**
     * How long loading may pause once the buffer is full. Media3's own numbers
     * leave the connection idle for over a minute of film, and the proxies in
     * front of many servers close it after 60 seconds.
     */
    const val MAX_IDLE_MS = 15_000
    const val DEPTH_MS = 180_000

    /** Enough after a stall that the next one isn't seconds away. */
    const val AFTER_REBUFFER_MS = 5_000

    fun bytes(maxHeapBytes: Long, totalRamBytes: Long): Int {
        val share = maxOf(
            maxHeapBytes / 3,
            minOf(maxHeapBytes / 2, maxHeapBytes - HEAP_RESERVE_BYTES),
        )
        val ramShare = if (totalRamBytes > 0) totalRamBytes / 10 else Long.MAX_VALUE
        return minOf(share, ramShare, MAX_BYTES)
            // Media3's small minimum on purpose. A larger floor fills the heap
            // of a 128 MB device before the ceiling can ever stop it.
            .coerceAtLeast(DefaultLoadControl.DEFAULT_MIN_BUFFER_SIZE.toLong())
            .toInt()
    }
}
