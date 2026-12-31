// Diver. Instagram, X and Reddit: what lies behind a link, and where its pictures, videos and sounds are.
//
// Nobody has to log in. Each site has a way for other pages to show one public post, and that way says where the files are: Instagram and
// Reddit their little embedded page, X the answer its own page gets for a visitor. What a site keeps for people who are logged in, stays there.
package com.yrs.diver

import android.content.Context
import android.net.Uri
import org.json.JSONArray
import org.json.JSONObject
import org.json.JSONTokener
import java.io.IOException
import java.net.URLEncoder
import java.util.concurrent.Callable
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit
import com.yrs.diver.Tube.at

enum class Site(val says: String, val mark: String) { YOUTUBE("YouTube", ""), INSTAGRAM("Instagram", "ig_"), SOUND("Instagram", "ia_"), X("X", "x_"), REDDIT("Reddit", "rd_");
    companion object { fun of(id: String) = entries.firstOrNull { it != YOUTUBE && id.length != 11 && id.startsWith(it.mark) } ?: YOUTUBE } }

/** The quality that is no quality: the pictures of a post, or everything in an album. */
const val PICS = 999_999

object Sites {
    private const val ME = "Diver/1.2 (Android)"
    private class Answer(val code: Int, val body: ByteArray, val head: Map<String, String>) { val text by lazy { String(body) } }
    private val kept = ConcurrentHashMap<String, Found>()
    private var app: Context? = null
    fun open(c: Context) { app = c.applicationContext }
    fun forget(id: String) { kept.remove(id) }

    // ---- asking ----

    /** The tests ask in their own way. */
    internal var asks: ((String, Map<String, String>, String?) -> Triple<Int, ByteArray, Map<String, String>>)? = null
    fun road(host: String) = if (Line.can(host, Road.FOUR)) Road.FOUR else Road.SIX
    private fun ask(url: String, stop: Stop?, more: Map<String, String> = emptyMap(), form: String? = null): Answer {
        asks?.let { val (c, b, h) = it(url, more, form); return Answer(c, b, h) }
        val u = Uri.parse(url); val h = u.host ?: throw Trouble("That link leads nowhere"); val w = road(h); val head = HashMap(more); head.putIfAbsent("User-Agent", ME); head["Accept-Encoding"] = "gzip"; head["Accept-Language"] = "en-US,en;q=0.9"; if (form != null) head["Content-Type"] = "application/x-www-form-urlencoded"
        for (n in 0..2) {
            val l = Line.get(h, w, stop)
            try { val a = l.ask(if (form == null) "GET" else "POST", (u.encodedPath?.ifEmpty { "/" } ?: "/") + (u.encodedQuery?.let { "?$it" } ?: ""), head, form?.toByteArray()); return Answer(a.code, a.all(), a.head) }
            catch (e: IOException) { l.close(); if (e is Gone || e is NoRoad || (!l.old && n > 0)) throw e } finally { Line.back(l) }
        }
        throw IOException("no answer")
    }
    private fun <T> soon(f: () -> T) = Tube.crew.submit(Callable { f() })
    private fun <T> java.util.concurrent.Future<T>.out(): T = try { get(20, TimeUnit.SECONDS) } catch (e: java.util.concurrent.ExecutionException) { throw (e.cause as? Exception ?: e) } catch (e: java.util.concurrent.TimeoutException) { throw IOException("no answer") }

    // ---- which post a link means ----

    private fun link(t: String) = Regex("https?://[^\\s\"<>]+", RegexOption.IGNORE_CASE).findAll(t).map { it.value.trimEnd('.', ',', ')') }.toList()
    /** The first link in a text that Diver can do something with. */
    fun find(text: String): String? {
        Tube.number(text)?.let { return it }
        for (u in link(text)) if (mine(u)) return u
        // copied without its https
        return Regex("(?:www\\.)?(?:instagram\\.com|x\\.com|twitter\\.com|reddit\\.com|redd\\.it)/[^\\s]+", RegexOption.IGNORE_CASE).find(text)?.value?.let { "https://$it" }?.takeIf(::mine)
    }
    private fun host(u: String) = (Uri.parse(u).host ?: "").lowercase().removePrefix("www.").removePrefix("m.")
    private fun mine(u: String): Boolean { val h = host(u); return h in setOf("instagram.com", "instagr.am", "x.com", "twitter.com", "mobile.twitter.com", "mobile.x.com", "t.co", "redd.it", "i.redd.it", "v.redd.it", "preview.redd.it") || h == "reddit.com" || h.endsWith(".reddit.com") }

    /** What a link, or the name Diver gave to a post, stands for. */
    fun look(what: String, stop: Stop?): Found {
        kept[what]?.takeIf { it.good }?.let { return it }
        val f = when (Site.of(what)) {
            Site.INSTAGRAM -> instagram(what.substring(3), stop); Site.SOUND -> tune(what.substring(3), stop); Site.X -> x(what.substring(2), stop); Site.REDDIT -> reddit(what.substring(3), null, stop)
            Site.YOUTUBE -> if (what.startsWith("http")) follow(what, stop, 0) else Tube.look(what, stop).first
        }
        kept[what] = f; kept[f.song.id] = f; return f
    }
    private fun follow(url: String, stop: Stop?, n: Int): Found {
        if (n > 4) throw Trouble("That link goes round in circles", true)
        Tube.number(url)?.let { return Tube.look(it, stop).first }
        val u = Uri.parse(url); val h = host(url); val p = u.pathSegments.filter { it.isNotEmpty() }; fun after(vararg w: String): String? { val i = p.indexOfFirst { it.lowercase() in w }; return if (i >= 0) p.getOrNull(i + 1) else null }
        fun on(): Found { val a = ask(url, stop); val to = a.head["location"] ?: throw Trouble("That link leads nowhere"); return follow(if (to.startsWith("/")) "https://${u.host}$to" else to, stop, n + 1) }
        if (h == "t.co") return on()
        if (h.startsWith("instagr")) {
            if (p.firstOrNull() == "share") return on()
            (after("audio"))?.takeIf { it.all(Char::isDigit) }?.let { return tune(it, stop) }
            after("p", "reel", "reels", "tv")?.let { return instagram(it, stop) }
            if (p.firstOrNull() == "stories") throw Trouble("Instagram shows stories only to people who are logged in", true)
            if (p.firstOrNull() == "accounts") throw Trouble("Instagram wants a login for this one", true)
            throw Trouble("Copy the link of one post", true)
        }
        if (h.contains("x.com") || h.contains("twitter.com")) return x(after("status", "statuses") ?: throw Trouble("Copy the link of one post", true), stop)
        // Reddit
        val file = p.lastOrNull() ?: throw Trouble("Copy the link of one post", true)
        if (h == "i.redd.it" || h == "preview.redd.it") return Found(Song("rd_$file", "Picture from Reddit", "", "", 0, url), Site.REDDIT, photo = photo("https://i.redd.it/" + file.substringAfterLast("-"), url))
        if (h == "v.redd.it") return film(p[0], Song("rd_v-${p[0]}", "Video from Reddit"), stop)
        if (h == "redd.it") return reddit(p[0], null, stop)
        if (after("s") != null) return follow(land(url, stop) ?: throw Trouble("Reddit didn’t open its short link. Open it in the browser and copy the link from there"), stop, n + 1)
        if (p.firstOrNull() == "media") u.getQueryParameter("url")?.let { return follow(it, stop, n + 1) }
        val id = after("comments", "gallery") ?: throw Trouble("Copy the link of one post", true); val i = p.indexOf("comments")
        return reddit(id, if (i >= 2) p[i - 2] + "/" + p[i - 1] else null, stop)
    }
    internal fun peek(url: String): String = ask(url, null).let { "${it.code} ${it.head["location"]?.take(90)} ${it.body.size} bytes, post inside: ${String(it.body).contains("179exao")}" + (if (it.code == 403) " " + String(it.body).replace(Regex("(?s)<(script|style).*?</\\1>"), "").replace(Regex("<[^>]+>|\\s+"), " ").replace(Regex(" +"), " ").take(300) else "") }
    /** Where one of Reddit's short links leads. Reddit answers only a browser there, so if the quick way fails the phone's own one opens it. */
    private fun land(url: String, stop: Stop?): String? {
        fun good(s: String?) = s?.takeIf { it.contains("/comments/") }
        try { good(ask(url, stop).head["location"])?.let { return it } } catch (e: Gone) { throw e } catch (_: Exception) {}
        val c = app ?: return null; if (android.os.Build.VERSION.SDK_INT >= 34) try { good(Browser.quick(c, url))?.let { return it } } catch (_: Throwable) {}
        stop?.check(); return good(Browser.open(c, url, stop) { it.contains("/comments/") })
    }

    // ---- small things ----

    /** The first line of what somebody wrote, not too long, for a name. */
    private fun title(s: String?, or: String): String { val l = unwrap(s ?: "").replace(Regex("https?://\\S+"), "").lines().map { it.trim() }.firstOrNull { it.isNotEmpty() } ?: return or; return if (l.length <= 80) l else l.take(80).substringBeforeLast(' ').trimEnd(',', '.', ' ') + "…" }
    private fun plain(s: String) = s.replace(Regex("<br ?/?>"), "\n").replace(Regex("<[^>]+>"), "").let(::unwrap)
    private fun unwrap(s: String): String { if (!s.contains('&')) return s; return Regex("&(#x?[0-9a-fA-F]+|[a-z]+);").replace(s) { m -> val k = m.groupValues[1]; when { k.startsWith("#x") -> String(Character.toChars(k.substring(2).toInt(16))); k.startsWith("#") -> String(Character.toChars(k.substring(1).toInt())); k == "amp" -> "&"; k == "lt" -> "<"; k == "gt" -> ">"; k == "quot" -> "\""; k == "apos" -> "'"; k == "nbsp" -> " "; else -> m.value } } }
    private fun photo(url: String, small: String = url, w: Int = 0, h: Int = 0) = Kind(url, PICS, "image/jpeg", "", 0, 0, w, h, 0, "", null, whole = true, small = small)
    private fun list(o: Any?): List<Any> = (o as? JSONArray)?.let { a -> (0 until a.length()).map { a.get(it) } } ?: emptyList()
    private fun num(o: Any?) = (o as? Number)?.toInt() ?: 0
    /** One post, whatever is in it. A single thing is the post itself; more of them are an album. */
    private fun post(s: Song, site: Site, things: List<Found>, none: String): Found = when (things.size) { 0 -> throw Trouble(none, true); 1 -> things[0].let { Found(s, site, it.films, it.aac, it.photo) }; else -> Found(s, site, things = things) }

    /** How large each file is, and how large its picture: asked of all at once, with a question of a few bytes. */
    fun measure(f: Found, stop: Stop?) {
        val l = (f.films + listOfNotNull(f.aac)).filter { it.size <= 0 }; if (l.isEmpty()) return
        var gone = false; l.map { k -> soon { try { if (!size(k, stop)) gone = true } catch (e: Gone) { throw e } catch (_: IOException) { if (!size(k, stop)) gone = true } } }.forEach { try { it.out() } catch (e: Gone) { throw e } catch (e: NoRoad) { throw e } catch (_: Exception) {} }
        f.films = f.films.filter { it.size > 0 }; if (f.aac?.let { it.size <= 0 } == true) f.aac = null
        if (f.films.isEmpty() && f.aac == null) throw Trouble(if (gone) "${f.site.says} no longer has this file" else "${f.site.says} didn’t give the file. Try again")
    }
    private fun size(k: Kind, stop: Stop?): Boolean {
        val look = k.whole && k.w == 0; val a = ask(k.url, stop, mapOf("Range" to if (look) "bytes=0-65535" else "bytes=0-1")); if (a.code !in 200..206) { if (a.code == 429 || a.code >= 500) throw IOException("${a.code}"); return false }
        k.size = a.head["content-range"]?.substringAfterLast('/')?.toLongOrNull() ?: a.head["content-length"]?.toLongOrNull() ?: 0
        if (look) Box.side(a.body)?.let { (w, h) -> k.w = w; k.h = h; k.label = "${minOf(w, h)}p" }
        return true
    }

    // ---- Instagram ----

    private fun instagram(code: String, stop: Stop?): Found {
        val id = code.take(40).filter { it.isLetterOrDigit() || it == '-' || it == '_' }; val a = ask("https://www.instagram.com/p/$id/embed/captioned/", stop, mapOf("Sec-Fetch-Mode" to "navigate", "Sec-Fetch-Dest" to "iframe")); shut(a); val t = a.text
        val i = t.indexOf("\"contextJSON\":\""); val post = if (i < 0) null else try { val j = JSONObject(JSONTokener(t.substring(i + 14)).nextValue() as String); (at(j, "gql_data", "shortcode_media") ?: at(j, "gql_data", "xdt_shortcode_media")) as? JSONObject } catch (_: org.json.JSONException) { null } catch (_: ClassCastException) { null }
        if (post != null) {
            val by = at(post, "owner", "username") as? String ?: ""; val c = title(at(post, "edge_media_to_caption", "edges", 0, "node", "text") as? String, "Post by $by")
            val nodes = list(at(post, "edge_sidecar_to_children", "edges")).mapNotNull { at(it, "node") as? JSONObject }.ifEmpty { listOf(post) }; fun res(o: JSONObject) = list(o.opt("display_resources")).mapNotNull { it as? JSONObject }.filter { it.optString("src").isNotEmpty() }
            fun small(o: JSONObject) = res(o).filter { it.optInt("config_width") >= 320 }.minByOrNull { it.optInt("config_width") }?.optString("src") ?: o.optString("display_url")
            val art = small(nodes[0])
            val things = nodes.mapNotNull { o -> val v = o.optString("video_url"); val s = Song("", c, by, "", o.optDouble("video_duration", 0.0).let { if (it.isNaN()) 0 else it.toInt() }, small(o))
                if (v.startsWith("http")) Found(s, Site.INSTAGRAM, listOf(Kind(v, 1000, "video/mp4", "avc1", 0, 0, 0, 0, 30, "Video", null, whole = true)))
                else if (o.optBoolean("is_video")) null else { val big = res(o).maxByOrNull { it.optInt("config_width") }; val u = big?.optString("src") ?: o.optString("display_url"); if (u.isEmpty()) null else Found(s, Site.INSTAGRAM, photo = photo(u, small(o), num(at(o, "dimensions", "width")), num(at(o, "dimensions", "height")))) } }
            return post(Song("ig_$id", c, by, "", at(post, "video_duration").let { (it as? Number)?.toInt() ?: 0 }, art), Site.INSTAGRAM, things, "Instagram gives this video only to people who are logged in")
        }
        // a single picture stands in the page itself
        val img = Regex("<img[^>]*class=\"EmbeddedMediaImage\"[^>]*>").find(t)?.value ?: throw Trouble("Instagram doesn’t show this post to visitors. It may be private or gone", true)
        val by = Regex("class=\"UsernameText\">([^<]+)").find(t)?.groupValues?.get(1) ?: ""; val c = Regex("class=\"Caption\">.*?</a>(.*?)<div", RegexOption.DOT_MATCHES_ALL).find(t)?.groupValues?.get(1)?.let(::plain)
        val set = Regex("(https://\\S+) (\\d+)w").findAll(unwrap(Regex("srcset=\"([^\"]+)").find(img)?.groupValues?.get(1) ?: "")).map { it.groupValues[1] to it.groupValues[2].toInt() }.toList(); val one = unwrap(Regex(" src=\"([^\"]+)").find(img)?.groupValues?.get(1) ?: "")
        val big = set.maxByOrNull { it.second }?.first ?: one; val small = set.filter { it.second >= 320 }.minByOrNull { it.second }?.first ?: one
        return Found(Song("ig_$id", title(c, "Post by $by"), by, "", 0, small), Site.INSTAGRAM, photo = photo(big, small))
    }
    private fun shut(a: Answer) {
        if (a.code == 429 || a.code == 401 || a.code in 301..303 && a.head["location"]?.contains("/accounts/") == true) throw Trouble("Instagram wants a break. Try again in some minutes")
        if (a.code == 404) throw Trouble("This post is gone", true); if (a.code != 200) throw Trouble("Instagram answered ${a.code}")
    }
    /** A sound that reels are made with: a song, or what somebody said or played. */
    private fun tune(id: String, stop: Stop?): Found {
        val p = ask("https://www.instagram.com/reels/audio/$id/", stop); shut(p); val key = Regex("\\[\"LSD\",\\[\\],\\{\"token\":\"([^\"]+)\"").find(p.text)?.groupValues?.get(1) ?: throw Trouble("Instagram wants a break. Try again in some minutes")
        val a = ask("https://www.instagram.com/api/v1/clips/music/", stop, mapOf("X-FB-LSD" to key, "Referer" to "https://www.instagram.com/reels/audio/$id/"), "audio_cluster_id=$id&original_sound_audio_asset_id=$id&__a=1&lsd=" + URLEncoder.encode(key, "UTF-8")); shut(a)
        val i = a.text.indexOf('{'); val m = if (i < 0) null else at(try { JSONObject(a.text.substring(i)) } catch (_: org.json.JSONException) { null }, "payload", "metadata"); val song = at(m, "music_info", "music_asset_info") as? JSONObject; val own = at(m, "original_sound_info") as? JSONObject; val s = song ?: own ?: throw Trouble("This sound is gone from Instagram", true)
        val u = listOf("progressive_download_url", "fast_start_progressive_download_url").firstNotNullOfOrNull { k -> (s.opt(k) as? String)?.takeIf { it.startsWith("http") } } ?: throw Trouble("Instagram doesn’t give this sound to visitors", true)
        val by = if (song != null) at(song, "display_artist") as? String ?: "" else at(own, "ig_artist", "username") as? String ?: ""; val name = (at(s, "title") ?: at(s, "original_audio_title")) as? String ?: "Original audio"; val art = (at(s, "cover_artwork_uri") ?: at(s, "ig_artist", "profile_pic_url")) as? String ?: ""
        return Found(Song("ia_$id", if (song == null && name == "Original audio" && by.isNotEmpty()) "Original audio by $by" else name, by, "", num(at(s, "duration_in_ms")) / 1000, art), Site.SOUND, aac = Kind(u, 140, "audio/mp4", "mp4a", 0, 0, 0, 0, 0, "", null, whole = true)).also { measure(it, stop) }
    }

    // ---- X ----

    // what X's own page carries for everybody who opens it
    private const val KEY = "AAAAAAAAAAAAAAAAAAAAANRILgAAAAAAnNwIzUejRCOuH5E6I8xnZz4puTs%3D1Zv7ttfk8LF81IUq16cHjhLTvJu4FA33AGWWjCpTnA"
    private const val QUERY = "2ICDjqPd81tulZcYrtpTuQ/TweetResultByRestId"; private const val ALSO = "%7B%22creator_subscriptions_tweet_preview_api_enabled%22%3Atrue%2C%22tweetypie_unmention_optimization_enabled%22%3Atrue%2C%22responsive_web_edit_tweet_api_enabled%22%3Atrue%2C%22graphql_is_translatable_rweb_tweet_is_translatable_enabled%22%3Atrue%2C%22view_counts_everywhere_api_enabled%22%3Atrue%2C%22longform_notetweets_consumption_enabled%22%3Atrue%2C%22responsive_web_twitter_article_tweet_consumption_enabled%22%3Afalse%2C%22tweet_awards_web_tipping_enabled%22%3Afalse%2C%22freedom_of_speech_not_reach_fetch_enabled%22%3Atrue%2C%22standardized_nudges_misinfo%22%3Atrue%2C%22tweet_with_visibility_results_prefer_gql_limited_actions_policy_enabled%22%3Atrue%2C%22longform_notetweets_rich_text_read_enabled%22%3Atrue%2C%22longform_notetweets_inline_media_enabled%22%3Atrue%2C%22responsive_web_graphql_exclude_directive_enabled%22%3Atrue%2C%22verified_phone_label_enabled%22%3Afalse%2C%22responsive_web_media_download_video_enabled%22%3Afalse%2C%22responsive_web_graphql_skip_user_profile_image_extensions_enabled%22%3Afalse%2C%22responsive_web_graphql_timeline_navigation_enabled%22%3Atrue%2C%22responsive_web_enhance_cards_enabled%22%3Afalse%7D"
    @Volatile private var guest = ""; @Volatile private var since = 0L
    private fun visitor(stop: Stop?): String { if (guest.isNotEmpty() && System.currentTimeMillis() - since < 3_000_000) return guest; val a = ask("https://api.x.com/1.1/guest/activate.json", stop, mapOf("Authorization" to "Bearer $KEY"), ""); guest = try { JSONObject(a.text).optString("guest_token") } catch (_: org.json.JSONException) { "" }; if (guest.isEmpty()) throw IOException("X answered ${a.code}"); since = System.currentTimeMillis(); return guest }
    private fun x(number: String, stop: Stop?): Found {
        val id = number.takeWhile { it.isDigit() }; if (id.isEmpty()) throw Trouble("Copy the link of one post", true)
        val v = URLEncoder.encode("{\"tweetId\":\"$id\",\"withCommunity\":false,\"includePromotedContent\":false,\"withVoice\":false}", "UTF-8"); var said: Exception = IOException("X didn’t answer")
        for (n in 0..1) try {
            val a = ask("https://x.com/i/api/graphql/$QUERY?variables=$v&features=$ALSO&fieldToggles=%7B%22withArticleRichContentState%22%3Afalse%7D", stop, mapOf("Authorization" to "Bearer $KEY", "x-guest-token" to visitor(stop)))
            if (a.code != 200) { guest = ""; throw IOException("X answered ${a.code}") }
            var r = at(JSONObject(a.text), "data", "tweetResult", "result") as? JSONObject ?: throw Trouble("This post is gone", true); if (r.has("tweet")) r = r.getJSONObject("tweet")
            val why = r.optString("reason"); if (why.startsWith("Nsfw")) throw Trouble("X shows this post only to people who are logged in", true); if (why == "Protected") throw Trouble("This account is private", true); if (!r.has("legacy")) throw Trouble("This post is gone", true)
            // a video can also hang on a post as a card
            fun card(o: Any?): List<JSONObject> { val c = list(at(o, "card", "legacy", "binding_values")).firstOrNull { at(it, "key") == "unified_card" }; val m = try { JSONObject(at(c, "value", "string_value") as? String ?: return emptyList()).optJSONObject("media_entities") } catch (_: org.json.JSONException) { null } ?: return emptyList(); return m.keys().asSequence().mapNotNull { m.optJSONObject(it) }.toList() }
            fun media(o: Any?) = list(at(o, "legacy", "extended_entities", "media")).mapNotNull { it as? JSONObject }.ifEmpty { card(o) }
            val from = listOf(r, at(r, "legacy", "retweeted_status_result", "result"), at(r, "quoted_status_result", "result"), at(r, "quoted_status_result", "result", "tweet")).firstOrNull { media(it).isNotEmpty() } ?: r
            val u = at(from, "core", "user_results", "result"); val by = (at(u, "legacy", "name") ?: at(u, "core", "name") ?: at(u, "legacy", "screen_name")) as? String ?: ""; val c = title(at(from, "legacy", "full_text") as? String, if (by.isEmpty()) "Post on X" else "Post by $by"); val l = media(from)
            val things = l.map { m -> val pic = m.optString("media_url_https"); val s = Song("", c, by, "", num(at(m, "video_info", "duration_millis")) / 1000, small(pic)); val f = list(at(m, "video_info", "variants")).mapNotNull { it as? JSONObject }.filter { it.optString("content_type") == "video/mp4" }.sortedByDescending { it.optInt("bitrate") }
                if (f.isEmpty()) Found(s, Site.X, photo = photo(orig(pic), small(pic))) else Found(s, Site.X, f.mapIndexed { i, q -> val w = Regex("/(\\d+)x(\\d+)/").find(q.optString("url")); val a1 = w?.groupValues?.get(1)?.toInt() ?: 0; val b1 = w?.groupValues?.get(2)?.toInt() ?: 0; Kind(q.optString("url"), 2000 + i, "video/mp4", "avc1", 0, q.optInt("bitrate"), a1, b1, 30, if (a1 > 0) "${minOf(a1, b1)}p" else "Video", null, whole = true, mute = m.optString("type") == "animated_gif") }) }
            return post(Song("x_$id", c, by, "", things.firstOrNull()?.song?.secs ?: 0, l.firstOrNull()?.let { small(it.optString("media_url_https")) } ?: ""), Site.X, things, "There is no picture or video in this post")
        } catch (e: Gone) { throw e } catch (e: Trouble) { throw e } catch (e: Exception) { stop?.check(); said = e }
        throw said
    }
    private fun small(u: String) = if (u.contains("/media/")) u.substringBeforeLast('.') + "?format=" + u.substringAfterLast('.') + "&name=small" else u
    private fun orig(u: String) = if (u.contains("/media/")) u.substringBeforeLast('.') + "?format=" + u.substringAfterLast('.') + "&name=orig" else u

    // ---- Reddit ----

    private fun reddit(id: String, room: String?, stop: Stop?): Found {
        if (id.startsWith("v-")) return film(id.substring(2), Song("rd_$id", "Video from Reddit"), stop)
        val n = id.filter { it.isLetterOrDigit() }; val card = soon { try { JSONObject(ask("https://www.reddit.com/oembed?url=https://www.reddit.com/${room ?: "r/x"}/comments/$n/x/", stop).text) } catch (e: Gone) { throw e } catch (_: Exception) { null } }
        // only the number is known: the card says in which room the post is
        val where = room ?: (card.out()?.optString("html") ?: "").let { Regex("/((?:r|user)/[A-Za-z0-9_-]+)/comments/").find(it)?.groupValues?.get(1) } ?: throw Trouble("This post is gone from Reddit", true)
        val a = ask("https://embed.reddit.com/${if (where.startsWith("u/")) "user/" + where.substring(2) else where}/comments/$n/x/", stop); if (a.code == 404) throw Trouble("This post is gone from Reddit", true); if (a.code != 200) throw Trouble("Reddit answered ${a.code}"); val t = a.text
        val c = card.out(); val by = c?.optString("author_name") ?: ""; val s = Song("rd_$n", title(c?.optString("title")?.ifEmpty { null }, "Post in ${where.substringAfter('/')}"), by); val things = ArrayList<Found>(); val seen = HashSet<String>()
        fun attr(tag: String, k: String) = Regex(" $k=\"([^\"]*)\"").find(tag)?.groupValues?.get(1)?.let(::unwrap) ?: ""
        for (m in Regex("<(shreddit-player[\\w-]*|img)\\b[^>]*>").findAll(t)) { val tag = m.value; val u = attr(tag, "src")
            if (m.groupValues[1] != "img") { val v = Regex("v\\.redd\\.it/(?:link/\\w+/asset/)?(\\w+)").find(u)?.groupValues?.get(1) ?: continue; if (seen.add(v)) things.add(film(v, Song("", s.name, by, "", 0, attr(tag, "poster")), stop)) }
            else { val f = Regex("//(?:i|(?:\\w+\\.)?preview)\\.redd\\.it/(?:[^/?]*-v0-)?(\\w+\\.(?:jpe?g|png|gif|webp))").find(u)?.groupValues?.get(1) ?: continue; if (u.contains("vthumb=1") || attr(tag, "alt").startsWith("subreddit icon") || !seen.add(f)) continue
                val little = Regex("(https://\\S+) 320w").find(attr(tag, "srcset"))?.groupValues?.get(1) ?: u; things.add(Found(Song("", s.name, by, "", 0, little), Site.REDDIT, photo = photo("https://i.redd.it/$f", u).also { it.small = little; it.other = u })) } }
        // sometimes the page only says where the picture is
        if (things.isEmpty()) Regex("url&quot;:&quot;https://i\\.redd\\.it/(\\w+\\.(?:jpe?g|png|gif|webp))").find(t)?.groupValues?.get(1)?.let { things.add(Found(Song("", s.name, by, "", 0, "https://i.redd.it/$it"), Site.REDDIT, photo = photo("https://i.redd.it/$it"))) }
        // a post that only points somewhere else
        if (things.isEmpty()) { Regex("https?://(?:www\\.|m\\.)?(?:youtube\\.com/(?:watch|shorts)[^\"&\\s<]*|youtu\\.be/[\\w-]+)").find(unwrap(t))?.value?.let(Tube::number)?.let { return Tube.look(it, stop).first }
            Regex("https://external-preview\\.redd\\.it/[^\"\\s]+").findAll(t).map { unwrap(it.value) }.maxByOrNull { Regex("width=(\\d+)").find(it)?.groupValues?.get(1)?.toInt() ?: 0 }?.let { things.add(Found(Song("", s.name, by, "", 0, it), Site.REDDIT, photo = photo(it))) } }
        val shy = Regex("nsfw&quot;:true").containsMatchIn(t); val art = things.firstOrNull()?.song?.art ?: ""
        return post(Song(s.id, s.name, by, "", things.singleOrNull()?.song?.secs ?: 0, art), Site.REDDIT, things, if (shy) "Reddit shows 18+ posts only to people who are logged in" else "There is no picture or video in this post")
    }
    /** Reddit keeps picture and sound apart, in several sizes, like YouTube does. */
    private fun film(v: String, s: Song, stop: Stop?): Found {
        val a = ask("https://v.redd.it/$v/DASHPlaylist.mpd", stop); if (a.code != 200) throw Trouble("Reddit no longer has this video", true); val films = ArrayList<Kind>(); val sounds = ArrayList<Kind>()
        for (m in Regex("<Representation\\b([^>]*)>(.*?)</Representation>", RegexOption.DOT_MATCHES_ALL).findAll(a.text)) { fun k(n: String) = Regex("\\b$n=\"([^\"]*)\"").find(m.groupValues[1])?.groupValues?.get(1) ?: ""
            val f = Regex("<BaseURL>([^<]+)").find(m.groupValues[2])?.groupValues?.get(1) ?: continue; val u = if (f.startsWith("http")) unwrap(f) else "https://v.redd.it/$v/" + unwrap(f)
            val w = k("width").toIntOrNull() ?: 0; val h = k("height").toIntOrNull() ?: 0; val rate = k("bandwidth").toIntOrNull() ?: 0
            if (w > 0) films.add(Kind(u, 3000 + films.size, "video/mp4", k("codecs"), 0, rate, w, h, 30, "${minOf(w, h)}p", null)) else if (k("codecs").startsWith("mp4a")) sounds.add(Kind(u, 3900 + sounds.size, "audio/mp4", k("codecs"), 0, rate, 0, 0, 0, "", null)) }
        val secs = Regex("mediaPresentationDuration=\"PT(?:(\\d+)H)?(?:(\\d+)M)?(?:([\\d.]+)S)?").find(a.text)?.groupValues?.let { (it[1].toIntOrNull() ?: 0) * 3600 + (it[2].toIntOrNull() ?: 0) * 60 + (it[3].toDoubleOrNull() ?: 0.0).toInt() } ?: 0
        return Found(Song(s.id, s.name, s.artist, "", secs, s.art), Site.REDDIT, films, sounds.maxByOrNull { it.rate })
    }

    /** A picture as it is, with the kind of file it really is. */
    class Picture(val bytes: ByteArray, val end: String, val mime: String)
    fun picture(k: Kind, stop: Stop?): Picture {
        var said: Exception = IOException("no picture")
        for (u in listOf(k.url, k.other).filter { it.isNotEmpty() }) try { val a = ask(u, stop); val b = a.body
            if (a.code == 200 && b.size > 100) { fun has(at: Int, s: String) = b.size > at + s.length && s.indices.all { b[at + it] == s[it].code.toByte() }
                val (e, m) = when { b[0] == 0xff.toByte() && b[1] == 0xd8.toByte() -> "jpg" to "image/jpeg"; has(1, "PNG") -> "png" to "image/png"; has(0, "GIF8") -> "gif" to "image/gif"; has(8, "WEBP") -> "webp" to "image/webp"; has(4, "ftypavif") -> "avif" to "image/avif"; has(4, "ftyp") -> "heic" to "image/heic"; else -> continue }
                return Picture(b, e, m) }; said = Trouble("The picture is gone") } catch (e: Gone) { throw e } catch (e: Exception) { said = e }
        throw said
    }
}
