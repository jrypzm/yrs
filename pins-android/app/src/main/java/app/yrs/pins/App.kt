// yrs. pins for Android: a light Pinterest, ported from the iPhone app. Native Compose, no ads, no tracking.
// Signed in, the main screen is your own home feed; signed out, it's search. Tuned for the Galaxy S24 Ultra:
// true-black AMOLED, 120 Hz, edge to edge, predictive back, S Pen hover, haptics.

package app.yrs.pins

import android.Manifest
import android.app.Application
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.HapticFeedbackConstants
import android.view.View
import android.webkit.CookieManager
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.PredictiveBackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.ContentTransform
import androidx.compose.animation.EnterTransition
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.ArrowBackIos
import androidx.compose.material.icons.filled.AccountCircle
import androidx.compose.material.icons.filled.GridView
import androidx.compose.material.icons.outlined.AccountCircle
import androidx.compose.material.icons.outlined.GridView
import androidx.compose.material.icons.outlined.Home
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.NavigationRail
import androidx.compose.material3.NavigationRailItem
import androidx.compose.material3.NavigationRailItemDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import androidx.work.WorkInfo
import androidx.work.WorkManager
import coil3.ImageLoader
import coil3.PlatformContext
import coil3.SingletonImageLoader
import coil3.disk.DiskCache
import coil3.disk.directory
import coil3.memory.MemoryCache
import coil3.network.okhttp.OkHttpNetworkFetcherFactory
import coil3.request.crossfade
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

// ---------------------------------------------------------------- style

object Style {
    val bg = Color.Black
    /** iOS label / secondaryLabel / tertiaryLabel on black. */
    val text = Color.White
    val dim = Color(0xFF8E8E93)
    val dim2 = Color(0xFF48484A)
    /** iOS systemGray6 / systemGray5 / separator, dark. */
    val card = Color(0xFF1C1C1E)
    val faint = Color(0xFF2C2C2E)
    val line = Color(0xFF38383A)
    /** The one warm accent, used only for primary actions. */
    val accent = Color(0xFFE61F38)
}

private val scheme = darkColorScheme(
    primary = Style.accent, onPrimary = Color.White,
    background = Style.bg, onBackground = Style.text,
    surface = Style.card, onSurface = Style.text,
    surfaceVariant = Style.card, onSurfaceVariant = Style.dim,
    surfaceContainer = Style.card, surfaceContainerHigh = Style.card,
    surfaceContainerHighest = Style.faint, surfaceContainerLow = Style.card,
    secondaryContainer = Style.faint, onSecondaryContainer = Color.White,
    outline = Style.line, outlineVariant = Style.faint,
)

/** Long-lived work (paging, saves) that should finish even if you leave the screen that started it. */
val appScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
/** The application, for caches and preferences outside any screen. */
lateinit var app: PinsApp
    private set

// ---------------------------------------------------------------- the application

class PinsApp : Application(), SingletonImageLoader.Factory {
    override fun onCreate() {
        super.onCreate()
        app = this
        val prefs = getSharedPreferences("pins", MODE_PRIVATE)
        BuildConfigInfo.init(this)
        Account.init(prefs)
        Http.init(this, prefs)
        Recent.init(prefs)
        DownloadWorker.channel(this)
        // the cookie store is the browser engine's; warm it off the main thread, then re-check the sign-in
        Thread { runCatching { CookieManager.getInstance().setAcceptCookie(true); Account.refresh() } }.start()
        // don't wait for the first screen: ask Pinterest for Home and open the picture connection right now
        if (Account.signedIn) Warm.startHome()
        Http.warm()
    }

    /** Pictures: decoded at the size they're shown, a big memory cache (12 GB phone), a 300 MB disk cache. */
    override fun newImageLoader(context: PlatformContext): ImageLoader =
        ImageLoader.Builder(context)
            .memoryCache { MemoryCache.Builder().maxSizePercent(context, 0.30).build() }
            .diskCache { DiskCache.Builder().directory(cacheDir.resolve("img")).maxSizeBytes(400L * 1024 * 1024).build() }
            .components { add(OkHttpNetworkFetcherFactory(callFactory = { Http.media })) }
            // a short fade for pictures arriving from the network; ones already in memory appear with none
            .crossfade(90)
            .build()
}

/** Recent searches, newest first. */
object Recent {
    private lateinit var prefs: android.content.SharedPreferences
    val items = mutableStateListOf<String>()
    fun init(p: android.content.SharedPreferences) {
        prefs = p
        items.addAll(p.getString("recent", "")!!.split("\n").filter { it.isNotBlank() })
    }
    fun add(q: String) {
        items.remove(q); items.add(0, q)
        while (items.size > 12) items.removeAt(items.size - 1)
        prefs.edit().putString("recent", items.joinToString("\n")).apply()
    }
    fun clear() { items.clear(); prefs.edit().remove("recent").apply() }
}

// ---------------------------------------------------------------- the activity

class MainActivity : ComponentActivity() {
    companion object { var current: MainActivity? = null }

    private val askNotify = registerForActivityResult(ActivityResultContracts.RequestPermission()) { }

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.dark(android.graphics.Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.dark(android.graphics.Color.TRANSPARENT),
        )
        super.onCreate(savedInstanceState)
        current = this
        preferHighRefresh()
        val demo = intent?.getStringExtra("demo")
        setContent {
            MaterialTheme(colorScheme = scheme, typography = PinsTypography) {
                Surface(Modifier.fillMaxSize(), color = Style.bg) { Root(demo) }
            }
        }
    }

    override fun onDestroy() { if (current === this) current = null; super.onDestroy() }

    /**
     * Ask for the panel's fastest mode at the current resolution (120 Hz on the S24 Ultra), so scrolling and
     * every animation run at the full rate. The resolution itself is never changed. The LTPO panel still
     * idles down when nothing moves, and battery saver can cap it.
     */
    private fun preferHighRefresh() {
        val d = if (Build.VERSION.SDK_INT >= 30) display else @Suppress("DEPRECATION") windowManager.defaultDisplay
        d ?: return
        val now = d.mode
        val best = d.supportedModes.filter { it.physicalWidth == now.physicalWidth && it.physicalHeight == now.physicalHeight }
            .maxByOrNull { it.refreshRate } ?: return
        if (best.modeId != now.modeId) window.attributes = window.attributes.apply { preferredDisplayModeId = best.modeId }
    }

    /** Before the first background download: notifications, so the progress and Stop button can show. */
    fun askNotificationsIfNeeded() {
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            askNotify.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
    }

    /** One UI can put apps to sleep mid-download; this opens the switch that lets downloads keep running. */
    fun openBatterySettings() {
        val i = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:$packageName"))
        runCatching { startActivity(i) }.onFailure { runCatching { startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)) } }
    }
}

/** A light tap where Android's own haptics fit: long-press, confirm, select. Follows the system setting. */
object Haptic {
    fun long(v: View) { v.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS) }
    fun tick(v: View) { v.performHapticFeedback(if (Build.VERSION.SDK_INT >= 34) HapticFeedbackConstants.SEGMENT_TICK else HapticFeedbackConstants.CLOCK_TICK) }
    fun confirm(v: View) { v.performHapticFeedback(if (Build.VERSION.SDK_INT >= 30) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.VIRTUAL_KEY) }
}

// ---------------------------------------------------------------- navigation

/** A screen. Each keeps its own state (pins, scroll position) on the object, so going back is instant. */
abstract class Route {
    val id: String = java.util.UUID.randomUUID().toString()
    /** Full screen: hides the tab bar (sign-in, the picture viewer, the video player). */
    open val fullScreen: Boolean = false
    @Composable abstract fun Content(nav: Nav)
}

/** One stack of screens (each tab has its own, like on iPhone). */
class Nav(root: Route, val onRootBack: (() -> Boolean)? = null) {
    val stack = mutableStateListOf(root)
    var lastWasPush = true
    var gesture = false
    val top: Route get() = stack.last()
    fun push(r: Route) { gesture = false; lastWasPush = true; stack.add(r) }
    fun pop(fromGesture: Boolean = false) { if (stack.size > 1) { gesture = fromGesture; lastWasPush = false; stack.removeAt(stack.size - 1) } }
    fun popToRoot() { while (stack.size > 1) { gesture = false; lastWasPush = false; stack.removeAt(stack.size - 1) } }
}

/**
 * Shows the top screen of a stack, sliding screens in and out, and following the predictive back gesture:
 * drag from the edge and the screen slides with your finger, revealing the one underneath.
 */
@Composable
fun NavHost(nav: Nav, modifier: Modifier = Modifier) {
    val holder = rememberSaveableStateHolder()
    val back = remember { Animatable(0f) }
    val scope = rememberCoroutineScope()
    PredictiveBackHandler(enabled = nav.stack.size > 1) { events ->
        try {
            events.collect { back.snapTo(it.progress) }
            back.animateTo(1f, tween(120))
            nav.pop(fromGesture = true)
            back.snapTo(0f)
        } catch (e: CancellationException) {
            scope.launch { back.animateTo(0f, tween(160)) }
        }
    }
    BoxWithConstraints(modifier.fillMaxSize()) {
        val w = constraints.maxWidth.toFloat()
        val under = nav.stack.getOrNull(nav.stack.size - 2)
        if (back.value > 0f && under != null) {
            Box(Modifier.fillMaxSize().graphicsLayer { translationX = -w * 0.25f * (1f - back.value) }) {
                holder.SaveableStateProvider(under.id) { under.Content(nav) }
            }
        }
        AnimatedContent(
            targetState = nav.top,
            contentKey = { it.id },
            transitionSpec = {
                if (nav.gesture) ContentTransform(EnterTransition.None, ExitTransition.None)
                else if (nav.lastWasPush)
                    (slideInHorizontally(tween(260)) { it } togetherWith slideOutHorizontally(tween(260)) { -it / 4 } + fadeOut(tween(260)))
                else
                    (slideInHorizontally(tween(240)) { -it / 4 } togetherWith slideOutHorizontally(tween(240)) { it })
            },
            label = "nav",
        ) { r ->
            Box(Modifier.fillMaxSize().graphicsLayer {
                if (r === nav.top && back.value > 0f) {
                    translationX = w * back.value
                    shadowElevation = 24f
                }
            }.background(Style.bg)) {
                holder.SaveableStateProvider(r.id) { r.Content(nav) }
            }
        }
    }
}

/** The plain black top bar: back arrow (or a left slot), a title, and actions on the right. */
/**
 * The black top bar, two ways, as on iPhone. A tab's first screen gets a big bold title on the left; a
 * pushed screen gets a back chevron and a centred title. `left` replaces the back button (Cancel, Select all).
 */
@Composable
fun TopBar(title: String, nav: Nav? = null, left: (@Composable () -> Unit)? = null, large: Boolean? = null,
           actions: @Composable RowScope.() -> Unit = {}) {
    val pushed = nav != null && nav.stack.size > 1
    if (large ?: (left == null && !pushed)) {
        Row(Modifier.fillMaxWidth().background(Style.bg).statusBarsPadding().height(64.dp).padding(start = 18.dp, end = 6.dp, top = 6.dp),
            verticalAlignment = Alignment.CenterVertically) {
            Text(title, color = Color.White, style = T.largeTitle, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
            actions()
        }
        return
    }
    Box(Modifier.fillMaxWidth().background(Style.bg).statusBarsPadding().height(52.dp)) {
        Row(Modifier.align(Alignment.CenterStart).padding(start = 4.dp), verticalAlignment = Alignment.CenterVertically) {
            when {
                left != null -> left()
                pushed -> IconButton(onClick = { nav!!.pop() }) {
                    Icon(Icons.AutoMirrored.Filled.ArrowBackIos, "Back", tint = Color.White, modifier = Modifier.size(21.dp).padding(start = 4.dp))
                }
            }
        }
        Text(title, color = Color.White, style = T.headline, maxLines = 1, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center,
            modifier = Modifier.align(Alignment.Center).padding(horizontal = if (left != null) 108.dp else 64.dp))
        Row(Modifier.align(Alignment.CenterEnd).padding(end = 4.dp), verticalAlignment = Alignment.CenterVertically) { actions() }
    }
}

/** A text button in a bar: 17 sp semibold, like iOS bar buttons. */
@Composable
fun TextAction(label: String, color: Color = Color.White, enabled: Boolean = true, onClick: () -> Unit) {
    Text(label, color = if (enabled) color else Style.dim2, style = T.headline,
        modifier = Modifier.clip16().clickable(enabled = enabled, onClick = onClick).padding(horizontal = 12.dp, vertical = 10.dp))
}

fun Modifier.clip16() = this.clip(RoundedCornerShape(16.dp))

// ---------------------------------------------------------------- root: welcome or the four tabs

private class TabSpec(val label: String, val icon: ImageVector, val outline: ImageVector, val make: () -> Route)

@Composable
fun Root(demo: String?) {
    val signedIn = Account.signedIn
    // signing in or out swaps the whole root between the tabs and the welcome screen
    AnimatedContent(targetState = signedIn, transitionSpec = { fadeIn(tween(250)) togetherWith fadeOut(tween(250)) }, label = "root") { yes ->
        if (yes) Tabs() else Welcome(demo)
    }
    ToastHost()
    DialogHost()
}

@Composable
private fun Welcome(demo: String?) {
    val nav = remember { Nav(WelcomeRoute()) }
    LaunchedEffect(demo) { if (demo != null) runDemo(demo, nav) }
    LaunchedEffect(Unit) { if (Account.wantLogin) { Account.wantLogin = false; nav.push(LoginRoute()) } }
    Box(Modifier.fillMaxSize()) { NavHost(nav) }
}

/** Only for the screenshots taken with each build: `--es demo search:cats`, `pin:cats`, `viewer:cats` … */
private suspend fun runDemo(d: String, nav: Nav) {
    val kind = d.substringBefore(":"); val arg = d.substringAfter(":", "")
    when (kind) {
        "search" -> nav.push(SearchResultsRoute(arg, 0))
        "boards" -> nav.push(SearchResultsRoute(arg, 1))
        "people" -> nav.push(SearchResultsRoute(arg, 2))
        "videos" -> nav.push(SearchResultsRoute(arg, 3))
        "diag" -> { runCatching { Pinterest.search("cozy living room", bookmark = null) }; nav.push(DiagnosticsRoute()) }
        "play" -> {
            // a video pin playing inline on its own page
            val p = runCatching { Pinterest.search(arg, "videos", bookmark = null).items }.getOrDefault(emptyList())
            val pin = p.firstOrNull { Video.hasVideo(it) } ?: return
            nav.push(PinRoute(pin)); delay(2500); Video.toggle(pin)
        }
        "pin", "viewer", "select" -> {
            val p = runCatching { Pinterest.search(arg, bookmark = null).items }.getOrDefault(emptyList())
            val pin = p.firstOrNull { it.title.isNotEmpty() && !it.isVideo } ?: p.firstOrNull() ?: return
            if (kind == "select") {
                val r = SearchResultsRoute(arg, 0); nav.push(r); delay(2500); r.demoSelect(); return
            }
            nav.push(PinRoute(pin))
            if (kind == "viewer") { delay(1200); nav.push(ViewerRoute(pin.allImages())) }
        }
    }
}

@Composable
private fun Tabs() {
    val tabs = remember {
        listOf(
            TabSpec("Home", Icons.Filled.Home, Icons.Outlined.Home) { FeedRoute("Home", kind = FeedKind.Home, cacheName = "home") { bm -> (if (bm == null) Warm.takeHome() else null) ?: Pinterest.home(bm) } },
            TabSpec("Search", Icons.Filled.Search, Icons.Outlined.Search) { SearchRoute() },
            TabSpec("Boards", Icons.Filled.GridView, Icons.Outlined.GridView) { BoardsRoute() },
            TabSpec("You", Icons.Filled.AccountCircle, Icons.Outlined.AccountCircle) { ProfileRoute() },
        )
    }
    var selected by remember { mutableIntStateOf(0) }
    val navs = remember { tabs.map { t -> Nav(t.make()) } }
    val nav = navs[selected]
    val view = androidx.compose.ui.platform.LocalView.current
    // back at the root of another tab goes Home first, like Pinterest
    androidx.activity.compose.BackHandler(enabled = selected != 0 && nav.stack.size == 1) { selected = 0 }
    fun pick(i: Int) {
        Haptic.tick(view)
        if (i == selected) navs[i].popToRoot() else selected = i
    }
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val wide = maxWidth > maxHeight && maxWidth >= 600.dp
        val showBar = !nav.top.fullScreen
        if (wide) {
            Row(Modifier.fillMaxSize()) {
                if (showBar) {
                    NavigationRail(containerColor = Style.bg, modifier = Modifier.statusBarsPadding()) {
                        Spacer(Modifier.weight(1f))
                        tabs.forEachIndexed { i, t ->
                            NavigationRailItem(selected = i == selected, onClick = { pick(i) },
                                icon = { Icon(if (i == selected) t.icon else t.outline, t.label) }, label = { Text(t.label, style = T.tab) },
                                colors = NavigationRailItemDefaults.colors(selectedIconColor = Style.accent, selectedTextColor = Style.accent,
                                    indicatorColor = Color.Transparent, unselectedIconColor = Style.dim, unselectedTextColor = Style.dim))
                        }
                        Spacer(Modifier.weight(1f))
                    }
                }
                Box(Modifier.weight(1f)) { TabBody(navs, selected) }
            }
        } else {
            Column(Modifier.fillMaxSize()) {
                Box(Modifier.weight(1f)) { TabBody(navs, selected) }
                if (showBar) {
                    TabBar(tabs, selected) { pick(it) }
                }
            }
        }
        Column(Modifier.align(Alignment.BottomCenter).padding(bottom = if (wide || !showBar) 24.dp else 96.dp),
            horizontalAlignment = Alignment.CenterHorizontally) {
            if (Account.expired) ExpiredBanner()
            DownloadPill(Modifier)
        }
    }
}

/** Pinterest refused the saved sign-in: say so plainly and offer the one fix, instead of signing out silently. */
@Composable
private fun ExpiredBanner() {
    Row(Modifier.padding(horizontal = 16.dp, vertical = 8.dp).widthIn(max = 560.dp).fillMaxWidth()
        .background(Color(0xF22C2C2E), RoundedCornerShape(18.dp)).padding(start = 16.dp, end = 6.dp, top = 6.dp, bottom = 6.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Text("Pinterest didn't accept your sign-in.", color = Color.White, style = T.subhead, modifier = Modifier.weight(1f))
        TextAction("Sign in again", Style.accent) { Account.wantLogin = true; Account.signOut() }
    }
}

/** The iPhone-style tab bar: a hairline on top, filled icon and red label for the current tab, no pill. */
@Composable
private fun TabBar(tabs: List<TabSpec>, selected: Int, pick: (Int) -> Unit) {
    Column(Modifier.fillMaxWidth().background(Style.bg)) {
        Box(Modifier.fillMaxWidth().height(0.5.dp).background(Style.line))
        Row(Modifier.fillMaxWidth().navigationBarsPadding().height(54.dp)) {
            tabs.forEachIndexed { i, t ->
                val on = i == selected
                val c = if (on) Style.accent else Style.dim
                Column(Modifier.weight(1f).fillMaxSize().clickable(
                    interactionSource = remember { androidx.compose.foundation.interaction.MutableInteractionSource() },
                    indication = null) { pick(i) },
                    horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
                    Icon(if (on) t.icon else t.outline, null, tint = c, modifier = Modifier.size(26.dp))
                    Spacer(Modifier.height(3.dp))
                    Text(t.label, color = c, style = T.tab)
                }
            }
        }
    }
}

@Composable
private fun TabBody(navs: List<Nav>, selected: Int) {
    val holder = rememberSaveableStateHolder()
    // each tab keeps its own stack; only the selected one is composed, its state lives on its routes
    holder.SaveableStateProvider("tab$selected") { NavHost(navs[selected]) }
}

// ---------------------------------------------------------------- toasts

/** A brief, non-blocking confirmation — "Saved to Gallery", "Saved to board". Nothing to tap. */
object Toasts {
    var text by mutableStateOf<String?>(null)
        private set
    private var serial = 0
    fun show(t: String) {
        val s = t.trim(); if (s.isEmpty()) return
        appScope.launch {
            val me = ++serial
            text = s
            delay((1400 + s.length * 38L).coerceIn(1400, 3600))
            if (me == serial) text = null
        }
    }
}

@Composable
private fun ToastHost() {
    val t = Toasts.text
    Box(Modifier.fillMaxSize().navigationBarsPadding().padding(bottom = 92.dp), contentAlignment = Alignment.BottomCenter) {
        AnimatedVisibility(t != null, enter = fadeIn(tween(200)), exit = fadeOut(tween(280))) {
            var last by remember { mutableStateOf("") }
            if (t != null) last = t
            Text(last, color = Color.White, style = T.subheadStrong, textAlign = TextAlign.Center,
                modifier = Modifier.padding(horizontal = 24.dp).widthIn(max = 460.dp)
                    .background(Color(0xF22C2C2E), RoundedCornerShape(22.dp)).padding(horizontal = 20.dp, vertical = 13.dp))
        }
    }
}

// ---------------------------------------------------------------- background downloads, on screen

/** A small floating progress bar while a board saves in the background (the notification has it too). */
@Composable
private fun DownloadPill(modifier: Modifier) {
    val ctx = LocalContext.current
    val wm = remember { WorkManager.getInstance(ctx) }
    val infos by wm.getWorkInfosByTagFlow(DownloadWorker.TAG).collectAsState(initial = emptyList())
    // announce each run that finishes while the app is open, once
    val announced = remember { mutableStateOf<Set<java.util.UUID>?>(null) }
    LaunchedEffect(infos) {
        val finished = infos.filter { it.state.isFinished }
        val seen = announced.value
        if (seen == null) { announced.value = finished.map { it.id }.toSet(); return@LaunchedEffect }
        for (w in finished) if (w.id !in seen) {
            when (w.state) {
                WorkInfo.State.SUCCEEDED, WorkInfo.State.FAILED -> w.outputData.getString("summary")?.let { Toasts.show(it) }
                WorkInfo.State.CANCELLED -> Toasts.show("Stopped saving.")
                else -> {}
            }
        }
        announced.value = seen + finished.map { it.id }
    }
    val running = infos.firstOrNull { it.state == WorkInfo.State.RUNNING || it.state == WorkInfo.State.ENQUEUED } ?: return
    val p = running.progress
    val done = p.getInt("done", 0); val total = p.getInt("total", 0)
    val label = p.getString("label") ?: "pins"
    Row(modifier.padding(horizontal = 20.dp).widthIn(max = 480.dp).fillMaxWidth()
        .background(Color(0xF2181818), RoundedCornerShape(18.dp)).padding(start = 16.dp, end = 4.dp, top = 6.dp, bottom = 6.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(if (total > 0) "Saving “$label” · $done of $total" else "Finding pins in “$label”…",
                color = Color.White, style = type(14, FontWeight.SemiBold), maxLines = 1, overflow = TextOverflow.Ellipsis)
            Spacer(Modifier.height(6.dp))
            if (total > 0) LinearProgressIndicator(progress = { done.toFloat() / total }, color = Style.accent, trackColor = Style.faint, modifier = Modifier.fillMaxWidth().height(3.dp))
            else LinearProgressIndicator(color = Style.accent, trackColor = Style.faint, modifier = Modifier.fillMaxWidth().height(3.dp))
        }
        TextAction("Stop", Style.accent) { wm.cancelWorkById(running.id) }
    }
}

/** Start a background download, asking for notification permission first. */
fun startDownload(block: () -> Unit) {
    MainActivity.current?.askNotificationsIfNeeded()
    block()
    Toasts.show("Saving in the background — you can leave the app.")
}
