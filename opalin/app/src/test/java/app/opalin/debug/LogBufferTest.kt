package app.opalin.debug

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class LogBufferTest {
    @Test fun keepsLastN() {
        val b = LogBuffer(capacity = 3, clock = { 0L })
        (1..5).forEach { b.log("line $it") }
        val lines = b.dump().lines().filter { it.isNotBlank() }
        assertEquals(3, lines.size)
        assertTrue(lines.first().endsWith("line 3"))
        assertTrue(lines.last().endsWith("line 5"))
    }

    @Test fun redactsTokens() {
        val b = LogBuffer(clock = { 0L })
        b.log("Authorization: Bearer ya29.SECRET-token and access_token=abc123&x=1")
        val out = b.dump()
        assertTrue(!out.contains("SECRET") && !out.contains("abc123"))
    }
}
