// The two-column grid of pins (more columns when the phone is unfolded or turned sideways). Each picture
// is a small thumbnail sized to its column; more pins load as you near the end. Long-press a pin for its
// menu, or "Select" to tick many and act on them at once.

package app.yrs.pins

import android.content.Context
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInVertically
import androidx.compose.animation.slideOutVertically
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.staggeredgrid.LazyStaggeredGridScope
import androidx.compose.foundation.lazy.staggeredgrid.LazyStaggeredGridState
import androidx.compose.foundation.lazy.staggeredgrid.LazyVerticalStaggeredGrid
import androidx.compose.foundation.lazy.staggeredgrid.StaggeredGridCells
import androidx.compose.foundation.lazy.staggeredgrid.StaggeredGridItemSpan
import androidx.compose.foundation.lazy.staggeredgrid.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Download
import androidx.compose.material.icons.filled.DriveFileMove
import androidx.compose.material.icons.filled.LibraryAdd
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil3.compose.AsyncImage
import androidx.compose.foundation.lazy.layout.LazyLayoutCacheWindow
import coil3.SingletonImageLoader
import coil3.decode.BlackholeDecoder
import coil3.request.CachePolicy
import coil3.request.ImageRequest
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.async
import kotlinx.coroutines.withContext
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/** Scope for a screen's own loading; lives as long as the screen object. */
fun screenScope() = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

/**
 * A paged list from Pinterest (pins, boards or people), loaded a page at a time with its bookmark.
 * The list and its scroll position live here, on the screen object, so going back to a screen is instant.
 */
open class Paged<T>(private val emptyNote: String, private val fetch: suspend (String?) -> Page<T>, private val key: (T) -> String) {
    val items = mutableStateListOf<T>()
    var note by mutableStateOf<String?>("Loading…")
    var refreshing by mutableStateOf(false)
    var more = true; private set
    private var loading = false
    private var bookmark: String? = null
    private var generation = 0
    private var empty = 0          // pages in a row that brought nothing new; after a few, stop asking
    private var started = false
    protected val scope = screenScope()
    /** The page after the last one shown, already on its way (fetched as soon as the previous page lands). */
    private var ahead: Deferred<Page<T>>? = null
    private var aheadFor: String? = null
    /** The items on screen came from the on-phone copy of the last visit, not from Pinterest yet. */
    private var fromCache = false

    fun start() {
        if (started) return
        started = true
        reload()
        // meanwhile, show what this screen had last time (read off the main thread) if Pinterest hasn't answered yet
        scope.launch {
            val saved = withContext(Dispatchers.IO) { runCatching { restore() }.getOrNull() }
            if (!saved.isNullOrEmpty() && items.isEmpty() && generation == 1) {
                items.addAll(saved); fromCache = true; note = null
                Diag.mark("first pins on screen (saved copy)")
            }
        }
    }

    fun reload(pulled: Boolean = false) {
        generation++; bookmark = null; more = true; loading = false; empty = 0
        ahead?.cancel(); ahead = null; aheadFor = null
        if (pulled) refreshing = true
        load(first = true)
    }

    /** The on-phone copy of this screen's first page, if it keeps one. */
    protected open fun restore(): List<T>? = null
    protected open fun keep(first: List<T>) {}
    /** Whether the list is scrolled to the top (so swapping the saved copy for fresh pins won't jump under you). */
    protected open fun atTop(): Boolean = true
    /** A page fetched ahead of need: a chance to warm its pictures. */
    protected open fun prefetched(page: List<T>) {}

    fun loadMore() = load(first = false)

    private fun load(first: Boolean) {
        if (!more || loading) return
        loading = true
        if (items.isEmpty()) note = "Loading…"
        val gen = generation
        scope.launch {
            try {
                val want = if (first) null else bookmark
                val early = ahead?.takeIf { !first && aheadFor == want }
                ahead = null; aheadFor = null
                val p = early?.let { runCatching { it.await() }.getOrNull() } ?: fetch(want)
                if (gen != generation) return@launch
                // the saved copy is on screen: swap it for fresh pins only if you haven't scrolled, else add below
                val replace = first && (!fromCache || atTop())
                val seen = if (replace) HashSet() else items.mapTo(HashSet()) { key(it) }
                val fresh = p.items.filter { seen.add(key(it)) }
                if (replace) items.clear()
                items.addAll(fresh)
                if (first) {
                    fromCache = false
                    Diag.mark("first pins on screen")
                    val firstPage = p.items
                    scope.launch(Dispatchers.IO) { runCatching { keep(firstPage) } }
                }
                empty = if (fresh.isEmpty()) empty + 1 else 0
                bookmark = p.next
                more = p.next != null && empty < 3
                note = if (items.isEmpty()) (if (more) "Loading…" else emptyNote) else null
                // ask for the next page now, so scrolling never waits on Pinterest
                val nb = p.next
                if (more && nb != null) {
                    aheadFor = nb
                    ahead = scope.async { fetch(nb).also { pg -> if (gen == generation) prefetched(pg.items) } }
                }
                onLoaded()
            } catch (e: Exception) {
                if (gen != generation) return@launch
                if (e is kotlinx.coroutines.CancellationException) throw e
                if (first && !fromCache) items.clear()
                more = false
                note = if (items.isEmpty()) offlineMessage(e) else null
            } finally {
                if (gen == generation) { loading = false; refreshing = false }
            }
        }
    }

    protected open fun onLoaded() {}

    fun drop(match: (T) -> Boolean) {
        items.removeAll(match)
        if (items.isEmpty() && !more) note = emptyNote
    }
}

/** How a grid treats long-press edits: only your own boards and saved pins can remove (and move) pins. */
enum class FeedKind(val editLabel: String?, val allowsMove: Boolean) {
    Plain(null, false),
    Home(null, false),
    Board("Remove from board", true),
    Saved("Unsave", false),
}

/** A grid of pins plus its multi-select state. */
class Feed(val kind: FeedKind, private val cacheName: String? = null, fetch: suspend (String?) -> Page<Pin>) :
    Paged<Pin>("Nothing here.", fetch, { it.key }) {
    val grid = LazyStaggeredGridState()

    override fun restore(): List<Pin>? = cacheName?.let { FeedCache.read(it) }
    override fun keep(first: List<Pin>) { cacheName?.let { FeedCache.write(it, first) } }
    override fun atTop(): Boolean = grid.firstVisibleItemIndex == 0 && grid.firstVisibleItemScrollOffset < 40
    override fun prefetched(page: List<Pin>) = Prefetch.thumbs(page)
    var selecting by mutableStateOf(false); private set
    val chosen = mutableStateMapOf<String, Unit>()
    private var bulk: Job? = null

    fun begin(with: Pin) { chosen.clear(); chosen[with.key] = Unit; selecting = true }
    fun end() { selecting = false; chosen.clear() }
    fun toggle(p: Pin) { if (chosen.containsKey(p.key)) chosen.remove(p.key) else chosen[p.key] = Unit }
    val allChosen: Boolean get() = items.isNotEmpty() && items.all { chosen.containsKey(it.key) }
    fun toggleAll() { if (allChosen) chosen.clear() else items.forEach { chosen[it.key] = Unit } }
    /** The ticked pins, in grid order however far you've scrolled. */
    fun selected(): List<Pin> = items.filter { chosen.containsKey(it.key) }

    // ---- one pin, from its long-press menu

    fun remove(p: Pin) {
        val label = kind.editLabel ?: return
        Dialogs.confirm("$label?", null, label) {
            scope.launch {
                try { Pinterest.deletePin(p.id); drop { it.key == p.key } }
                catch (e: Exception) { Toasts.show("Couldn't remove — ${offlineMessage(e)}") }
            }
        }
    }

    fun move(p: Pin) = Dialogs.pickBoard("Move to a board") { b ->
        scope.launch {
            try { Pinterest.movePin(p.id, b.id); drop { it.key == p.key }; Toasts.show("Moved to ${b.name}.") }
            catch (e: Exception) { Toasts.show("Couldn't move — ${offlineMessage(e)}") }
        }
    }

    // ---- many pins at once

    fun bulkRemove() {
        val list = selected(); if (list.isEmpty()) return
        val label = kind.editLabel ?: "Remove"
        Dialogs.confirm("$label ${plural(list.size, "pin")}?", null, label) {
            runBulk(list, "removed") { Pinterest.deletePin(it.id) }
        }
    }

    fun bulkMove() {
        val list = selected(); if (list.isEmpty()) return
        Dialogs.pickBoard("Move ${list.size} to…") { b -> runBulk(list, "moved") { Pinterest.movePin(it.id, b.id) } }
    }

    fun bulkSaveToBoard() {
        val list = selected(); if (list.isEmpty()) return
        Dialogs.pickBoard("Save ${list.size} to…") { b ->
            val d = Dialogs.progress("Saving to ${b.name}") { bulk?.cancel() }
            bulk = scope.launch {
                var ok = 0; var fail = 0
                try {
                    list.forEachIndexed { i, p ->
                        d.message = "${i + 1} of ${list.size}"; d.fraction = (i + 1f) / list.size
                        try { Pinterest.save(p.id, b.id); ok++ } catch (e: Exception) { if (e is kotlinx.coroutines.CancellationException) throw e; fail++ }
                        delay(80)   // gentle on Pinterest
                    }
                } finally {
                    Dialogs.dismiss(d); end()
                    Toasts.show("Saved $ok to ${b.name}." + if (fail > 0) " $fail couldn’t be saved." else "")
                }
            }
        }
    }

    fun bulkSaveToGallery(ctx: Context) {
        val list = selected(); if (list.isEmpty()) return
        startDownload { DownloadWorker.pins(ctx, list, plural(list.size, "pin")) }
        end()
    }

    /** One at a time (gentle on Pinterest), dropping each pin from the grid as it succeeds. */
    private fun runBulk(list: List<Pin>, verb: String, action: suspend (Pin) -> Unit) {
        val d = Dialogs.progress("Working…") { bulk?.cancel() }
        bulk = scope.launch {
            var ok = 0; var fail = 0
            try {
                list.forEachIndexed { i, p ->
                    d.message = "${i + 1} of ${list.size}"; d.fraction = (i + 1f) / list.size
                    try { action(p); ok++; drop { it.key == p.key } }
                    catch (e: Exception) { if (e is kotlinx.coroutines.CancellationException) throw e; fail++ }
                    delay(80)
                }
            } finally {
                Dialogs.dismiss(d); end()
                Toasts.show("$ok $verb." + if (fail > 0) " $fail couldn’t be done." else "")
            }
        }
    }
}

/** The long-press menu for one pin. */
fun pinMenu(ctx: Context, feed: Feed, p: Pin) {
    val items = buildList {
        add(SheetItem(if (p.isVideo) "Save video to Gallery" else "Save to Gallery", Icons.Filled.Download) { PinSaver.save(ctx, p) })
        if (Account.signedIn) add(SheetItem("Save to board…", Icons.Filled.LibraryAdd) { saveToBoard(p) })
        add(SheetItem("Select", Icons.Filled.CheckCircle) { feed.begin(p) })
        if (feed.kind.allowsMove) add(SheetItem("Move to another board…", Icons.Filled.DriveFileMove) { feed.move(p) })
        feed.kind.editLabel?.let { add(SheetItem(it, Icons.Filled.Delete, destructive = true) { feed.remove(p) }) }
    }
    Dialogs.sheet(p.title.ifEmpty { null }, items)
}

/** Repin onto a board you pick. */
fun saveToBoard(p: Pin) = Dialogs.pickBoard("Save to a board") { b ->
    appScope.launch {
        try { Pinterest.save(p.id, b.id); Toasts.show("Saved to ${b.name}.") }
        catch (e: Exception) { Toasts.show("Couldn't save — ${offlineMessage(e)}") }
    }
}

/**
 * A screen of pins: the top bar (which becomes the selection bar in multi-select), the grid, and the
 * bulk-action bar at the bottom while selecting.
 */
@Composable
fun FeedScreen(
    title: String, feed: Feed, nav: Nav,
    actions: @Composable androidx.compose.foundation.layout.RowScope.() -> Unit = {},
    header: (LazyStaggeredGridScope.() -> Unit)? = null,
    showBar: Boolean = true,
) {
    val ctx = LocalContext.current
    LaunchedEffect(feed) { feed.start() }
    BackHandler(enabled = feed.selecting) { feed.end() }
    Column(Modifier.fillMaxSize().background(Style.bg)) {
        if (feed.selecting) {
            val n = feed.chosen.size
            TopBar(if (n == 0) "Select pins" else "$n selected", left = {
                TextAction(if (feed.allChosen) "Select none" else "Select all") { feed.toggleAll() }
            }) { TextAction("Done", Style.accent) { feed.end() } }
        } else if (showBar) TopBar(title, nav, actions = actions)
        Box(Modifier.weight(1f)) {
            PinGrid(feed, nav, header)
        }
        AnimatedVisibility(feed.selecting, enter = slideInVertically { it } + fadeIn(), exit = slideOutVertically { it } + fadeOut()) {
            val on = feed.chosen.isNotEmpty()
            Row(Modifier.fillMaxWidth().background(Color(0xFF111111)).navigationBarsPadding().padding(horizontal = 8.dp, vertical = 6.dp),
                horizontalArrangement = Arrangement.SpaceEvenly, verticalAlignment = Alignment.CenterVertically) {
                if (feed.kind.editLabel != null) IconButton(onClick = { feed.bulkRemove() }, enabled = on) {
                    Icon(Icons.Filled.Delete, feed.kind.editLabel, tint = if (on) Style.accent else Style.dim)
                }
                TextAction("Save to Gallery", Style.accent, on) { feed.bulkSaveToGallery(ctx) }
                if (Account.signedIn) TextAction("Save to board", Style.accent, on) { feed.bulkSaveToBoard() }
                if (feed.kind.allowsMove) IconButton(onClick = { feed.bulkMove() }, enabled = on) {
                    Icon(Icons.Filled.DriveFileMove, "Move", tint = if (on) Style.accent else Style.dim)
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun PinGrid(feed: Feed, nav: Nav, header: (LazyStaggeredGridScope.() -> Unit)? = null) {
    val ctx = LocalContext.current
    val view = LocalView.current
    // keep loading as you near the end, and keep going while a short first page leaves the screen unfilled
    LaunchedEffect(feed) {
        snapshotFlow {
            val info = feed.grid.layoutInfo
            val last = info.visibleItemsInfo.lastOrNull()?.index ?: -1
            (last >= info.totalItemsCount - 12) to feed.items.size
        }.distinctUntilChanged().collect { (nearEnd, _) -> if (nearEnd && feed.items.isNotEmpty()) feed.loadMore() }
    }
    PullToRefreshBox(isRefreshing = feed.refreshing, onRefresh = { feed.reload(pulled = true) }, modifier = Modifier.fillMaxSize()) {
        LazyVerticalStaggeredGrid(
            columns = StaggeredGridCells.Adaptive(165.dp),
            state = feed.grid,
            // compose (and so start loading) a full screen ahead and keep half a screen behind
            cacheWindow = LazyLayoutCacheWindow(aheadFraction = 1f, behindFraction = 0.5f),
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(start = 10.dp, end = 10.dp, top = 10.dp, bottom = 120.dp),
            verticalItemSpacing = 10.dp,
            horizontalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            header?.invoke(this)
            items(feed.items, key = { it.key }, contentType = { "pin" }) { p ->
                PinTile(p, selectable = feed.selecting, chosen = feed.chosen.containsKey(p.key),
                    onClick = { if (feed.selecting) { Haptic.tick(view); feed.toggle(p) } else nav.push(PinRoute(p)) },
                    onLongClick = { Haptic.long(view); if (feed.selecting) feed.toggle(p) else pinMenu(ctx, feed, p) })
            }
        }
        feed.note?.let { n ->
            if (feed.items.isEmpty()) Text(n, color = Style.dim, style = type(15), textAlign = TextAlign.Center,
                modifier = Modifier.align(if (header == null) Alignment.Center else Alignment.BottomCenter).padding(32.dp))
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun PinTile(p: Pin, selectable: Boolean, chosen: Boolean, onClick: () -> Unit, onLongClick: () -> Unit) {
    Box(Modifier.fillMaxWidth().aspectRatio(1f / p.tileRatio).clip16().background(Color(p.color))
        .combinedClickable(onClick = onClick, onLongClick = onLongClick)) {
        AsyncImage(model = p.thumb?.url, contentDescription = p.title.ifEmpty { null }, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
        if (p.isVideo) {
            Box(Modifier.align(Alignment.BottomStart).padding(8.dp).size(26.dp).background(Color(0x80000000), CircleShape), contentAlignment = Alignment.Center) {
                Icon(Icons.Filled.PlayArrow, "Video", tint = Color.White, modifier = Modifier.size(17.dp))
            }
        }
        if (selectable && chosen) {
            Box(Modifier.fillMaxSize().background(Color(0x59000000)))
            Box(Modifier.align(Alignment.TopEnd).padding(8.dp).size(28.dp).background(Style.accent, CircleShape), contentAlignment = Alignment.Center) {
                Icon(Icons.Filled.Check, "Selected", tint = Color.White, modifier = Modifier.size(18.dp))
            }
        } else if (selectable) {
            Box(Modifier.align(Alignment.TopEnd).padding(8.dp).size(28.dp).background(Color(0x40000000), CircleShape)
                .padding(2.dp).background(Color.Transparent, CircleShape))
        }
    }
}

/** A full-width band above the grid (a pin's own picture and details). */
fun LazyStaggeredGridScope.fullWidth(key: String, content: @Composable () -> Unit) =
    item(key = key, span = StaggeredGridItemSpan.FullLine, contentType = "header") { content() }

// ---------------------------------------------------------------- the grid screens

/** Any grid of pins with a title: Home, a board, a person's pins, "More ideas", a section. */
class FeedRoute(val title: String, val kind: FeedKind = FeedKind.Plain, cacheName: String? = null,
                val fetch: suspend (String?) -> Page<Pin>) : Route() {
    val feed = Feed(kind, cacheName, fetch)
    @Composable override fun Content(nav: Nav) { FeedScreen(title, feed, nav) }
}

/** The first page of Home and your pins, kept on the phone so opening the app shows pins instantly. */
object FeedCache {
    private fun file(name: String) = app.cacheDir.resolve("feeds").apply { mkdirs() }.resolve("$name.json")
    fun read(name: String): List<Pin>? {
        val f = file(name); if (!f.exists()) return null
        val a = org.json.JSONArray(f.readText())
        return (0 until a.length()).mapNotNull { a.optJSONObject(it)?.let { j -> Pin(j) } }.filter { it.thumb != null }
    }
    fun write(name: String, pins: List<Pin>) {
        if (pins.isEmpty()) return
        val a = org.json.JSONArray(); pins.take(50).forEach { a.put(it.j) }
        val f = file(name); val tmp = java.io.File(f.path + ".tmp")
        tmp.writeText(a.toString()); tmp.renameTo(f)
    }
    fun clear() { runCatching { app.cacheDir.resolve("feeds").deleteRecursively() } }
}

/** Pictures for pins you're about to scroll to: downloaded into the disk cache, decoded only when shown. */
object Prefetch {
    fun thumbs(pins: List<Pin>) {
        val loader = SingletonImageLoader.get(app)
        for (p in pins) {
            val url = p.thumb?.url ?: continue
            loader.enqueue(ImageRequest.Builder(app).data(url)
                .memoryCachePolicy(CachePolicy.DISABLED)
                .decoderFactory(BlackholeDecoder.Factory())
                .build())
        }
    }
}
