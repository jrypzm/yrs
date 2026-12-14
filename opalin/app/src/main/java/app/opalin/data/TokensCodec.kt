package app.opalin.data

import app.opalin.core.auth.Tokens
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import kotlinx.serialization.json.put

/** Tokens ⇄ JSON text (encrypted separately by KeystoreTokenStore). */
object TokensCodec {
    fun encode(t: Tokens): String = buildJsonObject {
        put("a", t.access)
        put("r", t.refresh)
        put("e", t.expiresAtMs)
    }.toString()

    fun decode(s: String): Tokens? = runCatching {
        val o = Json.parseToJsonElement(s).jsonObject
        Tokens(o["a"]!!.jsonPrimitive.content, o["r"]!!.jsonPrimitive.content, o["e"]!!.jsonPrimitive.long)
    }.getOrNull()
}
