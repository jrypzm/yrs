// The screens: welcome and sign-in, search and its results, one pin, pictures full screen, the video
// player, your boards (with merge, duplicates, sections) and your own pins.

package app.yrs.pins

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Bitmap
import android.webkit.CookieManager
import android.webkit.WebView
import kotlinx.coroutines.delay
import android.webkit.WebResourceError
import android.webkit.WebResourceRequest
import android.webkit.WebViewClient
import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.Orientation
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.calculatePan
import androidx.compose.foundation.gestures.calculateZoom
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.draggable
import androidx.compose.foundation.gestures.rememberDraggableState
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyGridState
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.Cancel
import androidx.compose.material.icons.filled.Info
import androidx.compose.material.icons.filled.BatteryChargingFull
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Download
import androidx.compose.material.icons.filled.Edit
import androidx.compose.material.icons.filled.GridView
import androidx.compose.material.icons.filled.History
import androidx.compose.material.icons.filled.LibraryAdd
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.LockOpen
import androidx.compose.material.icons.filled.Logout
import androidx.compose.material.icons.filled.Merge
import androidx.compose.material.icons.filled.MoreHoriz
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChanged
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import androidx.media3.common.MediaItem
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.ui.PlayerView
import coil3.compose.AsyncImage
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext
import kotlin.math.abs

// ---------------------------------------------------------------- shared bits

/** The rounded search field used on Welcome and Search. */
@Composable
fun SearchField(initial: String = "", autofocus: Boolean = false, modifier: Modifier = Modifier, onSearch: (String) -> Unit) {
    var text by remember { mutableStateOf(initial) }
    val focus = remember { FocusRequester() }
    val fm = LocalFocusManager.current
    if (autofocus) LaunchedEffect(Unit) { focus.requestFocus() }
    // a slim iOS-style search field: 46 dp tall, softly rounded, the magnifier and placeholder in grey
    androidx.compose.foundation.text.BasicTextField(
        value = text, onValueChange = { text = it }, singleLine = true,
        textStyle = T.body.copy(color = Color.White),
        cursorBrush = androidx.compose.ui.graphics.SolidColor(Style.accent),
        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search, autoCorrectEnabled = false),
        keyboardActions = KeyboardActions(onSearch = {
            val q = text.trim(); if (q.isNotEmpty()) { fm.clearFocus(); Recent.add(q); onSearch(q) }
        }),
        modifier = modifier.fillMaxWidth().height(46.dp).focusRequester(focus),
        decorationBox = { field ->
            Row(Modifier.fillMaxSize().background(Style.card, RoundedCornerShape(14.dp)).padding(horizontal = 12.dp),
                verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Filled.Search, null, tint = Style.dim, modifier = Modifier.size(21.dp))
                Spacer(Modifier.width(8.dp))
                Box(Modifier.weight(1f)) {
                    if (text.isEmpty()) Text("Search Pinterest", color = Style.dim, style = T.body)
                    field()
                }
                if (text.isNotEmpty()) Icon(Icons.Filled.Cancel, "Clear", tint = Style.dim,
                    modifier = Modifier.size(19.dp).clip16().clickable { text = "" })
            }
        },
    )
}

@Composable
private fun Note(text: String?, modifier: Modifier = Modifier) {
    if (text != null) Text(text, color = Style.dim, style = type(15), textAlign = TextAlign.Center, modifier = modifier.padding(32.dp))
}

/** Calls `more` as the user nears the end of a lazy grid or list. */
@Composable
private fun PageAtEnd(key: Any, lastVisible: () -> Int, total: () -> Int, more: () -> Unit) {
    LaunchedEffect(key) {
        snapshotFlow { lastVisible() >= total() - 6 && total() > 0 }.distinctUntilChanged().collect { if (it) more() }
    }
}

// ---------------------------------------------------------------- welcome and sign-in

/** Signed out: a clean welcome with search and a sign-in button. */
class WelcomeRoute : Route() {
    @Composable override fun Content(nav: Nav) {
        val fm = LocalFocusManager.current
        BoxWithConstraints(Modifier.fillMaxSize().background(Style.bg).pointerInput(Unit) { detectTapGestures { fm.clearFocus() } }) {
            // the block sits a little above centre, which reads as more composed than dead-centre
            Column(Modifier.fillMaxWidth().padding(top = maxHeight * 0.30f).padding(horizontal = 28.dp).imePadding(),
                horizontalAlignment = Alignment.CenterHorizontally) {
                Text("pins.", color = Color.White, style = type(72, FontWeight.Black).copy(letterSpacing = (-0.045).em),
                    modifier = Modifier.pointerInput(Unit) { detectTapGestures(onLongPress = { nav.push(DiagnosticsRoute()) }) })
                Spacer(Modifier.height(6.dp))
                Text("Find ideas. Save what you love.", color = Style.dim, style = T.body, textAlign = TextAlign.Center)
                Spacer(Modifier.height(36.dp))
                SearchField(modifier = Modifier.widthIn(max = 520.dp)) { nav.push(SearchResultsRoute(it, 0)) }
                Spacer(Modifier.height(14.dp))
                Box(Modifier.widthIn(max = 520.dp).fillMaxWidth().height(52.dp).background(Style.accent, RoundedCornerShape(14.dp)).clip16()
                    .clickable { nav.push(LoginRoute()) }, contentAlignment = Alignment.Center) {
                    Text("Sign in", color = Color.White, style = T.headline)
                }
                Spacer(Modifier.height(18.dp))
                Text("Trouble signing in? Diagnostics", color = Style.dim2, style = T.footnote,
                    modifier = Modifier.clip16().clickable { nav.push(DiagnosticsRoute()) }.padding(8.dp))
            }
        }
    }
}

/** Pinterest's own sign-in page. Your password goes only to Pinterest; this app keeps no copy. */
class LoginRoute : Route() {
    override val fullScreen = true
    @SuppressLint("SetJavaScriptEnabled")
    @Composable override fun Content(nav: Nav) {
        var web by remember { mutableStateOf<WebView?>(null) }
        var loading by remember { mutableStateOf(true) }
        BackHandler(enabled = web?.canGoBack() == true) { web?.goBack() }
        DisposableEffect(Unit) { onDispose { web?.apply { stopLoading(); destroy() }; CookieManager.getInstance().flush() } }
        // Pinterest's sign-in is a single-page app: after you sign in it often changes the page without a new
        // page load, so waiting for "page finished" can miss it. Check the cookie twice a second instead.
        LaunchedEffect(Unit) {
            Diag.log("Sign-in page opened")
            while (true) {
                delay(500)
                web?.url?.let { Account.adoptFrom(it) }
                if (Account.refresh()) { Diag.log("Signed in from the sign-in page"); break }
            }
        }
        Column(Modifier.fillMaxSize().background(Style.bg)) {
            TopBar("Sign in to Pinterest", left = { TextAction("Cancel") { nav.pop() } }) {
                TextAction("Done", Style.accent) {
                    web?.url?.let { Account.adoptFrom(it) }
                    CookieManager.getInstance().flush()
                    if (!Account.refresh()) {
                        Diag.log("Done tapped but no sign-in cookie yet (page: ${web?.url?.let { hostPath(it) }})")
                        Dialogs.show(Dlg.Confirm("Not signed in yet", "Sign in with your email and password on the page first, then tap Done.", "OK", destructive = false) {})
                    }
                }
            }
            Text("Sign in with your email and password.", color = Style.dim, style = T.footnote,
                modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp))
            Box(Modifier.weight(1f)) {
                AndroidView(factory = { ctx ->
                    WebView(ctx).apply {
                        settings.javaScriptEnabled = true
                        settings.domStorageEnabled = true
                        CookieManager.getInstance().setAcceptCookie(true)
                        CookieManager.getInstance().setAcceptThirdPartyCookies(this, true)
                        webViewClient = object : WebViewClient() {
                            override fun onPageStarted(view: WebView?, url: String?, favicon: Bitmap?) {
                                loading = true
                                url?.let { Diag.log("Sign-in page: ${hostPath(it)}") }
                            }
                            override fun onPageFinished(view: WebView?, url: String?) {
                                loading = false
                                CookieManager.getInstance().flush()
                                url?.let { Account.adoptFrom(it) }
                                Account.refresh()       // signing in swaps the whole app over to the tabs
                            }
                            // the single-page app moves between screens with history changes, not page loads
                            override fun doUpdateVisitedHistory(view: WebView?, url: String?, isReload: Boolean) {
                                url?.let { Account.adoptFrom(it) }
                                Account.refresh()
                            }
                            // only web pages here: app links (intent://, pinterest://) would open nothing or another app
                            override fun shouldOverrideUrlLoading(view: WebView?, request: WebResourceRequest?): Boolean {
                                val scheme = request?.url?.scheme?.lowercase() ?: return false
                                if (scheme == "http" || scheme == "https") return false
                                Diag.log("Sign-in page tried to open a $scheme: link — ignored")
                                return true
                            }
                            override fun onReceivedError(view: WebView?, request: WebResourceRequest?, error: WebResourceError?) {
                                if (request?.isForMainFrame == true) Diag.log("Sign-in page error ${error?.errorCode}: ${error?.description}")
                            }
                        }
                        loadUrl("https://www.pinterest.com/login/")
                        web = this
                    }
                }, modifier = Modifier.fillMaxSize())
                if (loading) androidx.compose.material3.LinearProgressIndicator(color = Style.accent, trackColor = Color.Transparent,
                    modifier = Modifier.fillMaxWidth().height(2.dp).align(Alignment.TopCenter))
            }
        }
    }
}

/** Host and path only — never the query string, which can carry tokens. */
fun hostPath(url: String): String = runCatching { android.net.Uri.parse(url).let { "${it.host}${it.path}" } }.getOrDefault("?")

// ---------------------------------------------------------------- search

/** The Search tab: a search field and your recent searches. */
class SearchRoute : Route() {
    @Composable override fun Content(nav: Nav) {
        val fm = LocalFocusManager.current
        Column(Modifier.fillMaxSize().background(Style.bg)) {
            TopBar("Search")
            SearchField(autofocus = Recent.items.isEmpty(), modifier = Modifier.padding(horizontal = 12.dp)) { nav.push(SearchResultsRoute(it, 0)) }
            if (Recent.items.isNotEmpty()) {
                Row(Modifier.fillMaxWidth().padding(start = 20.dp, end = 8.dp, top = 18.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text("Recent", color = Color.White, style = T.title3, modifier = Modifier.weight(1f))
                    TextAction("Clear", Style.dim) { Recent.clear() }
                }
                LazyColumn(Modifier.fillMaxSize().pointerInput(Unit) { detectTapGestures { fm.clearFocus() } }) {
                    items(Recent.items.toList(), key = { it }) { q ->
                        Row(Modifier.fillMaxWidth().clickable { fm.clearFocus(); Recent.add(q); nav.push(SearchResultsRoute(q, 0)) }
                            .padding(horizontal = 20.dp, vertical = 14.dp), verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Filled.History, null, tint = Style.dim, modifier = Modifier.size(20.dp))
                            Spacer(Modifier.width(16.dp))
                            Text(q, color = Color.White, style = type(16), maxLines = 1, overflow = TextOverflow.Ellipsis)
                        }
                    }
                }
            } else Box(Modifier.fillMaxSize().pointerInput(Unit) { detectTapGestures { fm.clearFocus() } })
        }
    }
}

/** Search results with a scope switcher — Pins · Boards · People · Videos. Each scope keeps its own results. */
class SearchResultsRoute(val query: String, scopeIndex: Int) : Route() {
    var scope by mutableIntStateOf(scopeIndex)
    val pins = Feed(FeedKind.Plain) { Pinterest.search(query, "pins", it) }
    val videos = Feed(FeedKind.Plain) { Pinterest.search(query, "videos", it) }
    val boards = Paged<Board>("No boards found.", { Pinterest.searchBoards(query, it) }, { it.key })
    val people = Paged<Person>("No people found.", { Pinterest.searchPeople(query, it) }, { it.key })
    val boardsGrid = LazyGridState()
    val peopleList = LazyListState()

    /** Screenshots only: tick the first few pins as if long-pressed. */
    fun demoSelect() {
        scope = 0
        val list = pins.items.take(5)
        list.firstOrNull()?.let { pins.begin(it) }
        list.drop(1).forEach { pins.toggle(it) }
    }

    @Composable override fun Content(nav: Nav) {
        val selecting = (scope == 0 && pins.selecting) || (scope == 3 && videos.selecting)
        Column(Modifier.fillMaxSize().background(Style.bg)) {
            if (!selecting) {
                Row(Modifier.fillMaxWidth().statusBarsPadding().height(56.dp).padding(end = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                    IconButton(onClick = { nav.pop() }) { Icon(Icons.AutoMirrored.Filled.ArrowBack, "Back", tint = Color.White) }
                    ScopeSwitcher(listOf("Pins", "Boards", "People", "Videos"), scope, Modifier.weight(1f)) { scope = it }
                }
                Text(query, color = Style.dim, style = type(13), maxLines = 1, overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(horizontal = 20.dp).padding(bottom = 2.dp))
            }
            Box(Modifier.weight(1f)) {
                when (scope) {
                    0 -> FeedScreen(query, pins, nav, showBar = false)
                    1 -> { LaunchedEffect(Unit) { boards.start() }; BoardGrid(boards, boardsGrid, nav, onLongPress = null) }
                    2 -> { LaunchedEffect(Unit) { people.start() }; PeopleList(people, peopleList, nav) }
                    else -> FeedScreen(query, videos, nav, showBar = false)
                }
            }
        }
    }
}

/** A row of pills; the chosen one in the accent colour. */
@Composable
fun ScopeSwitcher(labels: List<String>, selected: Int, modifier: Modifier = Modifier, onPick: (Int) -> Unit) {
    val view = LocalView.current
    Row(modifier.height(36.dp).background(Style.card, RoundedCornerShape(18.dp)).padding(3.dp)) {
        labels.forEachIndexed { i, l ->
            val on = i == selected
            Box(Modifier.weight(1f).fillMaxSize().background(if (on) Style.accent else Color.Transparent, RoundedCornerShape(15.dp))
                .clip16().clickable { if (!on) { Haptic.tick(view); onPick(i) } }, contentAlignment = Alignment.Center) {
                Text(l, color = Color.White, style = type(13, FontWeight.SemiBold), maxLines = 1)
            }
        }
    }
}

/** People from a people search: round avatar, name, @handle and follower count. */
@Composable
fun PeopleList(people: Paged<Person>, state: LazyListState, nav: Nav) {
    PageAtEnd(people, { state.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: -1 }, { people.items.size }) { people.loadMore() }
    Box(Modifier.fillMaxSize()) {
        LazyColumn(state = state, modifier = Modifier.fillMaxSize(), contentPadding = PaddingValues(bottom = 120.dp)) {
            items(people.items, key = { it.key }) { p ->
                Row(Modifier.fillMaxWidth().height(72.dp).clickable(enabled = p.username.isNotEmpty()) {
                    nav.push(FeedRoute("@" + p.username) { bm -> Pinterest.user(p.username, bm) })
                }.padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) {
                    AsyncImage(model = p.image, contentDescription = null, contentScale = ContentScale.Crop,
                        modifier = Modifier.size(48.dp).background(Style.card, CircleShape).clip16().then(Modifier.graphicsLayer { shape = CircleShape; clip = true }))
                    Spacer(Modifier.width(14.dp))
                    Column(Modifier.weight(1f)) {
                        Text(p.fullName, color = Color.White, style = type(16, FontWeight.SemiBold), maxLines = 1, overflow = TextOverflow.Ellipsis)
                        val bits = buildList { add("@${p.username}"); if (p.followers > 0) add("${compact(p.followers)} followers") }
                        Text(bits.joinToString("  ·  "), color = Style.dim, style = type(13), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    }
                }
            }
        }
        if (people.items.isEmpty()) Note(people.note, Modifier.align(Alignment.Center))
    }
}

// ---------------------------------------------------------------- one pin

/** A pin: its picture and details on top, and similar pins in the grid below. */
class PinRoute(val pin: Pin) : Route() {
    // "More like this" is Pinterest's related feed; when that comes back empty we fall back to a word search.
    // The source is tagged into the bookmark ("R:" related, "S:" search) so paging stays on whichever answered.
    private val query = pin.title.ifEmpty { pin.board.ifEmpty { pin.about } }
    val feed = Feed(FeedKind.Plain) { bm -> moreLikeThis(bm) }

    private suspend fun moreLikeThis(bm: String?): Page<Pin> {
        fun tag(p: Page<Pin>, t: String) = Page(p.items.filter { it.id != pin.id }, p.next?.let { t + it })
        suspend fun search(b: String?): Page<Pin> =
            if (query.isBlank()) Page(emptyList(), null) else tag(Pinterest.search(query, "pins", b), "S:")
        if (bm != null) {
            return if (bm.startsWith("S:")) search(bm.drop(2)) else tag(Pinterest.related(pin.id, bm.removePrefix("R:")), "R:")
        }
        val r = runCatching { Pinterest.related(pin.id, null) }.getOrNull()
        return if (r != null && r.items.any { it.id != pin.id }) tag(r, "R:") else search(null)
    }

    private fun menu(ctx: Context) {
        Dialogs.sheet(null, buildList {
            if (Account.signedIn) add(SheetItem("Save to board", Icons.Filled.LibraryAdd) { saveToBoard(pin) })
            add(SheetItem(if (pin.isVideo) "Save video to Gallery" else "Save to Gallery", Icons.Filled.Download) { PinSaver.save(ctx, pin) })
        })
    }

    private fun open(nav: Nav) {
        pin.video?.let { nav.push(VideoRoute(it)); return }
        val imgs = pin.allImages()
        if (imgs.isNotEmpty()) nav.push(ViewerRoute(imgs))
    }

    @Composable override fun Content(nav: Nav) {
        val ctx = LocalContext.current
        FeedScreen(pin.user.ifEmpty { "Pin" }, feed, nav, actions = {
            IconButton(onClick = { menu(ctx) }) { Icon(Icons.Filled.MoreHoriz, "More", tint = Color.White, modifier = Modifier.size(28.dp)) }
        }, header = {
            fullWidth("pin-header") { PinHeader(pin, onPicture = { open(nav) }, onUser = {
                if (pin.user.isNotEmpty()) nav.push(FeedRoute("@" + pin.user) { bm -> Pinterest.user(pin.user, bm) })
            }) }
        })
    }
}

@Composable
private fun PinHeader(p: Pin, onPicture: () -> Unit, onUser: () -> Unit) {
    val big = remember(p) { p.gridImage("736x") ?: p.thumb }
    val ratio = (big?.ratio ?: 1f).coerceIn(0.4f, 2.0f)
    Column(Modifier.fillMaxWidth().padding(bottom = 8.dp)) {
        Box(Modifier.fillMaxWidth().aspectRatio(1f / ratio).background(Color(p.color), RoundedCornerShape(20.dp))
            .graphicsLayer { shape = RoundedCornerShape(20.dp); clip = true }.clickable(onClick = onPicture)) {
            // the grid thumbnail shows at once (already in memory), the bigger picture fades in over it
            AsyncImage(model = p.thumb?.url, contentDescription = null, contentScale = ContentScale.Fit, modifier = Modifier.fillMaxSize())
            AsyncImage(model = big?.url, contentDescription = p.title.ifEmpty { null }, contentScale = ContentScale.Fit, modifier = Modifier.fillMaxSize())
            if (p.video != null) Box(Modifier.align(Alignment.Center).size(56.dp).background(Color(0x8C000000), CircleShape), contentAlignment = Alignment.Center) {
                Icon(Icons.Filled.PlayArrow, "Play", tint = Color.White, modifier = Modifier.size(34.dp))
            }
            if (p.isGallery) Text("1 / ${p.slideCount}", color = Color.White, style = type(13, FontWeight.SemiBold),
                modifier = Modifier.align(Alignment.BottomEnd).padding(12.dp).background(Color(0x99000000), RoundedCornerShape(13.dp)).padding(horizontal = 10.dp, vertical = 4.dp))
        }
        Column(Modifier.padding(horizontal = 6.dp, vertical = 18.dp)) {
            if (p.title.isNotEmpty()) Text(p.title, color = Color.White, style = T.title2)
            if (p.user.isNotEmpty()) Text("@${p.user}", color = Style.dim, style = T.subhead,
                modifier = Modifier.padding(top = 8.dp).clip16().clickable(onClick = onUser).padding(vertical = 4.dp))
            Spacer(Modifier.height(22.dp))
            Text("More like this", color = Color.White, style = T.title3)
        }
    }
}

/** Saves one pin to the Gallery: the full-resolution original, or the real video. */
object PinSaver {
    fun save(context: Context, p: Pin) {
        val ctx = context.applicationContext
        if (p.isVideo) { saveVideo(ctx, p); return }
        appScope.launch {
            val c = p.saveCandidates
            if (c.isEmpty()) { Toasts.show("No picture to save."); return@launch }
            val bytes = Gallery.fetch(c) ?: run { Toasts.show("Couldn't fetch the picture."); return@launch }
            val ok = withContext(Dispatchers.IO) { Gallery.saveImage(ctx, bytes, "pin-${p.id}") }
            Toasts.show(if (ok) "Saved to Gallery — full quality." else "Couldn't save — try again.")
        }
    }

    private fun saveVideo(ctx: Context, p: Pin) {
        val file = p.videoFile; val hls = p.hlsURL
        if (file == null && hls == null) { Toasts.show("This one can't be saved here. Open the pin to watch it."); return }
        var job: Job? = null
        val d = Dialogs.progress("Saving video", onStop = { job?.cancel() })
        d.message = if (file != null) "Downloading… 0%" else "Preparing… 0%"
        val report: (Float) -> Unit = { f -> appScope.launch { d.message = "Downloading… ${(f * 100).toInt()}%"; d.fraction = f } }
        job = appScope.launch {
            try {
                val out = if (file != null) Gallery.download(ctx, file, report) else Hls.assemble(ctx, hls!!, report)
                if (out == null) { Toasts.show("Couldn't download the video — try again."); return@launch }
                if (!Gallery.looksLikeVideo(out)) { out.delete(); Toasts.show("That didn't come back as a video. Open the pin to watch it."); return@launch }
                val ok = withContext(Dispatchers.IO) { Gallery.saveVideo(ctx, out, "pin-${p.id}") }
                Toasts.show(if (ok) "Video saved to Gallery." else "Couldn't save — try again.")
            } catch (e: CancellationException) {
                throw e
            } catch (e: Hls.TsError) {
                Toasts.show("This video uses an older streaming format I can't rebuild on the phone. Open the pin to watch it.")
            } catch (e: Exception) {
                Toasts.show("Couldn't download the video — try again.")
            } finally {
                Dialogs.dismiss(d)
            }
        }
    }
}

// ---------------------------------------------------------------- pictures and video, full screen

/** Hides the status and navigation bars while a full-screen viewer is open. */
@Composable
private fun Immersive() {
    val view = LocalView.current
    DisposableEffect(Unit) {
        val w = MainActivity.current?.window
        val c = w?.let { WindowCompat.getInsetsController(it, view) }
        c?.systemBarsBehavior = WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
        c?.hide(WindowInsetsCompat.Type.systemBars())
        onDispose { c?.show(WindowInsetsCompat.Type.systemBars()) }
    }
}

/** Swipe between pictures, pinch or double-tap to zoom, swipe down to close. */
class ViewerRoute(val urls: List<String>) : Route() {
    override val fullScreen = true
    @Composable override fun Content(nav: Nav) {
        Immersive()
        val pager = rememberPagerState { urls.size }
        val drag = remember { Animatable(0f) }
        val scope = rememberCoroutineScope()
        var zoomed by remember { mutableStateOf(false) }
        Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = (1f - abs(drag.value) / 1400f).coerceIn(0.3f, 1f)))
            .draggable(rememberDraggableState { d -> scope.launch { drag.snapTo(drag.value + d) } }, Orientation.Vertical, enabled = !zoomed,
                onDragStopped = { v -> if (drag.value > 260f || v > 2400f) nav.pop() else drag.animateTo(0f, tween(180)) })) {
            HorizontalPager(pager, beyondViewportPageCount = 1, userScrollEnabled = !zoomed, key = { urls[it] },
                modifier = Modifier.fillMaxSize().graphicsLayer { translationY = drag.value.coerceAtLeast(0f) }) { i ->
                ZoomPage(urls[i], onZoom = { if (i == pager.currentPage) zoomed = it })
            }
            Box(Modifier.statusBarsPadding().padding(8.dp)) { TextAction("Close") { nav.pop() } }
            if (urls.size > 1) Text("${pager.currentPage + 1} of ${urls.size}", color = Color(0xFFB3B3B3), style = type(15),
                modifier = Modifier.align(Alignment.TopEnd).statusBarsPadding().padding(horizontal = 20.dp, vertical = 18.dp))
        }
    }
}

@Composable
private fun ZoomPage(url: String, onZoom: (Boolean) -> Unit) {
    var scale by remember { mutableFloatStateOf(1f) }
    var offset by remember { mutableStateOf(Offset.Zero) }
    fun set(s: Float, o: Offset) { scale = s; offset = if (s <= 1f) Offset.Zero else o; onZoom(s > 1.01f) }
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val w = constraints.maxWidth.toFloat(); val h = constraints.maxHeight.toFloat()
        fun clamp(o: Offset, s: Float) = Offset(o.x.coerceIn(-w * (s - 1) / 2, w * (s - 1) / 2), o.y.coerceIn(-h * (s - 1) / 2, h * (s - 1) / 2))
        AsyncImage(model = url, contentDescription = null, contentScale = ContentScale.Fit,
            modifier = Modifier.fillMaxSize()
                .pointerInput(Unit) { detectTapGestures(onDoubleTap = { if (scale > 1f) set(1f, Offset.Zero) else set(2.5f, Offset.Zero) }) }
                .pointerInput(Unit) {
                    // pinch any time; one-finger pan only while zoomed (otherwise the pager and swipe-down get it)
                    awaitEachGesture {
                        awaitFirstDown(requireUnconsumed = false)
                        do {
                            val e = awaitPointerEvent()
                            if (e.changes.size > 1 || scale > 1.01f) {
                                val s = (scale * e.calculateZoom()).coerceIn(1f, 4f)
                                set(s, clamp(offset + e.calculatePan(), s))
                                e.changes.forEach { if (it.positionChanged()) it.consume() }
                            }
                        } while (e.changes.any { it.pressed })
                    }
                }
                .graphicsLayer { scaleX = scale; scaleY = scale; translationX = offset.x; translationY = offset.y })
    }
}

/** The video player (Media3), full screen. HLS and MP4 both play. */
class VideoRoute(val url: String) : Route() {
    override val fullScreen = true
    @Composable override fun Content(nav: Nav) {
        Immersive()
        val ctx = LocalContext.current
        val player = remember { ExoPlayer.Builder(ctx).build().apply { setMediaItem(MediaItem.fromUri(url)); prepare(); playWhenReady = true } }
        DisposableEffect(Unit) { onDispose { player.release() } }
        Box(Modifier.fillMaxSize().background(Color.Black)) {
            AndroidView(factory = { PlayerView(it).apply { this.player = player; setShowBuffering(PlayerView.SHOW_BUFFERING_WHEN_PLAYING) } }, modifier = Modifier.fillMaxSize())
            Box(Modifier.statusBarsPadding().padding(8.dp)) { TextAction("Close") { nav.pop() } }
        }
    }
}

// ---------------------------------------------------------------- boards

/** One board: a rounded square cover with its name and pin count underneath. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun BoardCard(b: Board, onClick: () -> Unit, onLongClick: (() -> Unit)?) {
    Column(Modifier.fillMaxWidth().clip16().combinedClickable(onClick = onClick, onLongClick = onLongClick)) {
        AsyncImage(model = b.cover, contentDescription = null, contentScale = ContentScale.Crop,
            modifier = Modifier.fillMaxWidth().aspectRatio(1f).clip16().background(Style.card))
        Row(Modifier.padding(start = 2.dp, top = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            if (b.isSecret) { Icon(Icons.Filled.Lock, "Secret", tint = Style.dim, modifier = Modifier.size(13.dp)); Spacer(Modifier.width(4.dp)) }
            Text(b.name, color = Color.White, style = T.subheadStrong, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Text(plural(b.pinCount, "pin"), color = Style.dim, style = T.footnote, modifier = Modifier.padding(start = 2.dp, top = 2.dp, bottom = 4.dp))
    }
}

/** A grid of boards from any source. Tapping one opens its pins. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BoardGrid(boards: Paged<Board>, state: LazyGridState, nav: Nav, own: Boolean = false, onLongPress: ((Board) -> Unit)?) {
    val view = LocalView.current
    PageAtEnd(boards, { state.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: -1 }, { boards.items.size }) { boards.loadMore() }
    PullToRefreshBox(isRefreshing = boards.refreshing, onRefresh = { boards.reload(pulled = true) }, modifier = Modifier.fillMaxSize()) {
        LazyVerticalGrid(GridCells.Adaptive(160.dp), state = state, modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(start = 12.dp, end = 12.dp, top = 12.dp, bottom = 120.dp),
            horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            items(boards.items, key = { it.key }) { b ->
                BoardCard(b, onClick = {
                    // your own board: long-press a pin to take it out of this board, or move it to another
                    nav.push(FeedRoute(b.name, if (own) FeedKind.Board else FeedKind.Plain) { bm -> Pinterest.boardFeed(b.id, bm) })
                }, onLongClick = onLongPress?.let { f -> { Haptic.long(view); f(b) } })
            }
        }
        if (boards.items.isEmpty()) Note(boards.note, Modifier.align(Alignment.Center))
    }
}

/** The Boards tab: your boards. ＋ makes one; long-press a board for everything else. */
class BoardsRoute : Route() {
    val boards = Paged<Board>("No boards yet.", { Pinterest.boards(it) }, { it.key })
    val grid = LazyGridState()
    private val scope = screenScope()

    @Composable override fun Content(nav: Nav) {
        val ctx = LocalContext.current
        LaunchedEffect(Unit) { boards.start(); if (boards.items.isEmpty() && boards.note != "Loading…") boards.reload() }
        Column(Modifier.fillMaxSize().background(Style.bg)) {
            TopBar("Boards") {
                IconButton(onClick = { Dialogs.newBoard { if (it != null) boards.reload() } }) { Icon(Icons.Filled.Add, "New board", tint = Color.White) }
            }
            Box(Modifier.weight(1f)) { BoardGrid(boards, grid, nav, own = true) { b -> menu(ctx, nav, b) } }
        }
    }

    private fun menu(ctx: Context, nav: Nav, b: Board) = Dialogs.sheet(b.name, listOf(
        SheetItem("Download all to Gallery", Icons.Filled.Download) { startDownload { DownloadWorker.board(ctx, b) } },
        SheetItem("Sections", Icons.Filled.GridView) { nav.push(SectionsRoute(b)) },
        SheetItem("More ideas", Icons.Filled.AutoAwesome) { nav.push(FeedRoute("More ideas") { bm -> Pinterest.boardMoreIdeas(b.id, bm) }) },
        SheetItem("Merge into another board…", Icons.Filled.Merge) { merge(b) },
        SheetItem("Remove duplicates", Icons.Filled.ContentCopy) { removeDuplicates(b) },
        SheetItem("Rename…", Icons.Filled.Edit) { rename(b, "Rename board", null, "Cancel") },
        SheetItem(if (b.isSecret) "Make public" else "Make secret", if (b.isSecret) Icons.Filled.LockOpen else Icons.Filled.Lock) { setSecret(b, !b.isSecret) },
        SheetItem("Delete board", Icons.Filled.Delete, destructive = true) { confirmDelete(b) },
    ))

    private fun act(block: suspend () -> Unit) = scope.launch {
        try { block(); boards.reload() } catch (e: Exception) { if (e is CancellationException) throw e; Toasts.show(offlineMessage(e)) }
    }

    private fun rename(b: Board, title: String, message: String?, cancel: String) = Dialogs.show(Dlg.Input(title, message, initial = b.name,
        buttons = listOf("Rename" to { name -> act { Pinterest.renameBoard(b, name.trim()) } }), cancel = cancel))

    private fun setSecret(b: Board, secret: Boolean) = act { Pinterest.setBoardPrivacy(b, secret) }

    private fun confirmDelete(b: Board) = Dialogs.confirm("Delete “${b.name}”?",
        "This removes the board and everything saved in it. It can't be undone.", "Delete board") { act { Pinterest.deleteBoard(b.id) } }

    // ---- merge two boards into one, then (optionally) rename it

    private fun merge(from: Board) = Dialogs.pickBoard("Merge into…") { target ->
        if (target.id == from.id) Toasts.show("Pick a different board to merge into.") else runMerge(from, target)
    }

    /** Move every pin across (a few at a time), then remove the source — only if nothing was left behind. */
    private fun runMerge(from: Board, into: Board) {
        var job: Job? = null
        val d = Dialogs.progress("Merging “${from.name}” into “${into.name}”") { job?.cancel() }
        job = scope.launch {
            var moved = 0; var failed = 0; var removed = false; var error: String? = null; var stopped = false
            try {
                d.message = "Finding pins…"
                val pins = try { Pinterest.allBoardPins(from.id, 5000) { d.message = "Finding pins… ($it)" } }
                    catch (e: Exception) { if (e is CancellationException) throw e; error = offlineMessage(e); emptyList() }
                if (error == null) {
                    val gate = Semaphore(4)
                    coroutineScope {
                        for (p in pins) launch {
                            gate.withPermit {
                                try { Pinterest.movePin(p.id, into.id); moved++ } catch (e: Exception) { if (e is CancellationException) throw e; failed++ }
                                d.message = "Merging… ${moved + failed} of ${pins.size}"; d.fraction = (moved + failed).toFloat() / pins.size
                            }
                        }
                    }
                    if (failed == 0) removed = runCatching { Pinterest.deleteBoard(from.id) }.isSuccess
                }
            } catch (e: CancellationException) {
                stopped = true
            } finally {
                Dialogs.dismiss(d)
                boards.reload()
                var msg = "Moved ${plural(moved, "pin")} into “${into.name}”."
                when {
                    error != null -> Toasts.show("Couldn't merge — $error")
                    failed == 0 && !stopped -> {
                        if (removed) msg += " “${from.name}” was emptied and removed."
                        rename(into, "Merged", "$msg\n\nRename this board?", "Keep name")
                    }
                    else -> {
                        if (failed > 0) msg += " $failed couldn’t be moved, so “${from.name}” was kept."
                        Toasts.show((if (stopped) "Stopped. " else "") + msg)
                    }
                }
            }
        }
    }

    // ---- remove duplicate pins from a board (keep one of each)

    /** Two pins are the same picture when Pinterest serves the same image file (one hash at every size). */
    private fun identity(p: Pin): String? = p.gridImage("236x")?.url?.substringAfterLast('/')?.substringBeforeLast('.')

    private fun removeDuplicates(b: Board) {
        var job: Job? = null
        val d = Dialogs.progress("“${b.name}”") { job?.cancel() }
        d.message = "Scanning for duplicates…"
        job = scope.launch {
            val extras = try {
                val pins = Pinterest.allBoardPins(b.id, 5000) { d.message = "Scanning… ($it)" }
                val seen = HashSet<String>()
                pins.filter { p -> identity(p)?.let { !seen.add(it) } ?: false }   // no image key (a video): leave it
            } catch (e: Exception) {
                Dialogs.dismiss(d)
                if (e !is CancellationException) Toasts.show("Couldn't scan — ${offlineMessage(e)}")
                return@launch
            }
            Dialogs.dismiss(d)
            val n = extras.size
            if (n == 0) { Toasts.show("No duplicates found in “${b.name}”."); return@launch }
            Dialogs.confirm("${plural(n, "duplicate")} found", "Remove ${if (n == 1) "it" else "them"} and keep one of each?", "Remove") { removeFound(extras) }
        }
    }

    private fun removeFound(extras: List<Pin>) {
        var job: Job? = null
        val d = Dialogs.progress("Removing duplicates") { job?.cancel() }
        d.message = "0 of ${extras.size}…"
        job = scope.launch {
            var removed = 0; var failed = 0
            try {
                val gate = Semaphore(4)
                coroutineScope {
                    for (p in extras) launch {
                        gate.withPermit {
                            try { Pinterest.deletePin(p.id); removed++ } catch (e: Exception) { if (e is CancellationException) throw e; failed++ }
                            d.message = "Removing… ${removed + failed} of ${extras.size}"; d.fraction = (removed + failed).toFloat() / extras.size
                        }
                    }
                }
            } finally {
                Dialogs.dismiss(d); boards.reload()
                Toasts.show("Removed ${plural(removed, "duplicate")}." + if (failed > 0) " $failed couldn’t be removed." else "")
            }
        }
    }
}

/** A board's sections. View each one's pins, make a new one, or delete one (its pins stay on the board). */
class SectionsRoute(val board: Board) : Route() {
    var sections by mutableStateOf<List<Section>>(emptyList())
    var note by mutableStateOf<String?>("Loading…")
    var refreshing by mutableStateOf(false)
    private val scope = screenScope()
    private var started = false

    fun reload() = scope.launch {
        try {
            sections = Pinterest.boardSections(board.id)
            note = if (sections.isEmpty()) "No sections yet. Tap ＋ to make one." else null
        } catch (e: Exception) { if (e is CancellationException) throw e; sections = emptyList(); note = offlineMessage(e) }
        refreshing = false
    }

    private fun act(block: suspend () -> Unit) = scope.launch {
        try { block(); reload() } catch (e: Exception) { if (e is CancellationException) throw e; Toasts.show(offlineMessage(e)) }
    }

    @OptIn(ExperimentalMaterial3Api::class, ExperimentalFoundationApi::class)
    @Composable override fun Content(nav: Nav) {
        val view = LocalView.current
        LaunchedEffect(Unit) { if (!started) { started = true; reload() } }
        Column(Modifier.fillMaxSize().background(Style.bg)) {
            TopBar("Sections", nav) {
                IconButton(onClick = {
                    Dialogs.show(Dlg.Input("New section", "in “${board.name}”", placeholder = "Section name",
                        buttons = listOf("Create" to { name -> act { Pinterest.createSection(board.id, name.trim()) } })))
                }) { Icon(Icons.Filled.Add, "New section", tint = Color.White) }
            }
            PullToRefreshBox(isRefreshing = refreshing, onRefresh = { refreshing = true; reload() }, modifier = Modifier.weight(1f)) {
                LazyColumn(Modifier.fillMaxSize()) {
                    items(sections, key = { it.id }) { sec ->
                        Row(Modifier.fillMaxWidth().height(64.dp).combinedClickable(
                            onClick = { nav.push(FeedRoute(sec.title, FeedKind.Board) { bm -> Pinterest.sectionFeed(sec.id, bm) }) },
                            onLongClick = {
                                Haptic.long(view)
                                Dialogs.sheet(sec.title, listOf(SheetItem("Delete section", Icons.Filled.Delete, destructive = true) {
                                    Dialogs.confirm("Delete “${sec.title}”?", "The section goes away. Its pins stay on the board.", "Delete section") {
                                        act { Pinterest.deleteSection(sec.id) }
                                    }
                                }))
                            }).padding(horizontal = 20.dp), verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text(sec.title, color = Color.White, style = type(16), maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text(plural(sec.pinCount, "pin"), color = Style.dim, style = type(13))
                            }
                            Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, tint = Style.dim)
                        }
                    }
                }
                if (sections.isEmpty()) Note(note, Modifier.align(Alignment.Center))
            }
        }
    }
}

// ---------------------------------------------------------------- you

/** The "You" tab: your own pins (long-press to unsave), with Account in the corner. */
class ProfileRoute : Route() {
    val feed = Feed(FeedKind.Saved, cacheName = "saved") { Pinterest.myPins(it) }
    var title by mutableStateOf(Account.username?.let { "@$it" } ?: "You")

    @Composable override fun Content(nav: Nav) {
        LaunchedEffect(Unit) { Account.whoami()?.takeIf { it.isNotEmpty() }?.let { title = "@$it" } }
        FeedScreen(title, feed, nav, actions = {
            TextAction("Account") {
                Dialogs.sheet("Account", listOf(
                    SheetItem("Keep downloads running in the background", Icons.Filled.BatteryChargingFull) { MainActivity.current?.openBatterySettings() },
                    SheetItem("Diagnostics", Icons.Filled.Info) { nav.push(DiagnosticsRoute()) },
                    SheetItem("Sign out", Icons.Filled.Logout, destructive = true) { Account.signOut() },
                ))
            }
        })
    }
}
