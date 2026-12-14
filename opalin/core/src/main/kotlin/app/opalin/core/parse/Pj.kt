package app.opalin.core.parse

import kotlinx.serialization.json.JsonElement

/** Public facade over the internal JSON helpers for other core packages. */
object Pj {
    fun at(e: JsonElement?, vararg path: Any): JsonElement? = e.at(*path)
    fun str(e: JsonElement?, vararg path: Any): String? = e.at(*path).str()
    fun text(e: JsonElement?): String? = e.text()
    fun list(e: JsonElement?, key: String): List<JsonElement> = e.at(key).arr().orEmpty()
}
