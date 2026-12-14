package app.opalin.data

import android.content.Context

object SearchHistory {
    const val MAX = 20

    fun add(list: List<String>, query: String): List<String> {
        val q = query.trim()
        if (q.isEmpty()) return list
        return (listOf(q) + list.filterNot { it.equals(q, ignoreCase = true) }).take(MAX)
    }

    private fun prefs(c: Context) = c.getSharedPreferences("search", Context.MODE_PRIVATE)
    fun load(c: Context): List<String> = prefs(c).getString("h", "").orEmpty().split('\n').filter { it.isNotBlank() }
    fun save(c: Context, list: List<String>) = prefs(c).edit().putString("h", list.joinToString("\n")).apply()
    fun record(c: Context, q: String) = save(c, add(load(c), q))
    fun clear(c: Context) = save(c, emptyList())
}
