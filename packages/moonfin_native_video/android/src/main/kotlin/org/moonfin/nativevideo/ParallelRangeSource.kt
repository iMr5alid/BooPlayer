package org.moonfin.nativevideo

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.HttpDataSource
import androidx.media3.datasource.TransferListener
import java.io.EOFException
import java.io.IOException
import java.io.InterruptedIOException
import java.util.ArrayDeque
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executor
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger

/**
 * Reads a direct-played film over several connections at once, for the whole
 * film rather than only its first seconds (see [StartupPrefetch] for those).
 *
 * One connection to a far server is held to roughly its window divided by the
 * round trip, which a high bitrate remux outruns however fast the line is. The
 * first piece streams straight through, and once the player has read enough to
 * show it is staying, the pieces after it are fetched side by side and handed
 * over in order. The player sees one ordinary response.
 *
 * The approach and its numbers come from Silo's ParallelRange.kt
 * (https://github.com/Silo-Server/silo-android, AGPL-3.0-or-later). This is a
 * rewrite on Media3's own [DataSource], so every piece keeps the headers, TLS
 * policy and client certificate of [upstream]. Unlike Silo's it does not insist
 * on a strong ETag, which Emby doesn't always send: whatever validators the
 * first response has must match on every other piece, and the size always must.
 *
 * Any trouble falls back to one plain request from the current position, and a
 * source that keeps having trouble stops trying.
 */
@UnstableApi
internal class ParallelRangeSource(
    private val upstream: DataSource.Factory,
    private val executor: Executor = sharedExecutor,
    private val chunkBytes: Int = CHUNK_BYTES,
    private val prefetchAfterBytes: Int = PREFETCH_AFTER_BYTES,
    private val connections: Int = CONNECTIONS,
) : DataSource.Factory {
    private val failures = AtomicInteger()

    /** Whether this source has given up on pieces and reads as it would without them. */
    internal val gaveUp: Boolean get() = failures.get() >= MAX_FAILURES

    override fun createDataSource(): DataSource = Reader()

    /** What has to stay the same across pieces for them to be one file. */
    private data class Entity(val size: Long, val tag: String?, val modified: String?) {
        fun matches(other: Entity): Boolean = size == other.size &&
            (tag == null || other.tag == null || tag == other.tag) &&
            (modified == null || other.modified == null || modified == other.modified)
    }

    private class EntityChangedException : IOException("The file changed while it was being read")

    private inner class Reader : DataSource {
        private val listeners = mutableListOf<TransferListener>()
        private var spec: DataSpec? = null

        /** A plain request, when pieces aren't used or have failed. */
        private var direct: DataSource? = null

        /** The first piece, read as it arrives. */
        private var first: DataSource? = null
        private var headers: Map<String, List<String>> = emptyMap()
        private var resolvedUri: Uri? = null
        private var entity: Entity? = null

        private val queue = ArrayDeque<Piece>()
        private val spare = ArrayDeque<ByteArray>()
        private var current: Piece? = null
        private var currentAt = 0

        private var start = 0L
        private var position = 0L
        private var firstEnd = 0L
        private var next = 0L
        private var end = 0L

        override fun addTransferListener(transferListener: TransferListener) {
            listeners += transferListener
        }

        private fun newSource(): DataSource =
            upstream.createDataSource().also { source -> listeners.forEach(source::addTransferListener) }

        override fun open(dataSpec: DataSpec): Long {
            spec = dataSpec
            start = dataSpec.position
            position = start
            val unbounded = dataSpec.length == C.LENGTH_UNSET.toLong()
            if (gaveUp || dataSpec.httpMethod != DataSpec.HTTP_METHOD_GET ||
                start > Long.MAX_VALUE - chunkBytes || (!unbounded && dataSpec.length <= chunkBytes)
            ) {
                return openDirect(dataSpec)
            }

            val source = newSource()
            try {
                source.open(dataSpec.subrange(0, chunkBytes.toLong()))
            } catch (e: HttpDataSource.InvalidResponseCodeException) {
                closeQuietly(source)
                // The server won't answer a closed range. An open one may still do.
                if (e.responseCode != 400 && e.responseCode != 416 && e.responseCode != 501) throw e
                return openDirect(dataSpec)
            } catch (e: IOException) {
                closeQuietly(source)
                throw e
            }
            val found = entityOf(source, start)
            if (found == null) {
                // A server that ignores ranges will ignore the next one too.
                closeQuietly(source)
                failures.set(MAX_FAILURES)
                return openDirect(dataSpec)
            }
            entity = found
            headers = source.responseHeaders
            resolvedUri = source.uri
            first = source
            end = if (unbounded) found.size else minOf(found.size, start + dataSpec.length)
            firstEnd = minOf(end, start + chunkBytes)
            next = firstEnd
            return end - start
        }

        private fun openDirect(dataSpec: DataSpec): Long {
            val source = newSource()
            // Set first, so close() reaches it when open() fails halfway.
            direct = source
            return source.open(dataSpec)
        }

        override fun read(buffer: ByteArray, offset: Int, length: Int): Int {
            if (length == 0) return 0
            direct?.let { return it.read(buffer, offset, length) }
            if (position >= end) return C.RESULT_END_OF_INPUT
            if (position < firstEnd) return readFirst(buffer, offset, length)
            return readPiece(buffer, offset, length)
        }

        private fun readFirst(buffer: ByteArray, offset: Int, length: Int): Int {
            // An extractor that only wants the header, or is about to seek to
            // the index, shouldn't set off a wave of requests.
            if (queue.isEmpty() && next < end && position - start >= prefetchAfterBytes) {
                fill(connections - 1)
            }
            val wanted = minOf(length.toLong(), firstEnd - position).toInt()
            val read = checkNotNull(first).read(buffer, offset, wanted)
            if (read == C.RESULT_END_OF_INPUT) throw EOFException()
            position += read
            return read
        }

        private fun readPiece(buffer: ByteArray, offset: Int, length: Int): Int {
            first?.let(::closeQuietly)
            first = null
            var piece = current
            if (piece == null || currentAt == piece.size) {
                piece?.let { spare.addLast(it.data) }
                current = null
                fill(connections)
                val head = queue.first()
                try {
                    head.await()
                } catch (e: InterruptedIOException) {
                    cancelAhead()
                    throw e
                } catch (e: EntityChangedException) {
                    cancelAhead()
                    throw e
                } catch (_: IOException) {
                    return readDirectInstead(buffer, offset, length)
                }
                queue.removeFirst()
                current = head
                currentAt = 0
                piece = head
                fill(connections)
            }
            val read = minOf(length, piece.size - currentAt)
            System.arraycopy(piece.data, currentAt, buffer, offset, read)
            currentAt += read
            position += read
            return read
        }

        /** Carries on from here with one plain request, as if there had been no pieces. */
        private fun readDirectInstead(buffer: ByteArray, offset: Int, length: Int): Int {
            cancelAhead()
            failures.incrementAndGet()
            val opened = checkNotNull(spec)
            val done = position - start
            openDirect(
                if (opened.length == C.LENGTH_UNSET.toLong()) opened.subrange(done) else opened.subrange(done, end - position),
            )
            return checkNotNull(direct).read(buffer, offset, length)
        }

        private fun fill(limit: Int) {
            while (queue.size < limit && next < end) {
                val size = minOf(chunkBytes.toLong(), end - next).toInt()
                val piece = Piece(next, size, spare.pollFirst()?.takeIf { it.size >= size } ?: ByteArray(size))
                queue.addLast(piece)
                next += size
                executor.execute(piece)
            }
        }

        private fun cancelAhead() {
            while (queue.isNotEmpty()) queue.removeFirst().cancelled = true
        }

        override fun getUri(): Uri? = direct?.uri ?: resolvedUri ?: spec?.uri

        override fun getResponseHeaders(): Map<String, List<String>> =
            direct?.takeIf { entity == null }?.responseHeaders ?: headers

        override fun close() {
            cancelAhead()
            spare.clear()
            current = null
            first?.let(::closeQuietly)
            first = null
            spec = null
            entity = null
            headers = emptyMap()
            resolvedUri = null
            val plain = direct
            direct = null
            plain?.close()
        }

        private inner class Piece(private val offset: Long, val size: Int, val data: ByteArray) : Runnable {
            // Held here because close() clears the reader's own copies.
            private val request = checkNotNull(spec).subrange(offset - start, size.toLong())
            private val expected = checkNotNull(entity)
            private val done = CountDownLatch(1)
            private var failure: IOException? = null

            /** Its buffer isn't reused once set, as a read may still be writing to it. */
            @Volatile
            var cancelled = false

            override fun run() {
                var source: DataSource? = null
                try {
                    if (cancelled) throw InterruptedIOException()
                    source = newSource()
                    source.open(request)
                    val found = entityOf(source, offset) ?: throw IOException("Invalid range response")
                    if (!expected.matches(found)) throw EntityChangedException()
                    var read = 0
                    while (read < size) {
                        if (cancelled) throw InterruptedIOException()
                        val count = source.read(data, read, size - read)
                        if (count == C.RESULT_END_OF_INPUT) throw EOFException()
                        read += count
                    }
                } catch (e: IOException) {
                    failure = e
                } catch (e: RuntimeException) {
                    failure = IOException(e)
                } finally {
                    source?.let(::closeQuietly)
                    done.countDown()
                }
            }

            fun await() {
                try {
                    done.await()
                } catch (_: InterruptedException) {
                    Thread.currentThread().interrupt()
                    throw InterruptedIOException()
                }
                // An interrupted request of its own is trouble, not the player leaving.
                failure?.let { throw if (it is InterruptedIOException) IOException(it) else it }
            }
        }
    }

    companion object {
        private const val CONNECTIONS = 4
        private const val CHUNK_BYTES = 4 * 1024 * 1024
        private const val PREFETCH_AFTER_BYTES = 512 * 1024
        private const val MAX_FAILURES = 2

        /** The most memory the pieces of one film hold: those in flight and the one being read. */
        const val MEMORY_BYTES = (CONNECTIONS + 1) * CHUNK_BYTES

        /**
         * Threads are made as pieces need them. A piece given up on in a skip can
         * sit out its read timeout, and must not hold up those of the new place.
         */
        private val sharedExecutor: Executor by lazy {
            Executors.newCachedThreadPool { Thread(it, "ParallelRange").apply { isDaemon = true } }
        }

        private val contentRange = Regex("bytes ([0-9]+)-([0-9]+)/([0-9]+)")

        private fun entityOf(source: DataSource, position: Long): Entity? {
            val headers = source.responseHeaders
            val range = headers.first("Content-Range")?.let(contentRange::matchEntire) ?: return null
            val size = range.groupValues[3].toLongOrNull() ?: return null
            if (range.groupValues[1].toLongOrNull() != position || size <= position) return null
            val encoding = headers.first("Content-Encoding")
            if (encoding != null && !encoding.equals("identity", ignoreCase = true)) return null
            return Entity(size, headers.first("ETag"), headers.first("Last-Modified"))
        }

        // The status line comes under a null key from HttpURLConnection.
        private fun Map<String, List<String>>.first(name: String): String? =
            entries.firstOrNull { (key: String?, _) -> key.equals(name, ignoreCase = true) }?.value?.firstOrNull()

        private fun closeQuietly(source: DataSource) {
            try {
                source.close()
            } catch (_: IOException) {
                // Nothing left to read from it.
            }
        }

        /**
         * Whether [host] is out on the internet. At home one connection already
         * fills the link, and pieces would only add requests.
         */
        fun isRemoteHost(host: String?): Boolean {
            val name = host?.trim('[', ']')?.trimEnd('.')?.lowercase() ?: return false
            if (':' in name) {
                val prefix = name.substringBefore(':').toIntOrNull(16) ?: return false
                return prefix !in 0xfc00..0xfdff && prefix !in 0xfe80..0xfebf
            }
            return '.' in name && !name.endsWith(".local") && !name.endsWith(".localhost") &&
                !name.startsWith("127.") && !name.startsWith("169.254.") && !isPrivateIPv4(name)
        }

        private fun isPrivateIPv4(name: String): Boolean {
            val octets = name.split('.').map { it.toIntOrNull() ?: return false }
            if (octets.size != 4) return false
            return octets[0] == 10 || (octets[0] == 172 && octets[1] in 16..31) ||
                (octets[0] == 192 && octets[1] == 168)
        }
    }
}
