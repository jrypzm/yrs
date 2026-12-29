// Pearl: modified from Lotus by dn0ne (GPL-3.0). Songs, Albums, Playlists.
package com.dn0ne.player.ui

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.nestedscroll.NestedScrollConnection
import androidx.compose.ui.input.nestedscroll.NestedScrollSource
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.Velocity
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.dn0ne.player.R
import com.dn0ne.player.app.domain.track.Playlist
import com.dn0ne.player.app.domain.track.Track
import com.dn0ne.player.app.presentation.LOVED
import com.dn0ne.player.app.presentation.PlayerScreenEvent
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

// ---------- shared rows and words ----------

/** A symbol in a 48 dp place to press. Its visible edge sits a fixed step in, so symbols line up with words. */
@Composable
fun IconTap(icon: ImageVector, label: String, modifier: Modifier = Modifier, color: Color = Ink.White, onClick: () -> Unit) {
    val h = rememberHaptics()
    Box(
        modifier
            .size(48.dp)
            .semantics { contentDescription = label; role = Role.Button }
            .press(shrink = true) { h.click(); onClick() }
            .padding(start = ((48f - MARK) / 2f).dp),
        contentAlignment = Alignment.CenterStart,
    ) { Glyph(icon, color) }
}

/** The one header: a symbol on the left, a quiet name in the middle, a word or a symbol on the right. */
@Composable
fun Bar(title: String, start: @Composable () -> Unit = {}, end: @Composable () -> Unit = {}) {
    Box(Modifier.fillMaxWidth().background(Ink.Black).statusBarsPadding().height(60.6.dp)) {
        Box(Modifier.align(Alignment.CenterStart).padding(start = (24f - (48f - MARK) / 2f).dp)) { start() }
        Txt(
            title.uppercase(), Type.caps.copy(textAlign = TextAlign.Center), maxLines = 1, overflow = TextOverflow.Ellipsis,
            modifier = Modifier.align(Alignment.Center).fillMaxWidth().padding(horizontal = 84.dp),
        )
        Box(Modifier.align(Alignment.CenterEnd)) { end() }
    }
}

/**
 * A page whose header leaves with the list and comes back as soon as you scroll up.
 * It moves with the finger, and never stops halfway. [scrolled] is how far the list is from its top, in pixels.
 */
@Composable
fun Tucked(scrolled: () -> Int, bar: @Composable () -> Unit, content: @Composable (top: Dp) -> Unit) {
    val high = with(LocalDensity.current) { 60.6.dp.toPx() }
    val scope = rememberCoroutineScope()
    val shift = remember { Animatable(0f) }
    val far by rememberUpdatedState(scrolled)
    val watch = remember(high) {
        object : NestedScrollConnection {
            override fun onPostScroll(consumed: Offset, available: Offset, source: NestedScrollSource): Offset {
                if (consumed.y != 0f) {
                    val to = (shift.value + consumed.y).coerceIn(-high, 0f)
                    if (to != shift.value) scope.launch(start = CoroutineStart.UNDISPATCHED) { shift.snapTo(to) }
                }
                return Offset.Zero
            }

            override suspend fun onPostFling(consumed: Velocity, available: Velocity): Velocity {
                if (shift.value != 0f && shift.value != -high) {
                    val hide = shift.value < -high / 2f && far() > high
                    scope.launch { shift.animateTo(if (hide) -high else 0f, spring(1f, 700f)) }
                }
                return Velocity.Zero
            }
        }
    }
    // back at the top for any reason, such as a new order or a shorter list
    LaunchedEffect(Unit) { snapshotFlow { far() == 0 }.collect { if (it && shift.value != 0f) shift.animateTo(0f, spring(1f, 700f)) } }
    Box(Modifier.fillMaxSize().nestedScroll(watch)) {
        content(barHeight())
        Box(Modifier.graphicsLayer { translationY = shift.value }) { bar() }
        // the clock and battery keep their black ground
        Box(Modifier.fillMaxWidth().background(Ink.Black).statusBarsPadding())
    }
}

/** Far enough down counts as far: only the first row's worth has to be exact. */
fun LazyListState.scrolled(): Int = if (firstVisibleItemIndex > 0) Int.MAX_VALUE else firstVisibleItemScrollOffset

@Composable
fun barHeight(): Dp = with(LocalDensity.current) { WindowInsets.statusBars.getTop(this).toDp() } + 60.6.dp

/** The three dots at the end of a header. */
@Composable
fun BarDots(label: String, onClick: () -> Unit) =
    IconTap(Glyph.More, label, Modifier.padding(end = (24f - (48f - MARK) / 2f).dp), onClick = onClick)

/** A word at the end of a header, ending on the margin. */
@Composable
fun BarWord(text: String, color: Color, onClick: () -> Unit) {
    val h = rememberHaptics()
    val c by animateColorAsState(color, tween(160), label = "word")
    Txt(
        text, Type.act, color = { c },
        modifier = Modifier
            .semantics { role = Role.Button }
            .press { h.click(); onClick() }
            .padding(start = 20.dp, end = 24.dp, top = 15.dp, bottom = 15.dp),
    )
}

/** Song over artist. Both lines have a set height, so a name in another alphabet can't push the other one. */
@Composable
fun Names(track: Track, modifier: Modifier = Modifier) {
    // larger text needs all the room its letters ask for
    val steady = LocalDensity.current.fontScale <= 1f
    Column(modifier) {
        Txt(track.name, Type.title, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = if (steady) Modifier.height(20.dp) else Modifier)
        Spacer(Modifier.height(4.dp))
        Txt(track.who, Type.sub, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = if (steady) Modifier.height(18.dp) else Modifier)
    }
}

@Composable
fun Act(text: String, modifier: Modifier = Modifier, color: Color = Ink.White, style: TextStyle = Type.act, onClick: () -> Unit) {
    val h = rememberHaptics()
    Txt(
        text, style.copy(color = color),
        modifier = modifier
            .semantics { role = Role.Button }
            .press { h.click(); onClick() }
            .padding(vertical = 14.dp),
    )
}

@Composable
fun Meta(text: String, modifier: Modifier = Modifier) {
    Txt(text.uppercase(), Type.meta, modifier = modifier, maxLines = 1)
}

@Composable
fun SongRow(
    track: Track,
    playing: Boolean,
    onClick: () -> Unit,
    onLong: () -> Unit,
    modifier: Modifier = Modifier,
    number: String? = null,
    trailing: (@Composable () -> Unit)? = null,
) {
    val accent = LocalAccent.current
    val h = rememberHaptics()
    Row(
        modifier
            .fillMaxWidth()
            .height(if (number != null) 60.dp else 72.dp)
            .press(onLongClick = { h.hold(); onLong() }) { h.click(); onClick() }
            .padding(horizontal = 24.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (number != null) {
            Txt(number, Type.time.copy(fontSize = 15.sp, color = if (playing) accent else Ink.Dim, textAlign = TextAlign.Start), modifier = Modifier.width(30.dp))
        } else {
            Cover(track, 50.dp, 7.dp)
            Spacer(Modifier.width(16.dp))
        }
        if (number == null) Names(track, Modifier.weight(1f))
        else Txt(track.name, Type.title, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
        if (trailing != null) trailing() else {
            Spacer(Modifier.width(12.dp))
            Txt(clock(track.duration.toLong()), Type.time.copy(fontSize = 13.sp, color = if (playing) accent else Ink.Dim))
        }
    }
}

/** A calm empty page: a headline, one line of help, and at most two things to do. */
@Composable
fun Quiet(title: String, body: String, modifier: Modifier = Modifier, actions: @Composable () -> Unit = {}) {
    Column(modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 36.dp)) {
        Txt(title, Type.big)
        Spacer(Modifier.height(10.dp))
        Txt(body, Type.body, modifier = Modifier.widthIn(max = 340.dp))
        Spacer(Modifier.height(14.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(24.dp)) { actions() }
    }
}

// ---------- the home: just the songs ----------

@Composable
fun Home(ui: Ui, bottom: Dp) {
    val tracks by ui.vm.trackList.collectAsState()
    val state by ui.calm.collectAsState()
    if (tracks.isEmpty()) { EmptyLibrary(ui); return }
    val everything = remember(tracks) { Playlist(name = null, trackList = tracks) }
    Tucked({ ui.songs.scrolled() }, bar = {
        Box {
            Bar("", end = {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Act("Search") { ui.go(Page.Search) }
                    Spacer(Modifier.width(8.dp))
                    BarDots("More") { ui.panel = Panel.Menu }
                }
            })
            val count = songs(tracks.size)
            val air = with(LocalDensity.current) { bearing(count, Type.meta, R.font.inter_semibold).first.toDp() }
            Meta(count, Modifier.align(Alignment.BottomStart).padding(start = 24.dp - air).height(60.6.dp).wrapContentHeight())
        }
    }) { top ->
        LazyColumn(state = ui.songs, contentPadding = PaddingValues(top = top + 3.dp, bottom = bottom), modifier = Modifier.fillMaxSize().testTag("songs")) {
            items(tracks, key = { it.uri.toString() }, contentType = { "song" }) { t ->
                SongRow(
                    t, playing = state.currentTrack?.uri == t.uri,
                    onClick = { ui.vm.onEvent(PlayerScreenEvent.OnTrackClick(t, everything)) },
                    onLong = { ui.panel = Panel.Song(t) },
                )
            }
        }
    }
}

@Composable
private fun EmptyLibrary(ui: Ui) {
    // Give the first read of the library a moment before saying it is empty.
    var settled by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { delay(1600); settled = true }
    if (!settled) return
    Words("No music yet", "Put songs in your Music folder, or choose the folders to look in.") {
        Act("Choose folders", color = LocalAccent.current) { ui.go(Page.Folders) }
        Act("Look again", color = Ink.Mute) { ui.vm.refreshLibrary() }
    }
}

/** A page with nothing on it but a sentence, resting low where the thumb is. */
@Composable
fun Words(title: String, body: String, actions: @Composable () -> Unit) {
    Column(Modifier.fillMaxSize().navigationBarsPadding().padding(horizontal = 24.dp).padding(bottom = 128.dp), verticalArrangement = Arrangement.Bottom) {
        Txt(title, Type.big)
        Spacer(Modifier.height(10.dp))
        Txt(body, Type.body, modifier = Modifier.widthIn(max = 330.dp))
        Spacer(Modifier.height(14.dp))
        Row(horizontalArrangement = Arrangement.spacedBy(28.dp)) { actions() }
    }
}

fun albumArtist(a: Playlist): String {
    a.trackList.firstNotNullOfOrNull { it.albumArtist?.takeIf { s -> s.isNotBlank() } }?.let { return it }
    val who = a.trackList.map { it.who }.distinct()
    return if (who.size > 1) "Various artists" else who.firstOrNull() ?: "Unknown artist"
}

fun summary(p: Playlist): String =
    if (p.trackList.isEmpty()) "Empty" else songs(p.trackList.size) + " · " + span(p.trackList.sumOf { it.duration.toLong() })

fun newPlaylist(ui: Ui, then: (String) -> Unit = {}) {
    ui.panel = Panel.Name("New playlist", "") { name ->
        val clean = name.trim()
        val taken = ui.vm.playlists.value.any { it.name.equals(clean, ignoreCase = true) } || clean.equals(LOVED, true)
        if (clean.isEmpty()) return@Name
        if (taken) { ui.say("There is already a playlist called $clean"); return@Name }
        ui.vm.onEvent(PlayerScreenEvent.OnCreatePlaylistClick(clean))
        then(clean)
    }
}
