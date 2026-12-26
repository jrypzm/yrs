// Pearl. Tidy names, on screen only: the files and their tags are never changed.
package com.dn0ne.player.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

object Names {
    /** Follows the "Clean song names" switch. */
    var clean by mutableStateOf(true)

    private val official = Regex("""\s*[(\[]\s*official(\s+(music|lyrics?|audio|video|hd|4k|visuali[sz]er))*\s*[)\]]""", RegexOption.IGNORE_CASE)
    private val dash = Regex("""\s+[-–—]\s+""")
    private val space = Regex("""\s{2,}""")

    // a list asks for the same names again and again while it scrolls
    private val titles = java.util.concurrent.ConcurrentHashMap<String, String>()

    fun title(raw: String, artist: String?): String = titles.getOrPut("$raw\u0000$artist") { tidy(raw, artist) }

    /** Few rules, all careful: when one of them would leave nothing, the name stays as it was. */
    private fun tidy(raw: String, artist: String?): String {
        var s = raw.replace(official, "").trim().ifEmpty { return raw }
        val who = artist?.let(::artist)
        // "Tame Impala - Elephant" by Tame Impala is just "Elephant"; "X - X - Song" says X once
        while (true) {
            val cut = dash.find(s) ?: break
            val first = s.substring(0, cut.range.first)
            val rest = s.substring(cut.range.last + 1)
            val again = dash.find(rest)?.let { rest.substring(0, it.range.first) }
            if (rest.isBlank() || !(first.equals(who, true) || first.equals(artist, true) || first.equals(again, true))) break
            s = rest
        }
        return quotes(s.replace(dash, " – ").replace(space, " "))
    }

    /** "SonySoundtracksVEVO" and "Sade - Topic" are channel names, not artists. */
    fun artist(raw: String): String {
        val s = raw.removeSuffix(" - Topic").let { if (it.length > 5) it.removeSuffix("VEVO") else it }.trim()
        return s.ifEmpty { raw }
    }

    /** Straight quotes become the ones a printer would use. */
    private fun quotes(s: String): String {
        if ('"' !in s && '\'' !in s) return s
        val out = StringBuilder(s.length)
        s.forEachIndexed { i, c ->
            val opens = i == 0 || s[i - 1].isWhitespace() || s[i - 1] in "([{–—-/"
            out.append(
                when (c) {
                    '"' -> if (opens) '“' else '”'
                    '\'' -> '’'
                    else -> c
                }
            )
        }
        return out.toString()
    }
}
