// What Pinterest sends, wrapped in small read-only models (ported from pins-ios Net.swift). Each model keeps
// the raw JSON and works out the few fields the screens need once, so scrolling never re-parses anything.

package app.yrs.pins

import androidx.compose.runtime.Immutable
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

// JSON helpers in the spirit of the iOS ones: a missing or null field is "", 0, {} or [] — never a crash.
fun JSONObject.s(k: String): String = if (isNull(k)) "" else optString(k, "")
fun JSONObject.i(k: String): Int = optInt(k, 0)
fun JSONObject.o(k: String): JSONObject = optJSONObject(k) ?: JSONObject()
fun JSONObject.a(k: String): List<JSONObject> = optJSONArray(k).objects()
fun JSONObject.isTrue(k: String): Boolean = opt(k) == true
fun JSONArray?.objects(): List<JSONObject> {
    if (this == null) return emptyList()
    val out = ArrayList<JSONObject>(length())
    for (i in 0 until length()) optJSONObject(i)?.let { out.add(it) }
    return out
}
fun JSONObject.keyList(): List<String> = keys().asSequence().toList()

/** A picture URL with its height / width ratio. */
@Immutable
data class Img(val url: String, val ratio: Float)

/** A pin, from a feed, a search or a board. */
@Immutable
class Pin(val j: JSONObject) {
    val id: String = j.s("id")
    /** A key that is unique even when Pinterest leaves the id blank (lazy grids need unique keys). */
    val key: String = id.ifEmpty { UUID.randomUUID().toString() }
    val title: String = (j.s("grid_title").ifEmpty { j.s("title") }).trim()
    val about: String get() = j.s("description").trim()
    val user: String = j.o("pinner").s("username")
    val userName: String get() = j.o("pinner").s("full_name")
    val board: String get() = j.o("board").s("name")

    /** The dominant colour, darkened, as a quiet placeholder while the picture loads (ARGB). */
    val color: Int = run {
        val h = j.s("dominant_color").removePrefix("#")
        val v = if (h.length == 6) h.toIntOrNull(16) else null
        if (v == null) 0xFF1F1F1F.toInt() else {
            val r = (v shr 16 and 255) * 255 / 600
            val g = (v shr 8 and 255) * 255 / 600
            val b = (v and 255) * 255 / 600
            (0xFF shl 24) or (r shl 16) or (g shl 8) or b
        }
    }

    /** The grid picture: 474 px wide, sharp on a QHD screen in two columns, with idea/video-pin fallback. */
    val thumb: Img? = gridImage("474x")
    /** Height / width for the tile, clamped so no tile is absurdly tall or flat. */
    val tileRatio: Float = (thumb?.ratio ?: 1f).coerceIn(0.5f, 2.2f)

    val slides: List<JSONObject> get() = j.o("carousel_data").a("carousel_slots")
    val isGallery: Boolean = j.o("carousel_data").a("carousel_slots").size > 1
    val slideCount: Int get() = slides.size

    /** Whether this is a video (for the ▶ badge), checked without building a URL. */
    val isVideo: Boolean = run {
        if (j.o("videos").o("video_list").length() > 0) return@run true
        for (page in j.o("story_pin_data").a("pages")) {
            if (page.o("video").o("video_list").length() > 0) return@run true
            for (block in page.a("blocks")) if (block.o("video").o("video_list").length() > 0) return@run true
        }
        false
    }

    fun image(size: String): Img? = pick(j.o("images"), size)

    /** The grid/cover picture, falling back to an idea pin's first-page image. */
    fun gridImage(size: String): Img? {
        image(size)?.let { return it }
        val page = j.o("story_pin_data").a("pages").firstOrNull() ?: return null
        return pick(page.o("image").o("images"), size) ?: pick(page.o("images"), size)
    }

    /** Every full-size picture to view: each carousel slide, or just the one cover. */
    fun allImages(): List<String> {
        if (isGallery) {
            val urls = slides.mapNotNull { pick(it.o("images"), "orig")?.url }
            if (urls.isNotEmpty()) return urls
        }
        return listOfNotNull((image("orig") ?: gridImage("736x"))?.url)
    }

    /** Plays a video pin (and an idea pin's video pages): HLS first, then MP4 variants. */
    val video: String? get() {
        pickVideo(j.o("videos").o("video_list"))?.let { return it }
        for (page in j.o("story_pin_data").a("pages")) {
            pickVideo(page.o("video").o("video_list"))?.let { return it }
            for (block in page.a("blocks")) pickVideo(block.o("video").o("video_list"))?.let { return it }
        }
        return null
    }

    /** The best directly-downloadable MP4 for saving (V_720P, else the widest .mp4) — never HLS. */
    val videoFile: String? get() {
        bestMP4(j.o("videos").o("video_list"))?.let { return it }
        for (page in j.o("story_pin_data").a("pages")) {
            bestMP4(page.o("video").o("video_list"))?.let { return it }
            for (block in page.a("blocks")) bestMP4(block.o("video").o("video_list"))?.let { return it }
        }
        return null
    }

    /** The HLS master playlist — used only when there's no direct MP4, to assemble one. */
    val hlsURL: String? get() {
        fun hls(list: JSONObject): String? {
            for (k in listOf("V_HLSV4", "V_HLSV3_MOBILE", "V_HLSV3_WEB")) {
                val s = list.o(k).s("url"); if (s.contains(".m3u8")) return s
            }
            for (k in list.keyList()) { val s = list.o(k).s("url"); if (s.contains(".m3u8")) return s }
            return null
        }
        hls(j.o("videos").o("video_list"))?.let { return it }
        for (page in j.o("story_pin_data").a("pages")) {
            hls(page.o("video").o("video_list"))?.let { return it }
            for (block in page.a("blocks")) hls(block.o("video").o("video_list"))?.let { return it }
        }
        return null
    }

    /** A promoted pin — an ad. The full marker set from the iOS app; organic pins never carry these. */
    val isAd: Boolean get() = isAdObject(j)

    /** Picture URLs to try when saving, best first: "orig", the biggest size upgraded to /originals/, that size. */
    val saveCandidates: List<String> get() {
        val imgs = j.o("images")
        val urls = mutableListOf<String>()
        imgs.o("orig").s("url").takeIf { it.isNotEmpty() }?.let { urls.add(it) }
        val sized = listOf("736x", "600x", "564x", "474x", "236x", "170x").mapNotNull { k ->
            val im = imgs.o(k); val s = im.s("url"); if (s.isEmpty()) null else s to im.i("width")
        }.sortedByDescending { it.second }
        sized.firstOrNull()?.first?.let { biggest ->
            originalize(biggest)?.let { urls.add(it) }
            urls.add(biggest)
        }
        // an idea pin with no top-level images: its first page's picture
        if (urls.isEmpty()) gridImage("736x")?.url?.let { urls.add(it); originalize(it)?.let { o -> urls.add(0, o) } }
        return urls.distinct()
    }

    companion object {
        /** One of Pinterest's sizes ("236x", "474x", "736x", "orig") from an images dict, with h/w. */
        fun pick(imgs: JSONObject, size: String): Img? {
            for (k in listOf(size, "474x", "736x", "236x", "orig")) {
                val im = imgs.o(k)
                val u = im.s("url")
                if (u.isNotEmpty() && im.i("width") > 0) return Img(u, im.i("height").toFloat() / im.i("width"))
            }
            return null
        }

        private fun pickVideo(list: JSONObject): String? {
            for (k in listOf("V_HLSV4", "V_HLSV3_MOBILE", "V_HLSV3_WEB", "V_720P", "V_EXP7", "V_EXP6", "V_EXP5", "V_EXP4", "V_480P", "V_240P")) {
                val s = list.o(k).s("url"); if (s.isNotEmpty()) return s
            }
            for (k in list.keyList()) { val s = list.o(k).s("url"); if (s.isNotEmpty()) return s }
            return null
        }

        private fun bestMP4(list: JSONObject): String? {
            var best: Pair<String, Int>? = null
            for (key in list.keyList()) {
                val d = list.optJSONObject(key) ?: continue
                val s = d.s("url"); val k = key.uppercase()
                if (s.isEmpty() || k.contains("HLS") || s.endsWith(".m3u8") || !s.contains(".mp4")) continue
                if (k == "V_720P") return s
                if (best == null || d.i("width") > best.second) best = s to d.i("width")
            }
            return best?.first
        }

        /** Rewrites an i.pinimg.com thumbnail URL (…/736x/…) to its full-resolution original (…/originals/…). */
        fun originalize(url: String): String? {
            if (!url.contains("i.pinimg.com")) return null
            val m = Regex("/\\d+x/").find(url) ?: return null
            return url.replaceRange(m.range, "/originals/")
        }

        fun isAdObject(j: JSONObject): Boolean {
            for (k in listOf("is_promoted", "is_promoted_pin", "is_promoted_carousel_pin", "is_promoted_video",
                "is_third_party_ad", "is_active_ad", "is_cpc_ad", "is_downstream_promotion",
                "promoted_is_removable", "promoted_is_lead_ad", "promoted_is_catalog_carousel_ad",
                "promoted_is_max_video", "promoted_is_quiz", "promoted_is_showcase")) {
                if (j.isTrue(k)) return true
            }
            for (k in listOf("pin_promotion_id", "pin_promotion_id_reformatted", "campaign_id_reformatted",
                "ad_destination_url", "ad_group_id", "promoted_android_deep_link")) {
                val v = j.opt(k)
                if (v is String && v.isNotBlank()) return true
            }
            if ((j.optJSONObject("ad_data")?.length() ?: 0) > 0) return true
            if ((j.optJSONObject("promoter")?.length() ?: 0) > 0) return true
            if (j.s("story_type") == "shopping_spotlight") return true
            return false
        }
    }
}

/** One of your boards (or someone's, from a boards search). */
@Immutable
class Board(val j: JSONObject) {
    val id: String = j.s("id")
    val key: String = id.ifEmpty { UUID.randomUUID().toString() }
    val name: String = j.s("name")
    val pinCount: Int = j.i("pin_count")
    val isSecret: Boolean = j.s("privacy") == "secret"
    val owner: String get() = j.o("owner").s("username")

    /** The board's cover picture, trying the shapes Pinterest uses across board objects. */
    val cover: String? = run {
        for (key in listOf("image_cover_hd_url", "image_cover_url")) {
            val s = j.s(key); if (s.isNotEmpty()) return@run s
        }
        val covers = j.o("cover_images")
        for (k in listOf("474x", "236x", "736x", "216x", "200x")) {
            val s = covers.o(k).s("url"); if (s.isNotEmpty()) return@run s
        }
        j.optJSONObject("cover_pin")?.let { Pin.pick(it.o("images"), "474x")?.url }?.let { return@run it }
        Pin.pick(j.o("images"), "474x")?.url
    }

    companion object {
        fun local(id: String, name: String, secret: Boolean) =
            Board(JSONObject().put("id", id).put("name", name).put("privacy", if (secret) "secret" else "public"))
    }
}

/** A person, from a People search. */
@Immutable
class Person(val j: JSONObject) {
    val id: String = j.s("id")
    val username: String = j.s("username")
    val key: String = id.ifEmpty { username.ifEmpty { UUID.randomUUID().toString() } }
    val fullName: String = j.s("full_name").trim().ifEmpty { username }
    val followers: Int = j.i("follower_count")
    val image: String? = run {
        if (j.isTrue("is_default_image")) return@run null
        listOf("image_large_url", "image_xlarge_url", "image_medium_url", "image_small_url")
            .map { j.s(it) }.firstOrNull { it.isNotEmpty() }
    }
}

/** A section of one of your boards. */
@Immutable
class Section(val j: JSONObject) {
    val id: String = j.s("id")
    val title: String = j.s("title").ifEmpty { j.s("name") }
    val pinCount: Int = j.i("pin_count")
}

/** Short counts, Pinterest-style: 1.2k, 3.4M. */
fun compact(n: Int): String = when {
    n >= 1_000_000 -> String.format("%.1fM", n / 1_000_000.0).replace(".0M", "M")
    n >= 1_000 -> String.format("%.1fk", n / 1_000.0).replace(".0k", "k")
    else -> n.toString()
}

fun plural(n: Int, one: String, many: String = one + "s") = "$n ${if (n == 1) one else many}"
