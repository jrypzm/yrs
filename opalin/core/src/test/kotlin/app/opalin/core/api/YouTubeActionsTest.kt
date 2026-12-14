package app.opalin.core.api

import app.opalin.core.FakeHttp
import app.opalin.core.innertube.Innertube
import app.opalin.core.innertube.MemoryVisitorStore
import app.opalin.core.innertube.SignedOut
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertFalse
import org.junit.Test
import java.io.IOException
import java.net.UnknownHostException

/** Account actions are tapped from the UI with no handler: they must report failure, never throw. */
class YouTubeActionsTest {
    private fun yt(http: FakeHttp, token: suspend (Boolean) -> String? = { "TOKEN" }) =
        YouTube(Innertube(http, { token(it) }, MemoryVisitorStore()), signedIn = { true })

    @Test fun likeOnDeadNetworkReturnsFalse() = runTest {
        val http = FakeHttp { throw UnknownHostException("www.youtube.com") }
        assertFalse(yt(http).like("dQw4w9WgXcQ"))
    }

    @Test fun subscribeWhenSessionExpiredReturnsFalse() = runTest {
        val http = FakeHttp { throw IOException("unused") }
        assertFalse(yt(http) { throw SignedOut() }.subscribe("UC123"))
    }
}
