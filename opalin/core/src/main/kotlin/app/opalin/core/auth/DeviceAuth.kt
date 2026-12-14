package app.opalin.core.auth

import app.opalin.core.innertube.TokenProvider
import app.opalin.core.net.Http
import kotlinx.coroutines.delay
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.longOrNull
import java.io.IOException
import java.net.URLEncoder
import kotlinx.coroutines.CancellationException
import java.util.UUID

data class DeviceCode(
    val userCode: String,
    val verificationUrl: String,
    val deviceCode: String,
    val intervalSec: Int,
    val expiresInSec: Int,
)

data class Tokens(val access: String, val refresh: String, val expiresAtMs: Long)

interface TokenStore {
    fun load(): Tokens?
    fun save(t: Tokens?)
}

class AuthDenied(message: String) : Exception(message)

/**
 * Sign-in the way Opaline does it: OAuth device flow with YouTube TV's own public client.
 * The client id/secret are read from youtube.com/tv's base script at runtime, never hard-coded.
 */
class DeviceAuth(
    private val http: Http,
    private val store: TokenStore,
    private val clock: () -> Long = System::currentTimeMillis,
    private val sleep: suspend (Long) -> Unit = { delay(it) },
) : TokenProvider {
    private val json = Json { ignoreUnknownKeys = true }
    private val lock = Mutex()
    private var credentials: Pair<String, String>? = null
    private val deviceId = UUID.randomUUID().toString()

    val isSignedIn: Boolean get() = store.load() != null

    suspend fun loadClientCredentials(): Pair<String, String> {
        credentials?.let { return it }
        val tv = http.get(TV_URL, mapOf("User-Agent" to TV_UA)).body
        val src = BASE_JS.find(tv)?.groupValues?.get(1) ?: throw AuthDenied("Could not find the YouTube TV script")
        val js = http.get("https://www.youtube.com$src", mapOf("User-Agent" to TV_UA)).body
        val m = CLIENT.find(js) ?: throw AuthDenied("Could not read YouTube TV sign-in details")
        return (m.groupValues[1] to m.groupValues[2]).also { credentials = it }
    }

    suspend fun start(): DeviceCode {
        val (id, _) = loadClientCredentials()
        val res = post(DEVICE_URL, "client_id" to id, "scope" to SCOPE, "device_id" to deviceId, "device_model" to "ytlr::")
        val o = res.second ?: throw AuthDenied("Sign-in is unavailable right now (HTTP ${res.first})")
        return DeviceCode(
            userCode = o.str("user_code") ?: throw AuthDenied("No sign-in code returned"),
            verificationUrl = o.str("verification_url") ?: "https://www.google.com/device",
            deviceCode = o.str("device_code") ?: throw AuthDenied("No device code returned"),
            intervalSec = o.long("interval")?.toInt() ?: 5,
            expiresInSec = o.long("expires_in")?.toInt() ?: 1800,
        )
    }

    /** Polls until the user approves the code on google.com/device. */
    suspend fun poll(code: DeviceCode): Tokens {
        val (id, secret) = loadClientCredentials()
        var interval = code.intervalSec * 1000L
        val deadline = clock() + code.expiresInSec * 1000L
        while (true) {
            sleep(interval)
            val (_, o) = post(TOKEN_URL, "client_id" to id, "client_secret" to secret, "code" to code.deviceCode, "grant_type" to DEVICE_GRANT)
            val access = o?.str("access_token")
            if (access != null) {
                val t = Tokens(access, o.str("refresh_token") ?: "", clock() + (o.long("expires_in") ?: 3600) * 1000)
                store.save(t)
                return t
            }
            when (val err = o?.str("error")) {
                "authorization_pending", null -> Unit
                "slow_down" -> interval += 5_000
                else -> throw AuthDenied(if (err == "expired_token") "The code expired. Try again." else "Sign-in was not approved ($err)")
            }
            if (clock() > deadline) throw AuthDenied("The code expired. Try again.")
        }
    }

    override suspend fun bearer(forceRefresh: Boolean): String? = lock.withLock {
        val t = store.load() ?: return null
        if (!forceRefresh && clock() < t.expiresAtMs - 60_000) return t.access
        refresh(t)?.access
    }

    /** Opaline also refreshes every 12 hours so long-idle sessions stay alive. */
    suspend fun refreshIfStale() = lock.withLock {
        val t = store.load() ?: return@withLock
        if (t.expiresAtMs - clock() < 3_600_000L * 12) refresh(t)
    }

    /** Called (on whatever thread refreshed) when Google rejects the refresh token and tokens are dropped. */
    @Volatile var onSignedOut: (() -> Unit)? = null

    fun signOut() = store.save(null)

    /**
     * Null only when Google definitely rejected the refresh token (tokens dropped, [onSignedOut] fired).
     * Network trouble, rate limits and server errors throw IOException and keep the tokens, so a
     * flaky connection never sends a signed-in request anonymously or signs the person out.
     */
    private suspend fun refresh(t: Tokens): Tokens? {
        val (id, secret) = try {
            loadClientCredentials()
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            throw IOException("Couldn't reach YouTube to renew sign-in: ${e.message}", e)
        }
        val (code, o) = post(TOKEN_URL, "client_id" to id, "client_secret" to secret, "refresh_token" to t.refresh, "grant_type" to "refresh_token")
        val access = o?.str("access_token")
        if (access == null) {
            if (code in 400..499 && code != 408 && code != 429) {
                store.save(null)
                onSignedOut?.invoke()
                return null
            }
            throw IOException("Sign-in renewal failed: HTTP $code")
        }
        return Tokens(access, o.str("refresh_token") ?: t.refresh, clock() + (o.long("expires_in") ?: 3600) * 1000)
            .also { store.save(it) }
    }

    private suspend fun post(url: String, vararg fields: Pair<String, String>): Pair<Int, JsonObject?> {
        val body = fields.joinToString("&") { (k, v) -> "${enc(k)}=${enc(v)}" }
        val res = http.post(url, mapOf("Content-Type" to "application/x-www-form-urlencoded", "User-Agent" to TV_UA), body)
        return res.code to runCatching { json.parseToJsonElement(res.body).jsonObject }.getOrNull()
    }

    private fun enc(s: String) = URLEncoder.encode(s, "UTF-8")
    private fun JsonObject.str(k: String) = this[k]?.jsonPrimitive?.contentOrNull
    private fun JsonObject.long(k: String) = this[k]?.jsonPrimitive?.longOrNull

    companion object {
        const val TV_URL = "https://www.youtube.com/tv"
        const val DEVICE_URL = "https://www.youtube.com/o/oauth2/device/code"
        const val TOKEN_URL = "https://www.youtube.com/o/oauth2/token"
        const val SCOPE = "http://gdata.youtube.com https://www.googleapis.com/auth/youtube-paid-content"
        const val DEVICE_GRANT = "http://oauth.net/grant_type/device/1.0"
        const val TV_UA = "Mozilla/5.0 (ChromiumStylePlatform) Cobalt/Version"
        private val BASE_JS = Regex("""<script id="base-js" src="([^"]+)"""")
        private val CLIENT = Regex("""clientId:"([^"]+)",[^"]*?:"([^"]+)"""")
    }
}
