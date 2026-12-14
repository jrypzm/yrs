package app.opalin.core.extra

import app.opalin.core.model.FeedPage
import app.opalin.core.model.VideoItem

data class FilterSettings(
    val hideShorts: Boolean = false,
    /** Channel ids (UC…) or channel names, matched case-insensitively. */
    val blockedChannels: Set<String> = emptySet(),
    val keywords: Set<String> = emptySet(),
) {
    fun allows(v: VideoItem): Boolean {
        if (hideShorts && v.isShort) return false
        val blocked = blockedChannels.map { it.lowercase() }
        if (v.channelId?.lowercase() in blocked || (v.channel.isNotBlank() && v.channel.lowercase() in blocked)) return false
        val title = v.title.lowercase()
        return keywords.none { it.isNotBlank() && title.contains(it.lowercase()) }
    }
}

fun FeedPage.filtered(f: FilterSettings): FeedPage =
    copy(shelves = shelves.map { it.copy(items = it.items.filter(f::allows)) }.filter { it.items.isNotEmpty() })

/**
 * Loads a page and keeps following continuations (up to 3 extra) while filtering leaves it
 * empty, so a feed full of Shorts never shows up blank.
 */
suspend fun filteredPage(load: suspend (String?) -> FeedPage, f: FilterSettings, token: String?): FeedPage {
    var page = load(token).filtered(f)
    var hops = 0
    while (page.items.isEmpty() && page.next != null && hops < 3) {
        val more = load(page.next).filtered(f)
        page = more.copy(chips = page.chips.ifEmpty { more.chips })
        hops++
    }
    return page
}
