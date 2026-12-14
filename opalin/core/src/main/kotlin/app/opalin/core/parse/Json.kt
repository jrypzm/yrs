package app.opalin.core.parse

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull

/** Small null-safe helpers for walking Innertube's deeply nested JSON. */
internal fun JsonElement?.obj(): JsonObject? = this as? JsonObject
internal fun JsonElement?.arr(): JsonArray? = this as? JsonArray
internal fun JsonElement?.str(): String? = (this as? JsonPrimitive)?.contentOrNull

internal fun JsonElement?.at(vararg path: Any): JsonElement? {
    var cur = this
    for (p in path) {
        cur = when (p) {
            is String -> cur.obj()?.get(p)
            is Int -> cur.arr()?.getOrNull(p)
            else -> null
        } ?: return null
    }
    return cur
}

/** Reads `{simpleText}`, `{runs:[{text}]}` or `{content}` text shapes. */
internal fun JsonElement?.text(): String? {
    val o = obj() ?: return str()
    o["simpleText"].str()?.let { return it }
    o["content"].str()?.let { return it }
    o["runs"].arr()?.let { runs -> return runs.joinToString("") { it.obj()?.get("text").str().orEmpty() }.ifEmpty { null } }
    return null
}

/** Depth-first visit of every object in the tree. */
internal fun JsonElement.walk(visit: (JsonObject) -> Boolean) {
    when (this) {
        is JsonObject -> if (visit(this)) values.forEach { it.walk(visit) }
        is JsonArray -> forEach { it.walk(visit) }
        else -> Unit
    }
}

internal fun JsonElement.findFirst(key: String): JsonElement? {
    var found: JsonElement? = null
    walk { o ->
        if (found != null) return@walk false
        o[key]?.let { found = it; return@walk false }
        true
    }
    return found
}

/** Best thumbnail URL from `{thumbnails:[...]}` or `{sources:[...]}`, normalised to https. */
internal fun JsonElement?.bestThumb(): String? {
    val list = (this.at("thumbnails") ?: this.at("sources")).arr() ?: return null
    val url = list.maxByOrNull { it.at("width").str()?.toIntOrNull() ?: 0 }.at("url").str() ?: return null
    return if (url.startsWith("//")) "https:$url" else url
}
