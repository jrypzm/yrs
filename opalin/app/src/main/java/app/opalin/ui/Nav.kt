package app.opalin.ui

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

enum class Tab(val label: String) { HOME("Home"), SHORTS("Shorts"), SUBSCRIPTIONS("Subscriptions"), LIBRARY("Library") }

sealed interface Screen {
    data class Root(val tab: Tab) : Screen
    data object Search : Screen
    data class SearchResults(val query: String) : Screen
    data class Channel(val id: String) : Screen
    data class Playlist(val id: String, val title: String? = null) : Screen
    data object History : Screen
    data object WatchLater : Screen
    data object Downloads : Screen
    data object Settings : Screen
    data object SignIn : Screen
    data object About : Screen
}

/** One back stack per tab, like the official app; reselecting a tab returns to its root. */
class NavState(private val startTab: Tab) {
    var tab by mutableStateOf(startTab)
        private set
    private val stacks = Tab.entries.associateWith { mutableListOf<Screen>(Screen.Root(it)) }
    private var version by mutableStateOf(0)

    val current: Screen get() { version; return stacks.getValue(tab).last() }
    val depth: Int get() { version; return stacks.getValue(tab).size }

    fun push(s: Screen) {
        stacks.getValue(tab).add(s)
        version++
    }

    fun select(t: Tab) {
        if (t == tab) {
            val st = stacks.getValue(t)
            while (st.size > 1) st.removeAt(st.lastIndex)
        }
        tab = t
        version++
    }

    /** False when there is nothing left to go back to inside the app. */
    fun pop(): Boolean {
        val st = stacks.getValue(tab)
        if (st.size > 1) {
            st.removeAt(st.lastIndex)
            version++
            return true
        }
        if (tab != startTab) {
            tab = startTab
            version++
            return true
        }
        return false
    }
}
