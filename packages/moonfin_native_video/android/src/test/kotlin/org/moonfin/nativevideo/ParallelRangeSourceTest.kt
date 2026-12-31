package org.moonfin.nativevideo

import android.net.Uri
import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DataSource
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.DefaultHttpDataSource
import java.io.IOException
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.util.Collections
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicInteger
import kotlin.random.Random
import org.junit.After
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertThrows
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Runs against a real HTTP server, since the server's answers are what the source has to cope with. */
@OptIn(UnstableApi::class)
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28], manifest = Config.NONE)
class ParallelRangeSourceTest {
    private val film = Random(11).nextBytes(1_000_003)
    private val chunk = 64 * 1024
    private lateinit var server: ServerSocket
    private lateinit var serverThreads: ExecutorService
    private lateinit var pieceThreads: ExecutorService

    private val requests: MutableList<String> = Collections.synchronizedList(mutableListOf())
    private val inFlight = AtomicInteger()
    private val mostInFlight = AtomicInteger()

    private var ranges = true
    private var tag: (Long) -> String? = { "\"film\"" }
    private var modified: String? = null
    private var delayMs = 0L
    private var status: (Long) -> Int? = { null }

    @Before
    fun startServer() {
        serverThreads = Executors.newCachedThreadPool()
        pieceThreads = Executors.newCachedThreadPool()
        server = ServerSocket(0, 50, InetAddress.getByName("127.0.0.1"))
        serverThreads.execute {
            while (!server.isClosed) {
                val connection = runCatching { server.accept() }.getOrNull() ?: break
                serverThreads.execute { answer(connection) }
            }
        }
    }

    @After
    fun stopServer() {
        server.close()
        serverThreads.shutdownNow()
        pieceThreads.shutdownNow()
    }

    /** One request to a connection, which is all an HTTP server has to do here. */
    private fun answer(connection: Socket) = connection.use {
        try {
            val lines = connection.getInputStream().bufferedReader()
                .lineSequence().takeWhile { it.isNotEmpty() }.toList()
            val range = lines.firstOrNull { it.startsWith("Range:", ignoreCase = true) }
                ?.substringAfter(':')?.trim()
            requests += range ?: "none"
            mostInFlight.accumulateAndGet(inFlight.incrementAndGet(), ::maxOf)
            try {
                reply(connection, range)
            } finally {
                inFlight.decrementAndGet()
            }
        } catch (_: IOException) {
            // The player hung up.
        } catch (_: InterruptedException) {
            // The test is over.
        }
    }

    private fun reply(connection: Socket, range: String?) {
        val bounds = range?.removePrefix("bytes=")?.split('-')
        val start = bounds?.get(0)?.toLong() ?: 0L
        val out = connection.getOutputStream()
        fun head(status: Int, length: Int, vararg headers: String?) {
            val text = listOfNotNull(
                "HTTP/1.1 $status -", "Content-Length: $length", "Connection: close", *headers,
            )
            out.write(text.joinToString("\r\n", postfix = "\r\n\r\n").toByteArray())
        }
        if (delayMs > 0) Thread.sleep(delayMs)
        status(start)?.let {
            head(it, 0)
            return
        }
        val etag = tag(start)?.let { "ETag: $it" }
        val changed = modified?.let { "Last-Modified: $it" }
        if (!ranges || bounds == null) {
            head(200, film.size, etag, changed)
            out.write(film)
            return
        }
        val end = bounds[1].toLongOrNull()?.coerceAtMost(film.size - 1L) ?: (film.size - 1L)
        val length = (end - start + 1).toInt()
        head(206, length, etag, changed, "Content-Range: bytes $start-$end/${film.size}")
        out.write(film, start.toInt(), length)
        out.flush()
    }

    private val uri: Uri get() = Uri.parse("http://127.0.0.1:${server.localPort}/Videos/1/stream?static=true")

    private fun source(prefetchAfter: Int = 8 * 1024) = ParallelRangeSource(
        DefaultHttpDataSource.Factory().setReadTimeoutMs(5_000),
        executor = pieceThreads,
        chunkBytes = chunk,
        prefetchAfterBytes = prefetchAfter,
    )

    private fun spec(position: Long = 0, length: Long = C.LENGTH_UNSET.toLong()) =
        DataSpec.Builder().setUri(uri).setPosition(position).setLength(length).build()

    private fun DataSource.readToEnd(): ByteArray {
        val out = java.io.ByteArrayOutputStream()
        val buffer = ByteArray(10_000)
        while (true) {
            val count = read(buffer, 0, buffer.size)
            if (count == C.RESULT_END_OF_INPUT) return out.toByteArray()
            out.write(buffer, 0, count)
        }
    }

    private fun DataSource.readExactly(count: Int): ByteArray {
        val out = ByteArray(count)
        var at = 0
        while (at < count) at += read(out, at, count - at).also { check(it > 0) }
        return out
    }

    @Test
    fun handsOverTheWholeFilmInOrder() {
        val reader = source().createDataSource()
        assertEquals(film.size.toLong(), reader.open(spec()))
        assertArrayEquals(film, reader.readToEnd())
        reader.close()
        assertEquals("bytes=0-${chunk - 1}", requests.first())
        assertEquals((film.size + chunk - 1) / chunk, requests.size)
    }

    @Test
    fun readsSeveralPiecesAtOnce() {
        delayMs = 40
        val reader = source().createDataSource()
        reader.open(spec())
        assertArrayEquals(film, reader.readToEnd())
        reader.close()
        assertEquals(4, mostInFlight.get())
    }

    @Test
    fun startsFromTheMiddleAndKeepsToTheLengthAskedFor() {
        val reader = source().createDataSource()
        assertEquals(film.size - 123_456L, reader.open(spec(123_456)))
        assertArrayEquals(film.copyOfRange(123_456, film.size), reader.readToEnd())
        reader.close()

        assertEquals(300_000L, reader.open(spec(5_000, 300_000)))
        assertArrayEquals(film.copyOfRange(5_000, 305_000), reader.readToEnd())
        reader.close()
    }

    @Test
    fun aShortReadIsOnePlainRequest() {
        val reader = source().createDataSource()
        reader.open(spec(100, 2_000))
        assertArrayEquals(film.copyOfRange(100, 2_100), reader.readToEnd())
        reader.close()
        assertEquals(listOf("bytes=100-2099"), requests)
    }

    @Test
    fun readingOnlyTheHeaderAsksForNothingElse() {
        val reader = source(prefetchAfter = 32 * 1024).createDataSource()
        reader.open(spec())
        reader.readExactly(16 * 1024)
        reader.close()
        Thread.sleep(50)
        assertEquals(1, requests.size)
    }

    @Test
    fun worksWithoutAnyValidators() {
        tag = { null }
        val source = source()
        val reader = source.createDataSource()
        reader.open(spec())
        assertArrayEquals(film, reader.readToEnd())
        reader.close()
        assertTrue(requests.size > 2)
        assertFalse(source.gaveUp)
    }

    @Test
    fun aFileReplacedMidwayIsAnErrorRatherThanAMix() {
        tag = { start -> if (start < 3 * chunk) "\"old\"" else "\"new\"" }
        val reader = source().createDataSource()
        reader.open(spec())
        assertThrows(IOException::class.java) { reader.readToEnd() }
        reader.close()
    }

    @Test
    fun aRefusedPieceFallsBackToOnePlainRequestWithoutLosingAByte() {
        // Too many connections for this server: it only takes the open ended request.
        var refused = 0
        status = { start ->
            if (start == 2L * chunk && refused++ == 0) 503 else null
        }
        val reader = source().createDataSource()
        reader.open(spec())
        assertArrayEquals(film, reader.readToEnd())
        reader.close()
        assertTrue(requests.contains("bytes=${2 * chunk}-"))
    }

    @Test
    fun givesUpOnPiecesAfterRepeatedTrouble() {
        val source = source()
        repeat(2) {
            var refused = 0
            status = { start -> if (start == 2L * chunk && refused++ == 0) 503 else null }
            val reader = source.createDataSource()
            reader.open(spec())
            assertArrayEquals(film, reader.readToEnd())
            reader.close()
        }
        assertTrue(source.gaveUp)
        requests.clear()
        val reader = source.createDataSource()
        reader.open(spec())
        assertArrayEquals(film, reader.readToEnd())
        reader.close()
        assertEquals(1, requests.size)
    }

    @Test
    fun aServerWithoutRangesStillPlays() {
        ranges = false
        val source = source()
        val reader = source.createDataSource()
        assertEquals(film.size.toLong(), reader.open(spec()))
        assertArrayEquals(film, reader.readToEnd())
        reader.close()
        assertTrue(source.gaveUp)
    }

    @Test
    fun closingMidwayStopsAndTheSourceOpensAgain() {
        delayMs = 20
        val source = source()
        val reader = source.createDataSource()
        reader.open(spec())
        reader.readExactly(5 * chunk + 17)
        reader.close()
        reader.open(spec(700_000))
        assertArrayEquals(film.copyOfRange(700_000, film.size), reader.readToEnd())
        reader.close()
        assertFalse(source.gaveUp)
    }

    @Test
    fun aSkipInterruptsAReadThatIsWaiting() {
        val reader = source().createDataSource()
        reader.open(spec())
        delayMs = 3_000
        reader.readExactly(chunk)
        val outcome = arrayOfNulls<Throwable>(1)
        val loader = Thread {
            outcome[0] = runCatching { reader.read(ByteArray(10), 0, 10) }.exceptionOrNull()
        }
        loader.start()
        Thread.sleep(100)
        loader.interrupt()
        loader.join(1_000)
        assertFalse(loader.isAlive)
        assertTrue(outcome[0] is java.io.InterruptedIOException)
        reader.close()
    }

    @Test
    fun onlyServersOutOnTheInternetAreRemote() {
        for (host in listOf("emby.example.com", "8.8.8.8", "[2001:db8::1]", "172.32.0.1")) {
            assertTrue(host, ParallelRangeSource.isRemoteHost(host))
        }
        for (host in listOf(
            null, "nas", "nas.local", "localhost", "127.0.0.1", "10.0.0.4", "172.20.1.1",
            "192.168.1.10", "169.254.3.3", "[fe80::1]", "[fd00::5]", "[::1]",
        )) {
            assertFalse("$host", ParallelRangeSource.isRemoteHost(host))
        }
    }
}
