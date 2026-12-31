// Diver. Everything it says to YouTube: what a video is, and the links its sound and pictures lie behind.
//
// No page is loaded and none of YouTube's own program is run. It is one small question, asked the way Apple's headset asks it, because the
// answer to that one is ready to use. Of the answer only the few parts Diver needs are asked for: six kilobytes instead of ninety.
package com.yrs.diver

import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener
import java.io.IOException
import java.net.URLEncoder
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

class Song(val id: String, val name: String, val artist: String = "", val album: String = "", val secs: Int = 0, val art: String = "", val title: String = name) {
    private fun clean(s: String) = s.replace(Regex("[/\\\\:?*\"<>|\\n\\r\\t]"), " ").replace(Regex(" {2,}"), " ").take(110).trim(' ', '.').ifEmpty { id }
    val file get() = clean(if (artist.isEmpty()) name else "$artist - $name"); val film get() = clean(title)
    /** The cover in any size; YouTube cuts it on demand. */
    fun cover(side: Int): String { val i = if (art.contains(".ggpht.com") || art.contains(".googleusercontent.com")) art.lastIndexOf("=w") else -1; return if (i > 0) art.substring(0, i) + "=w$side-h$side-l90-rj" else if (art.startsWith("//")) "https:$art" else art }
}
/** One kind of sound or picture there is of a video. `whole`: a finished file, picture and sound together, as most sites have them; `mute`: it has no
 *  sound. A site's own picture is one too, with a `small` one of it, and an `other` place if the first doesn't have it. */
class Kind(val url: String, val itag: Int, val mime: String, val codec: String, @Volatile var size: Long, val rate: Int, @Volatile var w: Int, @Volatile var h: Int, val fps: Int, @Volatile var label: String, val colour: Colour?, val whole: Boolean = false, val mute: Boolean = false, var small: String = "", var other: String = "") { val webm get() = mime.endsWith("webm") }
class Found(val song: Song, val opus: Kind?, @Volatile var aac: Kind?, @Volatile var films: List<Kind>, val from: Long, val till: Long, val agent: String, way: Road?, val face: Int, asked: Road? = way, val site: Site = Site.YOUTUBE, val photo: Kind? = null, val things: List<Found> = emptyList()) {
    /** A post from one of the other sites: one picture, one video, one sound, or an album of them. */
    constructor(s: Song, site: Site, films: List<Kind> = emptyList(), aac: Kind? = null, photo: Kind? = null, things: List<Found> = emptyList()) : this(s, null, aac, films, 0, System.currentTimeMillis() + 2_400_000, "Diver/1.2 (Android)", null, 0, null, site, photo, things)
    val road: Road by lazy { way ?: Sites.road(Uri.parse((films.firstOrNull() ?: aac)?.url ?: "").host ?: "") }; val asked: Road by lazy { asked ?: road }
    /** All there is of it, when there is nothing to choose. */
    val sole: Int? get() = if (things.isNotEmpty() || films.isNotEmpty()) null else if (photo != null) PICS else 0
    /** "7 pictures", or what else they are. */
    fun said(l: List<Int>): String { val t = if (things.isEmpty()) listOf(this) else l.mapNotNull { things.getOrNull(it) }; val p = t.count { it.photo != null }; val w = if (p == t.size) "picture" else if (p == 0) "video" else "file"; return if (t.size == 1) w else "${t.size} ${w}s" }
    val good get() = till > System.currentTimeMillis() + 60_000
    fun kind(itag: Int) = opus?.takeIf { it.itag == itag } ?: aac?.takeIf { it.itag == itag } ?: films.firstOrNull { it.itag == itag }
}
class Trouble(s: String, val final: Boolean = false, val bot: Boolean = false) : Exception(s)

object Tube {
    private class Face(val name: String, val number: String, val version: String, val agent: String, val more: String)
    private const val WEBKIT = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit"
    private const val MAC = "$WEBKIT/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36"
    private val faces = listOf(
        Face("VISIONOS", "101", "1.02", "Mozilla/5.0 (Macintosh; Intel Mac OS X 15_7_3) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15", """"osName":"visionOS","osVersion":"26.5.23O471","deviceMake":"Apple","deviceModel":"RealityDevice17,1""""),
        Face("VISIONOS", "101", "1.04", "com.google.visionos.youtube/1.04(RealityDevice17,1; U; CPU visionOS 26_6_0 like Mac OS X; US)", """"osName":"visionOS","osVersion":"26.6.0.23O770","deviceMake":"Apple","deviceModel":"RealityDevice17,1","platform":"MOBILE""""),
        Face("VISIONOS", "101", "0.1", "$WEBKIT/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15", """"osName":"VISION_OS","osVersion":"1.3","deviceMake":"Apple","deviceModel":"RealityDevice14,1","platform":"MOBILE""""),
        Face("IOS_PRODUCER", "92", "0.147.945", "com.google.ios.youtubeproducer/0.147.945 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)", """"osName":"iPhone","osVersion":"18.3.2.22D82","deviceMake":"Apple","deviceModel":"iPhone16,2""""),
    )
    private val fields = URLEncoder.encode("playabilityStatus(status,reason),videoDetails(videoId,title,author,lengthSeconds,isLive,thumbnail),streamingData(adaptiveFormats),adPlacements,adSlots", "UTF-8")
    val crew: ExecutorService = Executors.newCachedThreadPool()
    private var book: SharedPreferences? = null; private var guest = ""; private var since = 0L
    /** The way that worked last; the next one takes it first. The old kind of address otherwise: YouTube is kinder to it. */
    private var liked = Road.FOUR
    internal val kept = ConcurrentHashMap<String, Found>()

    fun open(c: Context) { if (book != null) return; val b = c.applicationContext.getSharedPreferences("diver", 0); book = b; guest = b.getString("guest", "") ?: ""; since = b.getLong("since", 0); liked = if (b.getString("road", "") == "SIX") Road.SIX else Road.FOUR; warm() }

    // ---- lines that are ready before they are needed ----

    private const val HOME = "www.youtube.com"; private val lock = Object(); private var warming = false
    /** Opens the line to YouTube, and gets the number it knows a visitor by, while nobody is waiting yet. */
    fun warm() {
        synchronized(lock) { if (warming || Line.has(HOME, liked)) return; warming = true }
        crew.execute { try { val l = Line(HOME, liked); if (guest.isEmpty() || System.currentTimeMillis() - since > 5 * 86_400_000L) visitor(l, true); Line.back(l) } catch (_: Exception) {} finally { synchronized(lock) { warming = false; lock.notifyAll() } } }
    }
    private fun line(w: Road, stop: Stop?): Line {
        // one that is being opened this moment is nearly there
        synchronized(lock) { if (warming && w == liked) { val till = System.nanoTime() + 1_500_000_000; while (warming && System.nanoTime() < till) lock.wait(100) } }
        return Line.get(HOME, w, stop)
    }
    private fun visitor(l: Line, fresh: Boolean): String {
        if (!fresh && guest.length > 20) return guest
        val a = l.ask("GET", "/sw.js_data", mapOf("User-Agent" to MAC, "Accept-Language" to "en-US,en;q=0.9", "Accept-Encoding" to "gzip")); val t = String(a.all()); val i = t.indexOf('[')
        val v = if (i < 0) null else at(JSONTokener(t.substring(i)).nextValue(), 0, 2, 0, 0, 13) as? String
        if (v == null || v.length < 20) throw Trouble("YouTube gave no visitor number", bot = true)
        guest = v; since = System.currentTimeMillis(); book?.edit()?.putString("guest", v)?.putLong("since", since)?.apply(); return v
    }

    // ---- what a video is ----

    fun number(text: String): String? = if (!text.contains("youtu", true)) null else Regex("(?:[?&]v=|youtu\\.be/|/shorts/|/embed/|/live/|/v/)([A-Za-z0-9_-]{11})(?![A-Za-z0-9_-])").find(text)?.groupValues?.get(1)

    fun ready(id: String): Found? = kept[id]?.takeIf { it.good }
    /** The n-th way to ask: first again the same, then the other address, then the other faces, then as a new visitor. */
    private val ways: List<Triple<Int, Boolean, Boolean>> = listOf(Triple(0, false, false), Triple(0, true, false), Triple(1, false, false), Triple(1, true, false), Triple(2, false, false), Triple(3, false, false), Triple(0, false, true), Triple(3, true, true), Triple(1, false, true))
    val chances get() = ways.size
    fun look(id: String, stop: Stop? = null, from: Int = 0, has: (Found) -> Boolean = { true }): Pair<Found, Int> {
        if (from == 0) ready(id)?.let { if (has(it)) return it to 0 }
        var said: Exception = Trouble("YouTube has nothing for it"); val dead = HashSet<Road>(); val main = liked
        for (n in from until ways.size) {
            val (f, other, fresh) = ways[n]; val w = if (other) (if (main == Road.FOUR) Road.SIX else Road.FOUR) else main; if (w in dead && dead.size < 2) continue
            stop?.check(); if (n > 3) stop?.rest(400)
            for (k in 0..1) try { val a = one(id, f, w, fresh, stop); if (has(a)) { kept[id] = a; return a to n }; break } catch (e: Gone) { throw e }
                catch (e: Trouble) { said = e; if (e.final) throw e; break }
                catch (e: NoRoad) { dead.add(w); if (said !is Trouble || !said.bot) said = e; break }
                catch (e: IOException) { stop?.check(); if (said !is Trouble || !said.bot) said = e }
            if (dead.size == 2) break
        }
        throw said
    }
    /** The same question once more, for a new link of the same kind. */
    fun again(f: Found, stop: Stop?): Found? = asks?.let { return it(f, f.asked) } ?: if (f.site != Site.YOUTUBE) (if (f.song.id.isEmpty()) null else { Sites.forget(f.song.id); Sites.look(f.song.id, stop).also { Sites.measure(it, stop) } }) else one(f.song.id, f.face, f.asked, false, stop).also { kept[f.song.id] = it }
    /** The same video over the phone's other kind of address, if it has one. */
    fun other(f: Found, stop: Stop?): Found? = asks?.let { return it(f, Road.SIX) } ?: one(f.song.id, f.face, if (f.asked == Road.FOUR) Road.SIX else Road.FOUR, false, stop)
    fun ask(id: String, w: Road): Found = one(id, 0, w, false, null)
    /** The tests answer for YouTube. */
    internal var asks: ((Found, Road) -> Found?)? = null
    fun forget(id: String) { kept.remove(id) }
    fun worked(w: Road) { if (w != liked) { liked = w; book?.edit()?.putString("road", w.name)?.apply() } }

    private fun one(id: String, n: Int, w: Road, fresh: Boolean, stop: Stop?): Found {
        val f = faces[n]; val l = line(w, stop)
        try {
            val v = visitor(l, fresh); val l2 = if (l.good) l else line(w, stop)
            val b = """{"context":{"client":{"clientName":"${f.name}","clientVersion":"${f.version}","hl":"en","gl":"US","visitorData":${JSONObject.quote(v)},${f.more}}},"videoId":"$id","contentCheckOk":true,"racyCheckOk":true,"playbackContext":{"contentPlaybackContext":{}}}"""
            val a = l2.ask("POST", "/youtubei/v1/player?prettyPrint=false&fields=$fields", mapOf("Content-Type" to "application/json", "User-Agent" to f.agent, "X-YouTube-Client-Name" to f.number, "X-YouTube-Client-Version" to f.version, "X-Goog-Visitor-Id" to v, "Origin" to "https://www.youtube.com", "Accept-Language" to "en-US,en;q=0.9", "Accept-Encoding" to "gzip"), b.toByteArray())
            val t = String(a.all()); Line.back(l2); if (a.code != 200) throw Trouble("YouTube answered ${a.code}")
            return read(JSONObject(t), id, w, n, f.agent)
        } catch (e: Exception) { if (!l.good) l.close(); if (l.old && e is IOException && e !is Gone) return one(id, n, w, fresh, stop); throw e }
    }
    private fun read(j: JSONObject, id: String, w: Road, n: Int, agent: String): Found {
        if (at(j, "playabilityStatus", "status") != "OK") { val r = at(j, "playabilityStatus", "reason") as? String ?: "YouTube said no"; val bot = r.contains("bot"); throw Trouble(if (bot) "YouTube said no for now" else if (r.contains("unavailable") || r.contains("not available")) "Not on YouTube" else r, final = !bot && !r.contains("later"), bot = bot) }
        if (at(j, "videoDetails", "videoId") != id) throw Trouble("YouTube answered with something else")
        if (at(j, "videoDetails", "isLive") == true) throw Trouble("It is live, so it has no end yet", final = true)
        val sounds = ArrayList<Kind>(); val films = ArrayList<Kind>(); val l = at(j, "streamingData", "adaptiveFormats") as? JSONArray ?: JSONArray()
        for (i in 0 until l.length()) {
            val x = l.getJSONObject(i); val u = x.optString("url"); val size = x.optString("contentLength").toLongOrNull() ?: continue; if (u.isEmpty()) continue
            // a video can have its sound in many languages, and once more pressed flat: only the one it was made with
            if (x.optBoolean("isDrc") || x.optBoolean("isVb") || (x.has("audioTrack") && at(x, "audioTrack", "audioIsDefault") != true)) continue
            val m = x.optString("mimeType"); val c = x.optJSONObject("colorInfo")
            val k = Kind(u, x.optInt("itag"), m.substringBefore(';'), m.substringAfter("codecs=\"", "").substringBefore('"'), size, x.optInt("averageBitrate", x.optInt("bitrate")), x.optInt("width"), x.optInt("height"), x.optInt("fps"), x.optString("qualityLabel"), c?.let { Colour(code(it.optString("primaries")), code(it.optString("transferCharacteristics")), code(it.optString("matrixCoefficients"))) })
            if (m.startsWith("audio")) sounds.add(k) else if (m.startsWith("video")) films.add(k)
        }
        val opus = sounds.filter { it.webm && it.codec.startsWith("opus") }.maxByOrNull { it.rate }; val aac = sounds.filter { it.mime == "audio/mp4" && it.codec.startsWith("mp4a") }.maxByOrNull { it.rate }
        if (opus == null && aac == null) throw Trouble("YouTube has no sound for it")
        val u = Uri.parse((aac ?: opus!!).url); val ip = u.getQueryParameter("ip") ?: ""; val now = System.currentTimeMillis()
        // the link itself says which address it was made for; behind a VPN or a proxy that can be a kind this phone has no way for, and then it goes the way it was asked
        val road = (if (ip.contains(':')) Road.SIX else if (ip.contains('.')) Road.FOUR else w).let { r -> if (r == w || Line.can(u.host ?: "", r)) r else w }
        return Found(plain(j, id), opus, aac, films, now + adverts(j), (u.getQueryParameter("expire")?.toLongOrNull() ?: (now / 1000 + 3600)) * 1000, agent, road, n, w)
    }
    private fun code(s: String) = when { s.endsWith("BT709") -> 1; s.endsWith("BT2020") || s.endsWith("BT2020_NCL") -> 9; s.endsWith("SMPTEST2084") -> 16; s.endsWith("ARIB_STD_B67") -> 18; s.contains("BT470") -> 5; s.contains("SMPTE170M") || s.contains("BT601") -> 6; s.contains("BT2020_10") -> 14; s.contains("IEC61966") -> 13; else -> 1 }

    /** How long the adverts before a video last, or until they could be skipped; its links work only after that. */
    private fun adverts(j: JSONObject): Long {
        fun long(r: Any?): Double = if (r !is JSONObject) 0.0 else if (r.has("skipOffsetMilliseconds")) r.optString("skipOffsetMilliseconds").toDoubleOrNull() ?: 0.0 else (Uri.parse("?" + r.optString("playerVars")).getQueryParameter("length_seconds")?.toDoubleOrNull() ?: 0.0) * 1000
        var t = 0.0
        (j.optJSONArray("adPlacements"))?.let { a -> for (i in 0 until a.length()) if (at(a, i, "adPlacementRenderer", "config", "adPlacementConfig", "kind") == "AD_PLACEMENT_KIND_START") t += long(at(a, i, "adPlacementRenderer", "renderer", "instreamVideoAdRenderer")) }
        (j.optJSONArray("adSlots"))?.let { a -> for (i in 0 until a.length()) if (at(a, i, "adSlotRenderer", "adSlotMetadata", "triggerEvent") == "SLOT_TRIGGER_EVENT_BEFORE_CONTENT") {
            val c = at(a, i, "adSlotRenderer", "fulfillmentContent", "fulfilledLayout", "playerBytesAdLayoutRenderer", "renderingContent"); t += long(at(c, "instreamVideoAdRenderer"))
            (at(c, "playerBytesSequentialLayoutRenderer", "sequentialLayouts") as? JSONArray)?.let { s -> for (k in 0 until s.length()) t += long(at(s, k, "playerBytesAdLayoutRenderer", "renderingContent", "instreamVideoAdRenderer")) }
        } }
        return t.toLong()
    }
    /** "Artist - Song (Official Video)" by "ArtistVEVO". */
    private fun plain(j: JSONObject, id: String): Song {
        val title = at(j, "videoDetails", "title") as? String ?: id; var by = (at(j, "videoDetails", "author") as? String ?: "").replace(" - Topic", "").replace("VEVO", "")
        var name = title.replace(Regex("\\s*[(\\[][^)\\]]*(official|video|audio|lyric|visuali|remaster|4k|hd)[^)\\]]*[)\\]]", RegexOption.IGNORE_CASE), "").ifEmpty { title }
        val i = name.indexOf(" - "); if (i > 0) { by = name.substring(0, i); name = name.substring(i + 3) }
        val p = at(j, "videoDetails", "thumbnail", "thumbnails") as? JSONArray
        return Song(id, name.trim(), by.trim(), "", (at(j, "videoDetails", "lengthSeconds") as? String)?.toIntOrNull() ?: 0, p?.let { at(it, it.length() - 1, "url") as? String } ?: "https://i.ytimg.com/vi/$id/hqdefault.jpg", title)
    }

    // ---- names and covers ----

    /** The same song as YouTube Music knows it, with its album and square cover, if it does. */
    fun better(s: Song, stop: Stop?): Song {
        val day = java.text.SimpleDateFormat("yyyyMMdd", java.util.Locale.US).format(java.util.Date(System.currentTimeMillis() - 3 * 86_400_000L))
        val b = """{"context":{"client":{"clientName":"WEB_REMIX","clientVersion":"1.$day.01.00","hl":"en","gl":"US"}},"query":${JSONObject.quote("${s.artist} ${s.name}")},"params":"EgWKAQIIAWoMEA4QChADEAQQCRAF"}"""
        val h = "music.youtube.com"; val l = Line.get(h, liked, stop)
        try {
            val a = l.ask("POST", "/youtubei/v1/search?prettyPrint=false", mapOf("Content-Type" to "application/json", "User-Agent" to MAC, "Origin" to "https://$h", "Accept-Language" to "en-US,en;q=0.9", "X-Goog-Visitor-Id" to guest, "Accept-Encoding" to "gzip"), b.toByteArray())
            if (a.code != 200) return s; var hit: Song? = null; walk(JSONObject(String(a.all()))) { r -> if (hit == null) hit = song(r)?.takeIf { it.id == s.id } }
            return hit?.let { Song(s.id, it.name, it.artist, it.album, s.secs, it.art.ifEmpty { s.art }, s.title) } ?: s
        } finally { Line.back(l) }
    }
    private fun walk(o: Any?, f: (JSONObject) -> Unit) { if (o is JSONObject) { val r = o.optJSONObject("musicResponsiveListItemRenderer"); if (r != null) f(r) else for (k in o.keys()) walk(o.opt(k), f) } else if (o is JSONArray) for (i in 0 until o.length()) walk(o.opt(i), f) }
    private fun song(r: JSONObject): Song? {
        fun words(n: Int): String { val a = at(r, "flexColumns", n, "musicResponsiveListItemFlexColumnRenderer", "text", "runs") as? JSONArray ?: return ""; return (0 until a.length()).joinToString("") { at(a, it, "text") as? String ?: "" } }
        val id = (at(r, "playlistItemData", "videoId") ?: at(r, "flexColumns", 0, "musicResponsiveListItemFlexColumnRenderer", "text", "runs", 0, "navigationEndpoint", "watchEndpoint", "videoId")) as? String ?: return null
        // "The Weeknd • Blinding Lights • 3:22"
        val p = words(1).split(" • ").filter { it.isNotEmpty() && it != "Song" && !Regex("\\d+(:\\d\\d)+").matches(it) }; val t = at(r, "thumbnail", "musicThumbnailRenderer", "thumbnail", "thumbnails") as? JSONArray
        return Song(id, words(0), p.getOrElse(0) { "" }, p.getOrElse(1) { "" }, 0, t?.let { at(it, it.length() - 1, "url") as? String } ?: "")
    }
    fun picture(url: String, stop: Stop? = null): ByteArray? {
        val u = Uri.parse(url)
        for (n in 0..1) { val l = Line.get(u.host ?: return null, null, stop); try { val a = l.ask("GET", (u.encodedPath ?: "/") + (u.encodedQuery?.let { "?$it" } ?: ""), mapOf("User-Agent" to MAC)); val b = a.all(); return if (a.code == 200 && b.size > 500) b else null } catch (e: IOException) { if (!l.old || e is Gone) throw e } finally { Line.back(l) } }
        return null
    }

    /** Down into an answer, by name or by number; nothing if the way isn't there. */
    fun at(o: Any?, vararg way: Any): Any? { var x = o; for (w in way) x = (if (w is String) (x as? JSONObject)?.opt(w) else (x as? JSONArray)?.opt(w as Int)) ?: return null; return if (x === JSONObject.NULL) null else x }
}
