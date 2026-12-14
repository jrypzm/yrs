package app.opalin.data

import app.opalin.core.auth.Tokens
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class TokensCodecTest {
    @Test fun roundTrip() {
        val t = Tokens("access.with=chars", "refresh/1", 1_700_000_000_000)
        assertEquals(t, TokensCodec.decode(TokensCodec.encode(t)))
    }

    @Test fun garbageDecodesToNull() {
        assertNull(TokensCodec.decode("not json"))
        assertNull(TokensCodec.decode("{\"a\":1}"))
    }
}
