package app.opalin.core.auth

import app.opalin.core.FakeHttp
import app.opalin.core.net.HttpResponse
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.IOException
import org.junit.Assert.assertNotNull
import org.junit.Assert.fail

class DeviceAuthTest {
    private class MemStore(var t: Tokens? = null) : TokenStore {
        override fun load() = t
        override fun save(t: Tokens?) { this.t = t }
    }

    private val tvHtml = """<html><script id="base-js" src="/s/_/kabuki/base.js" nonce="x"></script></html>"""
    private val baseJs = """var a={clientId:"123-abc.apps.googleusercontent.com",Li:"SECRET1"},b={clientId:"999.apps",Li:"OTHER"};"""

    private fun http(vararg tokenAnswers: HttpResponse): FakeHttp {
        val token = ArrayDeque(tokenAnswers.toList())
        return FakeHttp { r ->
            when {
                r.url == "https://www.youtube.com/tv" -> HttpResponse(200, tvHtml)
                r.url.endsWith("/s/_/kabuki/base.js") -> HttpResponse(200, baseJs)
                r.url.endsWith("/o/oauth2/device/code") -> HttpResponse(200,
                    """{"device_code":"DEV","user_code":"ABC-DEF-GHI","expires_in":1800,"interval":5,"verification_url":"https://www.google.com/device"}""")
                r.url.endsWith("/o/oauth2/token") -> token.removeFirst()
                else -> HttpResponse(404, "")
            }
        }
    }

    private val ok = HttpResponse(200, """{"access_token":"AT","refresh_token":"RT","expires_in":3600,"token_type":"Bearer"}""")

    @Test fun scrapesCredentialsFromTvJs() = runTest {
        val auth = DeviceAuth(http(), MemStore(), clock = { 0 }, sleep = {})
        assertEquals("123-abc.apps.googleusercontent.com" to "SECRET1", auth.loadClientCredentials())
    }

    @Test fun startParsesUserCode() = runTest {
        val h = http()
        val code = DeviceAuth(h, MemStore(), clock = { 0 }, sleep = {}).start()
        assertEquals("ABC-DEF-GHI", code.userCode)
        assertEquals("https://www.google.com/device", code.verificationUrl)
        assertEquals(5, code.intervalSec)
        val body = h.requests.last().body!!
        assertTrue(body.contains("client_id=123-abc.apps.googleusercontent.com"))
        assertTrue(body.contains("scope=http%3A%2F%2Fgdata.youtube.com"))
    }

    @Test fun pollHandlesPendingThenSuccess() = runTest {
        val store = MemStore()
        val slept = mutableListOf<Long>()
        val h = http(HttpResponse(428, """{"error":"authorization_pending"}"""), ok)
        val auth = DeviceAuth(h, store, clock = { 1_000 }, sleep = { slept += it })
        val t = auth.poll(auth.start())
        assertEquals("AT", t.access)
        assertEquals("RT", t.refresh)
        assertEquals(1_000 + 3_600_000L, t.expiresAtMs)
        assertEquals(t, store.t)
        assertEquals(listOf(5_000L, 5_000L), slept)
        assertTrue(h.requests.last().body!!.contains("grant_type=http%3A%2F%2Foauth.net%2Fgrant_type%2Fdevice%2F1.0"))
    }

    @Test fun slowDownAddsFiveSeconds() = runTest {
        val slept = mutableListOf<Long>()
        val auth = DeviceAuth(http(HttpResponse(400, """{"error":"slow_down"}"""), ok), MemStore(), clock = { 0 }, sleep = { slept += it })
        auth.poll(auth.start())
        assertEquals(listOf(5_000L, 10_000L), slept)
    }

    @Test(expected = AuthDenied::class)
    fun deniedThrows() = runTest {
        val auth = DeviceAuth(http(HttpResponse(400, """{"error":"access_denied"}""")), MemStore(), clock = { 0 }, sleep = {})
        auth.poll(auth.start())
    }

    @Test fun refreshUsesRefreshToken() = runTest {
        val store = MemStore(Tokens("OLD", "RT", expiresAtMs = 10))
        val h = http(HttpResponse(200, """{"access_token":"NEW","expires_in":3600}"""))
        val auth = DeviceAuth(h, store, clock = { 100 }, sleep = {})
        assertEquals("NEW", auth.bearer(false))
        assertTrue(h.requests.last().body!!.contains("grant_type=refresh_token"))
        assertTrue(h.requests.last().body!!.contains("refresh_token=RT"))
        assertEquals("RT", store.t!!.refresh) // kept when the response has none
    }

    @Test fun validTokenIsReusedWithoutNetwork() = runTest {
        val h = http()
        val auth = DeviceAuth(h, MemStore(Tokens("AT", "RT", expiresAtMs = 10_000_000)), clock = { 0 }, sleep = {})
        assertEquals("AT", auth.bearer(false))
        assertTrue(h.requests.isEmpty())
    }

    @Test fun refreshFailureClearsTokens() = runTest {
        val store = MemStore(Tokens("OLD", "RT", expiresAtMs = 10))
        val auth = DeviceAuth(http(HttpResponse(400, """{"error":"invalid_grant"}""")), store, clock = { 100 }, sleep = {})
        assertNull(auth.bearer(true))
        assertNull(store.t)
    }

    @Test fun signedOutReturnsNull() = runTest {
        assertNull(DeviceAuth(http(), MemStore(), clock = { 0 }, sleep = {}).bearer(false))
    }

    @Test fun rejectedRefreshNotifiesSignedOutOnce() = runTest {
        val store = MemStore(Tokens("OLD", "RT", expiresAtMs = 10))
        val auth = DeviceAuth(http(HttpResponse(400, """{"error":"invalid_grant"}""")), store, clock = { 100 }, sleep = {})
        var events = 0
        auth.onSignedOut = { events++ }
        assertNull(auth.bearer(true))
        assertEquals(1, events)
    }

    @Test fun credentialFetchFailureIsNetworkErrorAndKeepsTokens() = runTest {
        val store = MemStore(Tokens("OLD", "RT", expiresAtMs = 10))
        val h = app.opalin.core.FakeHttp { throw IOException("no route") }
        val auth = DeviceAuth(h, store, clock = { 100 }, sleep = {})
        try { auth.bearer(false); fail("expected IOException, not an anonymous request") } catch (_: IOException) {}
        assertNotNull(store.t)
    }

    @Test fun rateLimitedRefreshKeepsTokens() = runTest {
        val store = MemStore(Tokens("OLD", "RT", expiresAtMs = 10))
        val auth = DeviceAuth(http(HttpResponse(429, """{"error":"rate_limit_exceeded"}""")), store, clock = { 100 }, sleep = {})
        var events = 0
        auth.onSignedOut = { events++ }
        try { auth.bearer(true); fail("expected IOException") } catch (_: IOException) {}
        assertNotNull(store.t)
        assertEquals(0, events)
    }

    @Test fun serverErrorOnRefreshIsNotAnAnonymousToken() = runTest {
        val store = MemStore(Tokens("OLD", "RT", expiresAtMs = 10))
        val auth = DeviceAuth(http(HttpResponse(503, "")), store, clock = { 100 }, sleep = {})
        try { auth.bearer(false); fail("expected IOException") } catch (_: IOException) {}
        assertNotNull(store.t)
    }
}
