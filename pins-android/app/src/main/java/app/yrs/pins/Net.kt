// Reading Pinterest the way its own website does (ported from pins-ios Net.swift). Signed in, your login
// cookies — which live only in this app's own WebView cookie store on the phone — are attached so Pinterest
// answers as it does in your browser. They are never written to a file or log, or sent anywhere else.

package app.yrs.pins

import android.content.Context
import android.content.SharedPreferences
import android.os.Handler
import android.os.Looper
import android.webkit.CookieManager
import android.webkit.WebSettings
import android.webkit.WebStorage
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.async
import okhttp3.Call
import okhttp3.brotli.BrotliInterceptor
import okhttp3.Callback
import okhttp3.Dispatcher
import okhttp3.FormBody
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.net.UnknownHostException
import java.util.concurrent.TimeUnit
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

/** A failure with a message that's fine to show as is. */
class ApiError(message: String) : Exception(message)

data class Page<T>(val items: List<T>, val next: String?)

/** Runs an OkHttp call as a suspend function that cancels the request when its coroutine is cancelled. */
suspend fun Call.await(): Response = suspendCancellableCoroutine { c ->
    c.invokeOnCancellation { runCatching { cancel() } }
    enqueue(object : Callback {
        override fun onFailure(call: Call, e: IOException) { if (c.isActive) c.resumeWithException(e) }
        override fun onResponse(call: Call, response: Response) {
            if (c.isActive) c.resume(response) else response.close()
        }
    })
}

fun offlineMessage(e: Throwable): String = when (e) {
    is ApiError -> e.message ?: "Something went wrong."
    is UnknownHostException -> "No internet connection."
    else -> e.message ?: "Couldn't reach Pinterest."
}

object Http {
    /** What this phone's own browser engine calls itself, so the sign-in page and our requests match. */
    @Volatile var ua: String =
        "Mozilla/5.0 (Linux; Android 16; SM-S928B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Mobile Safari/537.36"

    fun init(ctx: Context, prefs: SharedPreferences) {
        prefs.getString("ua", null)?.let { ua = it }
        // reading the WebView's agent loads the browser engine; do it off the main thread and keep it for next time
        Thread {
            runCatching { WebSettings.getDefaultUserAgent(ctx) }.getOrNull()?.let {
                ua = it; prefs.edit().putString("ua", it).apply()
            }
        }.start()
    }

    /** Pinterest's own JSON endpoints: no cookie jar (we attach cookies ourselves only when signed in). */
    val api: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .connectTimeout(20, TimeUnit.SECONDS).readTimeout(20, TimeUnit.SECONDS)
            // Pinterest's JSON is 5–20 % smaller as Brotli than gzip
            .addInterceptor(BrotliInterceptor)
            .dispatcher(Dispatcher().apply { maxRequestsPerHost = 4 })
            .build()
    }

    /** Pictures and video: wide, because i.pinimg.com is HTTP/2 and fetching many at once is the speed. */
    val media: OkHttpClient by lazy {
        api.newBuilder()
            .readTimeout(30, TimeUnit.SECONDS)
            .dispatcher(Dispatcher().apply { maxRequests = 64; maxRequestsPerHost = 12 })
            .addInterceptor { ch -> ch.proceed(ch.request().newBuilder().header("User-Agent", ua).build()) }
            .build()
    }

    /** Open the TLS connections the first screen will need, so its first picture doesn't pay for the handshake. */
    fun warm() {
        for (u in listOf("https://i.pinimg.com/favicon.ico", "https://www.pinterest.com/favicon.ico", "https://v1.pinimg.com/favicon.ico")) {
            runCatching {
                media.newCall(Request.Builder().url(u).head().build()).enqueue(object : Callback {
                    override fun onFailure(call: Call, e: IOException) {}
                    override fun onResponse(call: Call, response: Response) { response.close() }
                })
            }
        }
    }
}

/** Home's first page, asked for while the app is still starting. */
object Warm {
    @Volatile private var home: kotlinx.coroutines.Deferred<Page<Pin>>? = null
    fun startHome() { home = appScope.async { Pinterest.home(null) } }
    /** The early Home page if it arrived fine (used once); null means ask again. */
    suspend fun takeHome(): Page<Pin>? {
        val d = home ?: return null
        home = null
        return runCatching { d.await() }.getOrNull()
    }
}

/** Your Pinterest login: whether you're signed in, the cookies, and keeping the session alive. */
object Account {
    private const val SITE = "https://www.pinterest.com"
    private lateinit var prefs: SharedPreferences
    private val main = Handler(Looper.getMainLooper())

    /** Drives the whole UI: signed in shows the tabs, signed out the welcome screen. */
    var signedIn by mutableStateOf(false)
        private set
    var username by mutableStateOf<String?>(null)
        private set
    /** Pinterest refused the saved sign-in. We stay signed in (no silent sign-out) and show a "Sign in again" banner. */
    var expired by mutableStateOf(false)
        private set
    /** "Sign in again" was tapped: open the sign-in page as soon as the welcome screen shows. */
    @Volatile var wantLogin = false

    // Pinterest does not validate X-APP-VERSION; ship a known-good default and keep the last one seen in the
    // site's own page (read only when touch() fetches it anyway — never a full page download on every start).
    @Volatile private var appVersion = "a89153f"

    fun init(p: SharedPreferences) {
        prefs = p
        signedIn = p.getBoolean("signedIn", false)
        username = p.getString("username", null)
        p.getString("appVersion", null)?.let { appVersion = it }
    }

    /**
     * Pinterest sometimes finishes sign-in on a country site (pinterest.co.uk, pinterest.de …) whose cookies
     * www.pinterest.com can't see. If that page holds a real sign-in, copy its cookies across.
     */
    fun adoptFrom(url: String) {
        val host = runCatching { android.net.Uri.parse(url).host?.lowercase() }.getOrNull() ?: return
        if (!host.contains("pinterest.") || host == "pinterest.com" || host.endsWith(".pinterest.com")) return
        val there = runCatching { cookies.getCookie(url) }.getOrNull() ?: return
        val pairs = there.split(";").map { it.trim() }.filter { it.contains("=") }
        val auth = pairs.firstOrNull { it.startsWith("_auth=") }?.substringAfter("=")
        if (auth.isNullOrEmpty() || auth == "0" || hasAuthCookie()) return
        for (pv in pairs) cookies.setCookie(SITE, "$pv; Domain=.pinterest.com; Path=/; Secure")
        cookies.flush()
        Diag.log("Signed in on $host — copied its sign-in to pinterest.com")
    }

    /** True when the cookie store holds a real sign-in cookie (not Pinterest's "_auth=0" signed-out marker). */
    fun hasAuthCookie(): Boolean = cookie("_auth").let { !it.isNullOrEmpty() && it != "0" }

    private val cookies: CookieManager get() = CookieManager.getInstance()

    fun cookieHeader(): String = runCatching { cookies.getCookie(SITE) }.getOrNull() ?: ""

    private fun cookie(name: String): String? =
        cookieHeader().split(";").map { it.trim() }.firstOrNull { it.startsWith("$name=") }?.substringAfter("=")

    private fun markSignedIn(yes: Boolean) {
        prefs.edit().putBoolean("signedIn", yes).apply()
        main.post { signedIn = yes }
    }

    /** Looks at the cookies the sign-in page left, and remembers whether you're signed in. */
    fun refresh(): Boolean {
        val yes = hasAuthCookie()
        if (yes != prefs.getBoolean("signedIn", false) || yes != signedIn) {
            Diag.log(if (yes) "Sign-in cookie found → signed in" else "No sign-in cookie → signed out")
            markSignedIn(yes)
        }
        if (yes) main.post { expired = false }
        return yes
    }

    fun signOut() {
        cookies.removeAllCookies(null)
        cookies.flush()
        FeedCache.clear()
        main.post { runCatching { WebStorage.getInstance().deleteAllData() } }
        prefs.edit().remove("username").apply()
        main.post { username = null; expired = false }
        Diag.log("Signed out")
        markSignedIn(false)
    }

    /** Headers for a signed-in request: cookies, CSRF token and site version. Never touches the network. */
    fun authHeaders(b: Request.Builder) {
        val header = cookieHeader()
        if (header.isNotEmpty()) b.header("Cookie", header)
        cookie("csrftoken")?.takeIf { it.isNotEmpty() }?.let { b.header("X-CSRFToken", it) }
        b.header("X-APP-VERSION", appVersion)
    }

    private fun readVersion(html: String) {
        val i = html.indexOf("\"app_version\":\"")
        if (i < 0) return
        val v = html.substring(i + 15).takeWhile { it.isLetterOrDigit() }
        if (v.length >= 5 && v != appVersion) { appVersion = v; prefs.edit().putString("appVersion", v).apply() }
    }

    /**
     * Save any cookies Pinterest rotates back on a signed-in reply (it refreshes the session and the CSRF token
     * over time). Writing them into the cookie store keeps a signed-in session alive with use instead of going
     * stale after a week. Guest replies are never absorbed, so a logged-out request can't clobber a sign-in,
     * and a signed-in reply can never overwrite the sign-in cookie with Pinterest's "_auth=0" signed-out marker
     * or an expired copy — that alone used to sign people out for good.
     */
    fun absorb(resp: Response) {
        val fresh = resp.headers("Set-Cookie").filter { h ->
            val nv = h.substringBefore(";").trim()
            val name = nv.substringBefore("=").trim(); val value = nv.substringAfter("=", "").trim()
            val killing = h.contains("max-age=0", ignoreCase = true) || h.contains("expires=Thu, 01 Jan 1970", ignoreCase = true)
            val guarded = name == "_auth" || name == "_pinterest_sess"
            nv.contains("=") && value.isNotEmpty() && !(guarded && (value == "0" || killing))
        }
        if (fresh.isEmpty()) return
        for (h in fresh) cookies.setCookie(SITE, h)
        cookies.flush()
    }

    /**
     * A signed-in request was refused even after refreshing the session. Don't sign out behind your back:
     * mark the sign-in as rejected so the app shows a "Sign in again" banner, and read guest-safe views logged-out.
     */
    fun sessionRejected(what: String) {
        Diag.log("Pinterest refused the sign-in ($what). Cookie present: ${hasAuthCookie()}")
        main.post { expired = true }
    }

    /**
     * Pinterest rotates the CSRF token and session cookie on a schedule, so after a week or two of disuse the
     * first signed-in request comes back 403 although the login is still good. Asking for a plain page makes
     * Pinterest re-issue fresh cookies; absorb() writes them back, and the caller retries once.
     */
    suspend fun touch() = withContext(Dispatchers.IO) {
        val b = Request.Builder().url("$SITE/").header("User-Agent", Http.ua).header("X-Requested-With", "1")
        cookieHeader().takeIf { it.isNotEmpty() }?.let { b.header("Cookie", it) }
        runCatching {
            Http.api.newCall(b.build()).await().use { r ->
                absorb(r)
                Diag.log("Session refresh: ${r.code}")
                runCatching { r.body?.string() }.getOrNull()?.let { readVersion(it) }
            }
        }
        delay(150)
    }

    /** Your username: Pinterest has no "who am I" endpoint, so read it once from your logged-in home page. */
    suspend fun whoami(): String? {
        username?.takeIf { it.isNotEmpty() }?.let { return it }
        if (!signedIn) return null
        return withContext(Dispatchers.IO) {
            val b = Request.Builder().url("$SITE/").header("User-Agent", Http.ua)
            cookieHeader().takeIf { it.isNotEmpty() }?.let { b.header("Cookie", it) }
            val html = runCatching { Http.api.newCall(b.build()).await().use { absorb(it); it.body?.string() } }.getOrNull() ?: ""
            readVersion(html)
            parseUsername(html).also { if (it == null) Diag.log("Couldn't read your username from the home page (${html.length} bytes)") }?.also { name ->
                prefs.edit().putString("username", name).apply()
                main.post { username = name }
            }
        }
    }

    /** A "username" sitting next to an account-only field that only the viewer's own object carries. */
    private fun parseUsername(html: String): String? {
        for (m in listOf("\"has_password\"", "\"is_email_verified\"", "\"login_state\"", "\"email\"")) {
            var from = 0
            while (true) {
                val at = html.indexOf(m, from); if (at < 0) break
                val chunk = html.substring(maxOf(0, at - 1400), minOf(html.length, at + m.length + 1400))
                firstString(chunk, "username")?.let { if (it.length in 3..40) return it }
                from = at + m.length
            }
        }
        return null
    }

    private fun firstString(s: String, key: String): String? {
        val k1 = "\"$key\":\""; val k2 = "\"$key\": \""
        val i = s.indexOf(k1).let { if (it >= 0) it + k1.length else s.indexOf(k2).let { j -> if (j >= 0) j + k2.length else -1 } }
        if (i < 0) return null
        return s.substring(i).takeWhile { it != '"' }.ifEmpty { null }
    }
}

object Pinterest {
    private const val SITE = "https://www.pinterest.com"

    private fun body(options: JSONObject): String =
        JSONObject().put("options", options).put("context", JSONObject()).toString()

    /**
     * One of the website's own read requests. Returns the reply's data and the bookmark for the next page
     * (null at the end). Signed in, the first 403 refreshes the session and retries once; a second 403 steps
     * down to signed-out and — for views that read fine logged-out — answers logged-out right away.
     */
    suspend fun get(resource: String, source: String, handler: String, options: JSONObject,
                    auth: Boolean = false, canGuest: Boolean = false, retried: Boolean = false): Pair<Any?, String?> {
        // a sign-in Pinterest already refused: guest-safe views go straight to logged-out (no 4-request chain)
        if (auth && canGuest && Account.expired) return get(resource, source, handler, options, auth = false)
        val url = "$SITE/resource/$resource/get/".toHttpUrl().newBuilder()
            .addQueryParameter("source_url", source)
            .addQueryParameter("data", body(options))
            .build()
        val b = Request.Builder().url(url)
            .header("User-Agent", Http.ua)
            .header("Accept", "application/json")
            .header("X-Pinterest-PWS-Handler", "www/$handler.js")
            .header("X-Pinterest-Source-Url", source)
        val t0 = android.os.SystemClock.elapsedRealtime()
        val (code, text) = withContext(Dispatchers.IO) {
            // the cookie store can block while the browser engine loads, so read it here, never on the main thread
            if (auth) { Account.authHeaders(b); b.header("X-Requested-With", "1") }
            try {
                Http.api.newCall(b.build()).await().use { r ->
                    if (auth) Account.absorb(r)
                    r.code to (runCatching { r.body?.string() }.getOrNull() ?: "")
                }
            } catch (e: IOException) {
                Diag.log("$resource ✗ ${e.javaClass.simpleName} after ${Diag.ms(t0)} ms")
                throw ApiError(offlineMessage(e))
            }
        }
        Diag.log("$resource ${if (auth) "signed-in" else "guest"} → $code · ${Diag.ms(t0)} ms · ${text.length / 1024} KB")
        if (code == 403 && auth) {
            if (!retried) {
                Account.touch()
                return get(resource, source, handler, options, auth = true, canGuest = canGuest, retried = true)
            }
            Account.sessionRejected(resource)
            if (canGuest) return get(resource, source, handler, options, auth = false, canGuest = false)
            throw ApiError("Pinterest didn't accept your sign-in. Tap “Sign in again” at the top.")
        }
        if (code !in 200..299) throw httpError(code)
        // parsing a 300 KB reply is real work: keep it off the main thread
        return withContext(Dispatchers.Default) {
            val j = runCatching { JSONObject(text) }.getOrNull() ?: throw ApiError("Pinterest sent something unexpected. Pull down to try again.")
            val rr = j.o("resource_response")
            var bm = rr.s("bookmark")
            if (bm.isEmpty()) bm = j.o("resource").o("options").optJSONArray("bookmarks")?.optString(0, "") ?: ""
            val data = if (rr.isNull("data")) null else rr.opt("data")
            data to (if (bm.isEmpty() || bm == "-end-") null else bm)
        }
    }

    private fun httpError(code: Int) = ApiError(when (code) {
        404 -> "Not found."
        429 -> "Pinterest says too many requests. Wait a minute and pull down to try again."
        else -> "Pinterest answered $code. Pull down to try again."
    })

    /** A write to one of the website's endpoints — create / update / delete. Needs sign-in. */
    suspend fun post(resource: String, action: String = "create", source: String = "/", options: JSONObject,
                     retried: Boolean = false): Any? {
        val form = FormBody.Builder().add("source_url", source).add("data", body(options)).build()
        val b = Request.Builder().url("$SITE/resource/$resource/$action/").post(form)
            .header("User-Agent", Http.ua)
            .header("Accept", "application/json")
            .header("Referer", "$SITE/")
            .header("X-Requested-With", "XMLHttpRequest")
        val (code, text) = withContext(Dispatchers.IO) {
            Account.authHeaders(b)
            try {
                Http.api.newCall(b.build()).await().use { r ->
                    Account.absorb(r)
                    r.code to (runCatching { r.body?.string() }.getOrNull() ?: "")
                }
            } catch (e: IOException) {
                throw ApiError(offlineMessage(e))
            }
        }
        Diag.log("$resource/$action → $code")
        if (code == 401 || code == 403) {
            // usually just a rotated CSRF token: refresh the session and try once more
            if (!retried) { Account.touch(); return post(resource, action, source, options, retried = true) }
            Account.sessionRejected("$resource/$action")
            throw ApiError("Pinterest didn't accept your sign-in. Tap “Sign in again” at the top.")
        }
        if (code !in 200..299) throw httpError(code)
        val j = runCatching { JSONObject(text) }.getOrNull() ?: throw ApiError("Pinterest sent something unexpected.")
        val rr = j.o("resource_response")
        val err = rr.optJSONObject("error")
        if (err != null && err.length() > 0) throw ApiError(err.s("message").ifEmpty { "Pinterest wouldn't do that." })
        if (rr.s("status") == "error" || rr.s("status") == "failure") throw ApiError("Pinterest wouldn't do that.")
        return if (rr.isNull("data")) null else rr.opt("data")
    }

    private fun list(data: Any?): List<JSONObject> = when (data) {
        is JSONArray -> data.objects()
        is JSONObject -> data.a("results")
        else -> emptyList()
    }

    /** Pins in a reply, including those grouped inside "stories"; ads, duplicates and coverless pins dropped. */
    fun pins(data: Any?): List<Pin> {
        val out = ArrayList<Pin>()
        fun add(x: JSONObject) {
            when (x.s("type")) {
                "pin" -> out.add(Pin(x))
                "story" -> if (!Pin.isAdObject(x)) x.a("objects").forEach { add(it) }
                else -> if (x.has("images")) out.add(Pin(x)) else if (!Pin.isAdObject(x)) x.a("objects").forEach { add(it) }
            }
        }
        list(data).forEach { add(it) }
        val seen = HashSet<String>()
        return out.filter { it.thumb != null && !it.isAd && seen.add(it.key) }
    }

    private fun opts(vararg kv: Pair<String, Any>, bookmark: String?): JSONObject {
        val o = JSONObject()
        for ((k, v) in kv) o.put(k, v)
        if (bookmark != null) o.put("bookmarks", JSONArray().put(bookmark))
        return o
    }

    private suspend fun pinPage(resource: String, source: String, handler: String, o: JSONObject,
                                auth: Boolean, canGuest: Boolean = false): Page<Pin> {
        val (d, bm) = get(resource, source, handler, o, auth, canGuest)
        return withContext(Dispatchers.Default) { Page(pins(d), bm) }
    }

    /** Your own home feed (needs sign-in). */
    suspend fun home(bookmark: String?) = pinPage("UserHomefeedResource", "/", "index",
        opts("field_set_key" to "hf_grid", "in_nux" to false, "prependPartner" to false, "static_feed" to false, bookmark = bookmark), auth = true)

    /** The shared search request. `gated: false` returns full pin data even signed out. */
    private suspend fun searchRaw(q: String, scope: String, bookmark: String?): Pair<Any?, String?> {
        val enc = java.net.URLEncoder.encode(q, "UTF-8").replace("+", "%20")
        val o = opts("query" to q, "scope" to scope, "page_size" to 25, "gated" to false, "rs" to "typed",
            "auto_correction_disabled" to false, "redux_normalize_feed" to true, bookmark = bookmark)
        return get("BaseSearchResource", "/search/$scope/?q=$enc&rs=typed", "search/[scope]", o, Account.signedIn, canGuest = true)
    }

    suspend fun search(q: String, scope: String = "pins", bookmark: String?): Page<Pin> {
        val (d, bm) = searchRaw(q, scope, bookmark); return withContext(Dispatchers.Default) { Page(pins(d), bm) }
    }

    suspend fun searchBoards(q: String, bookmark: String?): Page<Board> {
        val (d, bm) = searchRaw(q, "boards", bookmark)
        return Page(list(d).filter { it.s("type") == "board" && it.s("name").isNotEmpty() }.map { Board(it) }, bm)
    }

    suspend fun searchPeople(q: String, bookmark: String?): Page<Person> {
        val (d, bm) = searchRaw(q, "users", bookmark)
        return Page(list(d).filter { it.s("type") == "user" && it.s("username").isNotEmpty() }.map { Person(it) }, bm)
    }

    suspend fun user(name: String, bookmark: String?) = pinPage("UserActivityPinsResource", "/$name/_created/", "[username]/_created",
        opts("username" to name, "field_set_key" to "grid_item", bookmark = bookmark), Account.signedIn, canGuest = true)

    /** "More like this" — Pinterest's own related feed for a pin. */
    suspend fun related(pinID: String, bookmark: String?): Page<Pin> {
        if (pinID.isEmpty()) return Page(emptyList(), null)
        return pinPage("RelatedModulesResource", "/pin/$pinID/", "PinCloseup",
            opts("pin_id" to pinID, "page_size" to 25, "add_vase" to true, "pins_only" to false, bookmark = bookmark), Account.signedIn, canGuest = true)
    }

    private suspend fun me(): String = Account.whoami()?.takeIf { it.isNotEmpty() }
        ?: throw ApiError("Couldn't find your Pinterest profile. Pull down to retry, or sign in again.")

    /** Your boards (needs sign-in). */
    suspend fun boards(bookmark: String?): Page<Board> {
        val name = me()
        val o = opts("username" to name, "field_set_key" to "profile_grid_item", "privacy_filter" to "all",
            "sort" to "custom", "page_size" to 50, "include_archived" to true, bookmark = bookmark)
        val (d, bm) = get("BoardsResource", "/$name/boards/", "[username]/boards", o, auth = true)
        return Page(list(d).filter { it.s("name").isNotEmpty() }.map { Board(it) }, bm)
    }

    /** Every one of your boards, all pages (for pickers). */
    suspend fun allBoards(): List<Board> {
        val out = ArrayList<Board>(); var bm: String? = null
        do { val p = boards(bm); out += p.items; bm = p.next } while (bm != null && p.items.isNotEmpty() && out.size < 2000)
        return out
    }

    suspend fun boardFeed(boardID: String, bookmark: String?) = pinPage("BoardFeedResource", "/", "[username]/[slug]",
        opts("board_id" to boardID, "field_set_key" to "react_grid_pin", "filter_section_pins" to true, "page_size" to 25, bookmark = bookmark), auth = true)

    suspend fun boardSections(boardID: String): List<Section> {
        val (d, _) = get("BoardSectionsResource", "/", "[username]/[slug]",
            opts("board_id" to boardID, "isPrefetch" to false, "redux_normalize_feed" to true, "page_size" to 100, bookmark = null), auth = true)
        return list(d).filter { it.s("id").isNotEmpty() }.map { Section(it) }
    }

    suspend fun sectionFeed(sectionID: String, bookmark: String?) = pinPage("BoardSectionPinsResource", "/", "[username]/[slug]",
        opts("section_id" to sectionID, "currentFilter" to -1, "field_set_key" to "react_grid_pin",
            "is_own_profile_pins" to true, "redux_normalize_feed" to true, "page_size" to 25, bookmark = bookmark), auth = true)

    suspend fun boardMoreIdeas(boardID: String, bookmark: String?) = pinPage("BoardContentRecommendationResource", "/", "[username]/[slug]",
        opts("type" to "board", "id" to boardID, "isPrefetch" to false, "page_size" to 25, bookmark = bookmark), auth = true)

    /** Your own pins (everything you've saved and created). */
    suspend fun myPins(bookmark: String?): Page<Pin> {
        val name = me()
        return pinPage("UserPinsResource", "/$name/_saved/", "[username]",
            opts("username" to name, "field_set_key" to "grid_item", "is_own_profile_pins" to true, "page_size" to 25, bookmark = bookmark), auth = true)
    }

    // ---- writes (all need sign-in). These drive the same endpoints pinterest.com's own site uses. ----

    suspend fun save(pinID: String, boardID: String) {
        if (pinID.isEmpty() || boardID.isEmpty()) throw ApiError("Missing the pin or board.")
        post("RepinResource", source = "/pin/$pinID/", options = JSONObject().put("pin_id", pinID).put("board_id", boardID).put("is_buyable_pin", false))
    }

    /** Remove one of your saved pins — unsaves it / takes it off its board. */
    suspend fun deletePin(pinID: String) {
        if (pinID.isEmpty()) throw ApiError("Missing the pin.")
        post("PinResource", "delete", options = JSONObject().put("id", pinID))
    }

    suspend fun movePin(pinID: String, boardID: String) {
        if (pinID.isEmpty() || boardID.isEmpty()) throw ApiError("Missing the pin or board.")
        post("PinResource", "update", options = JSONObject().put("id", pinID).put("board_id", boardID))
    }

    /** Make a new board; returns its id when Pinterest sends one back. */
    suspend fun createBoard(name: String, secret: Boolean): String? {
        val n = name.trim(); if (n.isEmpty()) throw ApiError("Give the board a name.")
        val d = post("BoardResource", "create", options = JSONObject().put("name", n).put("description", "").put("privacy", if (secret) "secret" else "public"))
        return (d as? JSONObject)?.s("id")?.ifEmpty { null }
    }

    /** Rename a board. Privacy is re-sent unchanged, so a rename can never flip a secret board public. */
    suspend fun renameBoard(b: Board, to: String) {
        val n = to.trim(); if (n.isEmpty() || b.id.isEmpty()) throw ApiError("Give the board a name.")
        post("BoardResource", "update", options = JSONObject().put("board_id", b.id).put("name", n).put("privacy", if (b.isSecret) "secret" else "public"))
    }

    suspend fun setBoardPrivacy(b: Board, secret: Boolean) {
        post("BoardResource", "update", options = JSONObject().put("board_id", b.id).put("privacy", if (secret) "secret" else "public").put("name", b.name))
    }

    suspend fun deleteBoard(boardID: String) {
        if (boardID.isEmpty()) throw ApiError("Missing the board.")
        post("BoardResource", "delete", options = JSONObject().put("board_id", boardID))
    }

    suspend fun createSection(boardID: String, name: String) {
        val n = name.trim(); if (n.isEmpty() || boardID.isEmpty()) throw ApiError("Give the section a name.")
        post("BoardSectionResource", "create", options = JSONObject().put("board_id", boardID).put("initial_pins", JSONArray()).put("name", n).put("name_source", 0))
    }

    suspend fun deleteSection(sectionID: String) {
        if (sectionID.isEmpty()) throw ApiError("Missing the section.")
        post("BoardSectionEditResource", "delete", options = JSONObject().put("section_id", sectionID))
    }

    /** Every pin on a board, all pages, up to `cap`. `progress` gets the running count. */
    suspend fun allBoardPins(boardID: String, cap: Int, progress: (Int) -> Unit = {}): List<Pin> {
        val out = ArrayList<Pin>(); val seen = HashSet<String>(); var bm: String? = null
        do {
            val p = boardFeed(boardID, bm)
            for (pin in p.items) if (seen.add(pin.key)) out.add(pin)
            progress(out.size)
            bm = p.next
        } while (bm != null && out.size < cap)
        return out
    }
}
