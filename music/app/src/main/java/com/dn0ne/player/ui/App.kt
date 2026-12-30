// Pearl: modified from Lotus by dn0ne (GPL-3.0). The whole app in one place.
package com.dn0ne.player.ui

import android.os.SystemClock
import android.content.res.Configuration
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.displayCutout
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.union
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.grid.rememberLazyGridState
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import kotlinx.coroutines.flow.drop
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntSize
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.ui.unit.dp
import com.dn0ne.player.app.presentation.PlayerViewModel
import com.dn0ne.player.app.presentation.components.snackbar.SnackbarController
import kotlinx.coroutines.launch

/** Lets a test on a real phone take the app by the hand. Does nothing otherwise. */
internal var seen: (Ui) -> Unit = {}

@Composable
fun MusicApp(vm: PlayerViewModel, pins: Pins, outside: Outside, findFolders: suspend () -> Map<String, Int>) {
    val scope = rememberCoroutineScope()
    val pager = rememberPagerState { 3 }
    val songs = rememberLazyListState()
    val albums = rememberLazyGridState()
    val lists = rememberLazyListState()
    val ui = remember { Ui(vm, pins, outside, pager, songs, albums, lists, scope).also(seen) }
    val context = LocalContext.current
    val state by ui.calm.collectAsState()
    val useCover by vm.settings.useAlbumArtColor.collectAsState()
    val accent by rememberAccent(state.currentTrack, useCover)
    val clean by vm.settings.cleanNames.collectAsState()
    LaunchedEffect(clean) { Names.clean = clean }
    val saver by vm.settings.batterySaver.collectAsState()
    SideEffect { Saver.on = saver }
    LaunchedEffect(saver) { if (saver) Melted.forget() }
    val position = rememberPosition(ui)

    // the screen's speed follows what is happening: any list that scrolls, and the player on its way up or down
    val pacer = remember { Pacer(scope) { outside.pace(if (Saver.on && it == Pace.Fast) Pace.Steady else it) } }
    val scrolling = remember {
        object : NestedScrollConnection {
            override fun onPreScroll(available: Offset, source: NestedScrollSource): Offset { pacer.fast(); return Offset.Zero }
        }
    }
    LaunchedEffect(Unit) { snapshotFlow { ui.expand.value }.drop(1).collect { pacer.fast() } }

    // the phone is asked only when the mode changes, never at the start
    LaunchedEffect(Unit) { snapshotFlow { ui.full }.drop(1).collect { outside.full(it) } }

    LaunchedEffect(Unit) { SnackbarController.events.collect { ui.say(context.getString(it.message)) } }
    LaunchedEffect(ui.closePlayer) {
        if (ui.closePlayer) { ui.closePlayer = false; ui.expand.animateTo(0f, spring(0.9f, 360f)) }
    }

    // back: a sheet, then the queue, then the player, then the page, then Songs
    BackHandler(ui.panel != null) { ui.panel = null }
    BackHandler(ui.panel == null && ui.expand.targetValue > 0f) {
        if (ui.layer != Layer.None) ui.layer = if (ui.layer == Layer.Add) Layer.UpNext else Layer.None
        else scope.launch { ui.expand.animateTo(0f, spring(0.9f, 360f)) }
    }
    BackHandler(ui.panel == null && ui.expand.targetValue == 0f && (ui.stack.size > 1 || ui.pager.currentPage != 0)) {
        if (!ui.back()) scope.launch { ui.pager.animateScrollToPage(0, animationSpec = spring(0.9f, 380f)) }
    }

    val d = LocalDensity.current
    val nav = with(d) { WindowInsets.navigationBars.getBottom(d).toDp() }
    val bottom: Dp = if (state.currentTrack != null) 72.dp + nav + 8.dp else nav + 16.dp

    val pulse = rememberPulse(ui, pacer)

    CompositionLocalProvider(LocalAccent provides accent, LocalPulse provides pulse) {
        BoxWithConstraints(
                Modifier.fillMaxSize().background(Ink.Black).nestedScroll(scrolling).pointerInput(Unit) {
                    awaitPointerEventScope {
                        while (true) {
                            awaitPointerEvent(PointerEventPass.Initial)
                            ui.touched = SystemClock.uptimeMillis()
                            // up to speed when the finger lands, so the first moment of a scroll is already smooth
                            val calm = ui.panel != null || (ui.expand.value == 0f && (ui.page == Page.Settings || ui.page == Page.Folders || ui.page == Page.About))
                            if (calm) pacer.steady() else pacer.fast()
                        }
                    }
                }
        ) {
            val whole = IntSize(constraints.maxWidth, constraints.maxHeight)
            val sideways = lies(whole, d.density)
            // on its side and open, the player has the whole screen
            val alone = remember { mutableStateOf(false) }
            LaunchedEffect(sideways) {
                snapshotFlow { sideways && ui.expand.value > 0.5f }.collect { if (it != alone.value) { alone.value = it; outside.hush(it) } }
            }
            Box(Modifier.fillMaxSize().asideOfCamera()) {
                AnimatedContent(
                    ui.page,
                    Modifier.graphicsLayer {
                        // the library steps back a little as the player rises over it
                        val k = ui.expand.value
                        alpha = 1f - 0.55f * k
                        val sc = 1f - 0.03f * k
                        scaleX = sc; scaleY = sc
                    },
                    transitionSpec = {
                        val dir = if (ui.forward) 1 else -1
                        (slideInHorizontally(spring(0.92f, 420f)) { dir * it / 5 } + fadeIn(tween(220, 40))) togetherWith
                            (slideOutHorizontally(spring(0.92f, 420f)) { -dir * it / 8 } + fadeOut(tween(140)))
                    },
                    label = "page",
                ) { page ->
                    when (page) {
                        Page.Home -> Home(ui, bottom)
                        is Page.Album -> AlbumPage(ui, page.name, bottom)
                        is Page.List -> ListPage(ui, page.name, bottom)
                        Page.Search -> SearchPage(ui, bottom)
                        Page.Settings -> SettingsPage(ui, bottom)
                        Page.Folders -> FoldersPage(ui, bottom, findFolders)
                        Page.About -> AboutPage(ui, bottom)
                    }
                }
                PlayerLayer(ui, position, sideways, whole)
            }
            val open by remember { derivedStateOf { ui.expand.value > 0f } }
            if (sideways && open) Side(ui, position, whole)
            Box(Modifier.fillMaxSize().asideOfCamera()) {
                if (sideways) Queue(ui)
                val up by remember { derivedStateOf { ui.expand.value > 0.5f } }
                // beside the words, over the cover
                if (sideways && up) Box(Modifier.width(with(d) { reach(whole.width, whole.height, true).toDp() }).fillMaxHeight()) { Toast(ui, 10.dp) }
                else if (ui.full != Full.Focus) Toast(ui, if (up) nav + 120.dp else bottom)
                Panels(ui)
            }
            AnimatedVisibility(ui.focus, enter = fadeIn(tween(240)), exit = fadeOut(tween(260))) { Focus(ui, position) }
        }
    }
}

/**
 * On its side, the phone's camera sits in the left or right edge: everything keeps clear of it, and of the buttons
 * some phones have there. Upright both edges are free, so nothing changes.
 */
@Composable
private fun Modifier.asideOfCamera() =
    windowInsetsPadding(WindowInsets.displayCutout.union(WindowInsets.navigationBars).only(WindowInsetsSides.Horizontal))

/** First open: say what this is, ask for the music, then where it lives. */
@Composable
fun Welcome(ui: WelcomeUi, onDone: () -> Unit) {
    var step by rememberSaveable { mutableIntStateOf(if (ui.granted) 1 else 0) }
    LaunchedEffect(ui.granted) { if (ui.granted && step == 0) step = 1 }
    Box(Modifier.fillMaxSize().background(Ink.Black).asideOfCamera()) {
        AnimatedContent(step, transitionSpec = {
            (slideInHorizontally(spring(0.92f, 380f)) { it / 5 } + fadeIn(tween(240, 60))) togetherWith
                (slideOutHorizontally(spring(0.92f, 380f)) { -it / 8 } + fadeOut(tween(140)))
        }, label = "welcome") { s ->
            if (s == 0) {
                Words("Pearl", "The songs on this phone, played beautifully. Nothing leaves the phone.") {
                    Act("Allow access to music", color = Ink.Accent) { ui.ask() }
                }
            } else {
                Column(Modifier.fillMaxSize().navigationBarsPadding()) {
                    Bar("Where is your music?", end = { BarWord("Done", Ink.Accent, onDone) })
                    Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) {
                        ui.folders()
                        Act("Add a folder", Modifier.padding(horizontal = 24.dp, vertical = 8.dp), color = Ink.Mute) { ui.pick() }
                    }
                }
            }
        }
    }
}

class WelcomeUi(
    val granted: Boolean,
    val ask: () -> Unit,
    val pick: () -> Unit,
    val folders: @Composable () -> Unit,
)
