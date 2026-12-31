package org.moonfin.nativevideo

import android.net.Uri
import androidx.media3.common.C
import androidx.media3.common.ParserException
import androidx.media3.common.PlaybackException
import androidx.media3.datasource.DataSpec
import androidx.media3.datasource.HttpDataSource
import androidx.media3.exoplayer.source.LoadEventInfo
import androidx.media3.exoplayer.source.MediaLoadData
import androidx.media3.exoplayer.upstream.LoadErrorHandlingPolicy.LoadErrorInfo
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.IOException
import java.net.SocketTimeoutException
import java.net.UnknownHostException
import javax.net.ssl.SSLException
import javax.net.ssl.SSLHandshakeException

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28], manifest = Config.NONE)
class OutageRetryPolicyTest {
    private val film = Uri.parse("https://emby.test/Videos/1/stream.mkv")
    private var now = 0L
    private val policy = OutageRetryPolicy(isFilm = { it == film }, nowMs = { now })

    private fun http(cause: IOException, type: Int = HttpDataSource.HttpDataSourceException.TYPE_READ) =
        HttpDataSource.HttpDataSourceException(
            cause, DataSpec(film), PlaybackException.ERROR_CODE_IO_NETWORK_CONNECTION_FAILED, type,
        )

    private fun status(code: Int) = HttpDataSource.InvalidResponseCodeException(
        code, null, null, emptyMap(), DataSpec(film), ByteArray(0),
    )

    private fun failed(
        count: Int,
        error: IOException = http(SocketTimeoutException()),
        uri: Uri = film,
        bytesLoaded: Long = 4_000_000L,
    ) = LoadErrorInfo(
        LoadEventInfo(1L, DataSpec(uri), uri, emptyMap(), 0L, 0L, bytesLoaded),
        MediaLoadData(C.DATA_TYPE_MEDIA),
        error,
        count,
    )

    /** Fails again and again, waiting as told, and returns how long the policy kept going. */
    private fun outage(error: IOException = http(UnknownHostException()), bytesLoaded: Long = 4_000_000L): Long {
        val start = now
        var count = 1
        while (true) {
            val delay = policy.getRetryDelayMsFor(failed(count++, error, bytesLoaded = bytesLoaded))
            if (delay == C.TIME_UNSET) return now - start
            now += delay
            check(count < 1_000) { "never gave up" }
        }
    }

    @Test
    fun `a film that was playing survives an outage of over a minute`() {
        val lasted = outage()
        assertTrue("$lasted", lasted in 80_000L..OutageRetryPolicy.WINDOW_MS)
    }

    @Test
    fun `time spent inside a hanging connection counts too`() {
        assertNotEquals(C.TIME_UNSET, policy.getRetryDelayMsFor(failed(1)))
        now += OutageRetryPolicy.WINDOW_MS
        assertEquals(C.TIME_UNSET, policy.getRetryDelayMsFor(failed(2)))
    }

    @Test
    fun `an outage after a recovery gets the whole time again`() {
        outage()
        now += 600_000L
        assertTrue(outage() >= 80_000L)
    }

    @Test
    fun `a seek during an outage keeps trying although it has read nothing`() {
        policy.getRetryDelayMsFor(failed(1))
        assertTrue(outage(bytesLoaded = 0L) >= 80_000L)
    }

    @Test
    fun `a film that never started gives up quickly`() {
        assertTrue(outage(bytesLoaded = 0L) < 10_000L)
    }

    @Test
    fun `a missing file or a refused login gives up quickly`() {
        policy.getRetryDelayMsFor(failed(1))
        for (code in listOf(401, 403, 404)) assertTrue("$code", outage(status(code)) < 10_000L)
    }

    @Test
    fun `a subtitle file never holds the film up`() {
        policy.getRetryDelayMsFor(failed(1))
        val subtitle = Uri.parse("https://emby.test/Videos/1/Subtitles/2/Stream.srt")
        val delays = (1..4).map { policy.getRetryDelayMsFor(failed(it, uri = subtitle)) }
        assertEquals(C.TIME_UNSET, delays.last())
        assertTrue(delays.dropLast(1).sum() < 10_000L)
    }

    @Test
    fun `a damaged file fails at once`() {
        policy.getRetryDelayMsFor(failed(1))
        val damaged = ParserException.createForMalformedContainer("bad", null)
        assertEquals(C.TIME_UNSET, policy.getRetryDelayMsFor(failed(1, damaged)))
    }

    @Test
    fun `tells a lost connection from a refused one`() {
        val open = HttpDataSource.HttpDataSourceException.TYPE_OPEN
        assertTrue(OutageRetryPolicy.isOutage(status(503)))
        assertTrue(OutageRetryPolicy.isOutage(http(SSLException("read error"))))
        assertFalse(OutageRetryPolicy.isOutage(http(SSLException("bad record"), open)))
        assertFalse(OutageRetryPolicy.isOutage(http(SSLHandshakeException("untrusted"))))
        assertFalse(OutageRetryPolicy.isOutage(IOException("disk")))
    }
}
