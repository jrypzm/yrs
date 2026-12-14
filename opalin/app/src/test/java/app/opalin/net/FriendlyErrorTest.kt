package app.opalin.net

import app.opalin.core.innertube.SignedOut
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.IOException
import java.net.SocketTimeoutException
import java.net.UnknownHostException

class FriendlyErrorTest {
    @Test fun dnsFailureExplainsWhatToCheck() {
        val m = friendlyError(UnknownHostException("Unable to resolve host \"www.youtube.com\": No address associated with hostname"))
        assertTrue(m, m.startsWith("Can't reach YouTube."))
        assertTrue(m, m.contains("allowed to use Wi-Fi and mobile data"))
    }

    @Test fun timeoutSaysSlowConnection() {
        assertEquals("YouTube took too long to answer. Check your connection and try again.", friendlyError(SocketTimeoutException("timeout")))
    }

    @Test fun signedOutSaysSignInAgain() {
        assertEquals("Your YouTube sign-in ended. Sign in again.", friendlyError(SignedOut()))
    }

    @Test fun otherErrorsKeepTheirMessage() {
        assertEquals("Innertube browse failed: HTTP 500", friendlyError(IOException("Innertube browse failed: HTTP 500")))
        assertEquals("Something went wrong. Try again.", friendlyError(IllegalStateException()))
    }
}
