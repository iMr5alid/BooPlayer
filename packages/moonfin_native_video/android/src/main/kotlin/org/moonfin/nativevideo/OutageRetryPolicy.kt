package org.moonfin.nativevideo

import android.net.Uri
import android.os.SystemClock
import androidx.media3.common.C
import androidx.media3.common.ParserException
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.HttpDataSource
import androidx.media3.exoplayer.upstream.DefaultLoadErrorHandlingPolicy
import androidx.media3.exoplayer.upstream.LoadErrorHandlingPolicy.LoadErrorInfo
import java.io.EOFException
import java.net.ConnectException
import java.net.ProtocolException
import java.net.SocketException
import java.net.SocketTimeoutException
import java.net.UnknownHostException
import java.security.GeneralSecurityException
import java.util.concurrent.ConcurrentHashMap
import javax.net.ssl.SSLException
import javax.net.ssl.SSLHandshakeException
import javax.net.ssl.SSLKeyException
import javax.net.ssl.SSLPeerUnverifiedException

/**
 * Keeps a film loading through a connection that drops for a while.
 *
 * Media3 gives up after three tries, a few seconds in all, and the film stops
 * with an error on a Wi-Fi handover or a server restart. Once a film has been
 * playing, this keeps trying from the byte it had reached for [WINDOW_MS]. A
 * film that never started keeps the default tries, so a server that is down
 * still says so quickly, and so does anything [isFilm] turns down. The film
 * waits for its subtitle files, so those must not hold it up.
 *
 * After Silo's MediaLoadRetryPolicy.kt
 * (https://github.com/Silo-Server/silo-android, AGPL-3.0-or-later).
 */
@UnstableApi
internal class OutageRetryPolicy(
    private val isFilm: (Uri) -> Boolean = { true },
    private val nowMs: () -> Long = SystemClock::elapsedRealtime,
) : DefaultLoadErrorHandlingPolicy() {
    private val outageStarts = ConcurrentHashMap<Long, Long>()

    @Volatile
    private var filmHasLoaded = false

    override fun getRetryDelayMsFor(loadErrorInfo: LoadErrorInfo): Long {
        val event = loadErrorInfo.loadEventInfo
        val film = isFilm(event.dataSpec.uri)
        if (film && event.bytesLoaded > 0) filmHasLoaded = true
        if (!film || !filmHasLoaded || !isOutage(loadErrorInfo.exception)) {
            // The count Media3 stops at by default, see getMinimumLoadableRetryCount.
            val triesLeft = loadErrorInfo.errorCount <= DEFAULT_MIN_LOADABLE_RETRY_COUNT
            return if (triesLeft) super.getRetryDelayMsFor(loadErrorInfo) else C.TIME_UNSET
        }
        val now = nowMs()
        // Media3 counts from one again when a load got further since it last failed.
        val startedAt = if (loadErrorInfo.errorCount <= 1) {
            now.also { outageStarts[event.loadTaskId] = it }
        } else {
            outageStarts.getOrPut(event.loadTaskId) { now }
        }
        val delayMs = backoffMs(loadErrorInfo.errorCount)
        return if (now - startedAt + delayMs <= WINDOW_MS) delayMs else C.TIME_UNSET
    }

    // Every kind of failure has its limit above, so Media3 must not stop at its own.
    override fun getMinimumLoadableRetryCount(dataType: Int): Int = Int.MAX_VALUE

    override fun onLoadTaskConcluded(loadTaskId: Long) {
        outageStarts.remove(loadTaskId)
        super.onLoadTaskConcluded(loadTaskId)
    }

    companion object {
        const val WINDOW_MS = 90_000L

        internal fun backoffMs(errorCount: Int): Long = when {
            errorCount <= 1 -> 1_000L
            errorCount == 2 -> 2_000L
            errorCount == 3 -> 4_000L
            else -> 8_000L
        }

        /** Whether waiting can help: the connection or the server went away, not the file or the login. */
        internal fun isOutage(error: Throwable): Boolean {
            val chain = generateSequence(error) { it.cause }.take(12).toList()
            chain.firstNotNullOfOrNull { it as? HttpDataSource.InvalidResponseCodeException }?.let {
                return it.responseCode in OUTAGE_STATUSES
            }
            if (chain.any(::isSecurityFailure) || chain.any { it is ParserException }) return false
            val reading = chain.any {
                it is HttpDataSource.HttpDataSourceException &&
                    it.type == HttpDataSource.HttpDataSourceException.TYPE_READ
            }
            return chain.any {
                it is SocketTimeoutException || it is ConnectException || it is SocketException ||
                    it is UnknownHostException ||
                    (it is ProtocolException && it.message?.contains("unexpected end of stream") == true) ||
                    // A cut TLS connection can show up as a plain SSLException or an early end.
                    (reading && (it is SSLException || it is EOFException))
            }
        }

        private fun isSecurityFailure(error: Throwable): Boolean =
            error is SSLHandshakeException || error is SSLPeerUnverifiedException ||
                error is SSLKeyException || error is GeneralSecurityException

        private val OUTAGE_STATUSES = setOf(500, 502, 503, 504, 530) + (520..527)
    }
}
