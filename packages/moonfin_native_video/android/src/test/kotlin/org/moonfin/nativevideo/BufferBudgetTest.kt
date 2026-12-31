package org.moonfin.nativevideo

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class BufferBudgetTest {
    private val mb = 1024L * 1024
    private val gb = 1024 * mb

    private fun budgetMb(heapMb: Long, ram: Long = 8 * gb) = BufferBudget.bytes(heapMb * mb, ram) / mb

    @Test
    fun `a phone with a large heap holds the most`() {
        assertEquals(192, budgetMb(512))
        assertEquals(192, budgetMb(1024))
    }

    @Test
    fun `a smaller heap keeps room for the rest of the app`() {
        assertEquals(112, budgetMb(256))
        assertEquals(64, budgetMb(192))
        for (heap in longArrayOf(256, 384, 512)) {
            assertTrue(heap - budgetMb(heap) >= BufferBudget.HEAP_RESERVE_BYTES / mb)
        }
    }

    @Test
    fun `little memory in the device means a small buffer`() {
        assertEquals(102, budgetMb(512, ram = gb))
        assertEquals(192, budgetMb(512, ram = 0))
    }

    @Test
    fun `loading never rests as long as a proxy waits`() {
        assertTrue(BufferBudget.MAX_IDLE_MS * 2 < 60_000)
    }
}
