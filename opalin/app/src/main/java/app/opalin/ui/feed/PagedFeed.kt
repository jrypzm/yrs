package app.opalin.ui.feed

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import app.opalin.core.model.Chip
import app.opalin.core.model.FeedPage
import app.opalin.core.model.Shelf
import app.opalin.core.model.VideoItem
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.launch

/** Infinite-scroll state for any feed: first page, more at the end, retry on failure. */
class PagedFeed(private val scope: CoroutineScope, private val load: suspend (String?) -> FeedPage) {
    var shelves by mutableStateOf<List<Shelf>>(emptyList()); private set
    var chips by mutableStateOf<List<Chip>>(emptyList()); private set
    var loading by mutableStateOf(false); private set
    var refreshing by mutableStateOf(false); private set
    var error by mutableStateOf<String?>(null); private set
    var loadedOnce by mutableStateOf(false); private set
    private var next: String? = null
    private var job: Job? = null

    val items: List<VideoItem> get() = shelves.flatMap { it.items }
    val canLoadMore: Boolean get() = next != null && error == null

    fun refresh() {
        job?.cancel()
        refreshing = loadedOnce
        fetch(null, replace = true)
    }

    fun loadMore() {
        if (loading || !canLoadMore) return
        fetch(next, replace = false)
    }

    fun retry() {
        val replace = !loadedOnce
        error = null
        fetch(if (replace) null else next, replace)
    }

    private fun fetch(token: String?, replace: Boolean) {
        loading = true
        job = scope.launch {
            try {
                val p = load(token)
                val seen = if (replace) emptySet() else items.map { it.id }.toSet()
                val fresh = p.shelves.map { s -> s.copy(items = s.items.filter { it.id !in seen }) }.filter { it.items.isNotEmpty() }
                shelves = if (replace) fresh else mergeShelves(shelves, fresh)
                if (replace || chips.isEmpty()) chips = p.chips.ifEmpty { chips }
                next = p.next
                error = null
                loadedOnce = true
            } catch (e: kotlinx.coroutines.CancellationException) {
                throw e
            } catch (e: Exception) {
                error = e.message ?: "Couldn't load. Check your connection."
            } finally {
                loading = false
                refreshing = false
            }
        }
    }

    /** Untitled continuation shelves join the last untitled shelf, so a flat list stays flat. */
    private fun mergeShelves(old: List<Shelf>, add: List<Shelf>): List<Shelf> {
        val out = old.toMutableList()
        for (s in add) {
            val last = out.lastOrNull()
            if (s.title == null && last != null && last.title == null) out[out.lastIndex] = last.copy(items = last.items + s.items)
            else out += s
        }
        return out
    }
}
