// Pearl: modified from Lotus by dn0ne (GPL-3.0). An album, a playlist, search, settings, folders.
package com.dn0ne.player.ui

import androidx.compose.foundation.text.BasicText
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.min
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.style.TextAlign
import com.dn0ne.player.R
import android.os.Environment
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.dn0ne.player.app.domain.track.Playlist
import com.dn0ne.player.app.domain.track.Track
import com.dn0ne.player.app.domain.track.filterTracks
import com.dn0ne.player.app.presentation.LOVED
import com.dn0ne.player.app.presentation.PlayerScreenEvent
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import sh.calvin.reorderable.ReorderableItem
import sh.calvin.reorderable.rememberReorderableLazyListState

@Composable
private fun BackTap(ui: Ui) = IconTap(Glyph.Back, "Back") { ui.back() }

@Composable
private fun Hair() = Box(Modifier.fillMaxWidth().padding(horizontal = 24.dp).height(1.dp).background(Ink.Hair))

// ---------- an album ----------

@Composable
fun AlbumPage(ui: Ui, name: String?, bottom: Dp) {
    val albums by ui.vm.albumPlaylists.collectAsState()
    val state by ui.calm.collectAsState()
    val album = albums.firstOrNull { it.name == name }
    if (album == null) {
        Column(Modifier.fillMaxSize()) {
            Bar("Album", start = { BackTap(ui) })
            Quiet("This album is gone", "Its songs are no longer on this phone, or are outside the folders Pearl looks in.")
        }
        return
    }
    val tracks = remember(album) { albumOrder(album.trackList) }
    val list = remember(tracks) { Playlist(albumTitle(name), tracks) }
    val year = tracks.firstNotNullOfOrNull { it.year?.takeIf { y -> y.isNotBlank() && y != "0" } }
    val length = tracks.sumOf { it.duration.toLong() }
    val lossless = tracks.isNotEmpty() && tracks.all { it.lossless }
    val numbered = tracks.all { it.trackNumber?.substringBefore('/')?.toIntOrNull() != null }
    LazyColumn(Modifier.fillMaxSize(), contentPadding = PaddingValues(bottom = bottom)) {
        item(key = "top") { Bar("Album", start = { BackTap(ui) }, end = { BarDots("More") { ui.panel = Panel.AlbumMenu(name) } }) }
        item(key = "head") {
            Column(Modifier.padding(start = 24.dp, end = 24.dp, top = 12.dp)) {
                Cover(tracks.firstOrNull(), 180.dp, 12.dp, letterOf = albumTitle(name))
                Spacer(Modifier.height(24.dp))
                Txt(albumTitle(name), Type.page)
                Spacer(Modifier.height(4.dp))
                Txt(albumArtist(album), Type.artist.copy(color = Ink.White))
                Spacer(Modifier.height(10.dp))
                Meta(listOfNotNull("Album", year, if (lossless) "Lossless" else null).joinToString(" · "))
                Row(Modifier.padding(top = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                    Act("Play") { ui.vm.playAll(list) }
                }
                Spacer(Modifier.height(4.dp))
            }
            Hair()
            Spacer(Modifier.height(6.dp))
        }
        itemsIndexed(tracks, key = { _, t -> t.uri.toString() }) { i, t ->
            val n = if (numbered) (t.trackNumber!!.substringBefore('/').toInt() % 1000).toString() else "${i + 1}"
            SongRow(
                t, playing = state.currentTrack?.uri == t.uri, number = n,
                onClick = { ui.vm.onEvent(PlayerScreenEvent.OnTrackClick(t, list)) },
                onLong = { ui.panel = Panel.Song(t) },
            )
        }
        item(key = "foot") {
            Txt(
                listOfNotNull(year, "${songs(tracks.size)}, ${spanWords(length)}").joinToString(" · "),
                Type.small.copy(fontSize = 12.5.sp), modifier = Modifier.padding(start = 24.dp, end = 24.dp, top = 18.dp, bottom = 24.dp),
            )
        }
    }
}

// ---------- a playlist ----------

@Composable
fun ListPage(ui: Ui, name: String, bottom: Dp) {
    val lists by ui.vm.playlists.collectAsState()
    val state by ui.calm.collectAsState()
    val accent = LocalAccent.current
    val found = lists.firstOrNull { it.name == name }
    val p = found ?: Playlist(name, emptyList())
    var editing by rememberSaveable(name) { mutableStateOf(false) }
    val h = rememberHaptics()

    val rows = remember(p.trackList, editing) { mutableStateListOf<Track>().apply { addAll(p.trackList) } }
    val listState = rememberLazyListState()
    val reorder = rememberReorderableLazyListState(listState) { from, to ->
        val a = rows.indexOfFirst { it.uri.toString() == from.key }
        val b = rows.indexOfFirst { it.uri.toString() == to.key }
        if (a >= 0 && b >= 0) { rows.add(b, rows.removeAt(a)); h.tick() }
    }
    fun finish() {
        editing = false
        if (found != null && rows.toList() != p.trackList) ui.vm.onEvent(PlayerScreenEvent.OnPlaylistReorder(rows.toList(), found))
    }
    // leaving mid-edit keeps the new order
    val keep by androidx.compose.runtime.rememberUpdatedState({ if (editing) finish() })
    androidx.compose.runtime.DisposableEffect(name) { onDispose { keep() } }
    Tucked({ listState.scrolled() }, bar = {
        Bar(
            name, start = { BackTap(ui) },
            end = {
                if (found != null && p.trackList.isNotEmpty()) {
                    BarWord(if (editing) "Done" else "Edit", if (editing) accent else Ink.Mute) { if (editing) finish() else editing = true }
                }
            },
        )
    }) { top ->
        LazyColumn(Modifier.fillMaxSize(), state = listState, contentPadding = PaddingValues(top = top + 3.dp, bottom = bottom)) {
            if (p.trackList.isEmpty()) {
                item(key = "empty") {
                    Txt(
                        if (name == LOVED) "Tap the heart in the player and the song lands here." else "Nothing in here yet.",
                        Type.body, modifier = Modifier.padding(horizontal = 24.dp, vertical = 14.dp),
                    )
                }
            }
            if (editing) {
                items(rows, key = { it.uri.toString() }) { t ->
                    ReorderableItem(reorder, key = t.uri.toString()) { dragging ->
                        MovingRow(t, dragging, Modifier.draggableHandle(onDragStarted = { h.hold() }, onDragStopped = { h.tick() })) {
                            IconTap(Glyph.Close, "Remove ${t.name}", color = Ink.Mute) {
                                rows.remove(t)
                                if (found != null) ui.vm.onEvent(PlayerScreenEvent.OnRemoveFromPlaylist(listOf(t), found))
                                if (rows.isEmpty()) editing = false
                            }
                        }
                    }
                }
            } else {
                items(p.trackList, key = { it.uri.toString() }) { t ->
                    SongRow(
                        t, playing = state.currentTrack?.uri == t.uri,
                        onClick = { ui.vm.onEvent(PlayerScreenEvent.OnTrackClick(t, p)) },
                        onLong = { ui.panel = Panel.Song(t, from = p) },
                    )
                }
            }
        }
    }
}

// ---------- search ----------

/** A header you type in: a symbol, the words, and one word at the end. */
@Composable
private fun SearchBar(q: String, onChange: (String) -> Unit, focus: FocusRequester, start: @Composable () -> Unit, end: @Composable () -> Unit) {
    val keys = LocalSoftwareKeyboardController.current
    Box {
        Bar("", start = start, end = end)
        Box(Modifier.align(Alignment.BottomStart).height(60.6.dp).padding(start = 64.5.dp, end = 86.dp), contentAlignment = Alignment.CenterStart) {
            BasicTextField(
                q, onChange,
                textStyle = Type.big,
                cursorBrush = SolidColor(LocalAccent.current),
                singleLine = true,
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                keyboardActions = androidx.compose.foundation.text.KeyboardActions(onSearch = { keys?.hide() }),
                decorationBox = { inner -> Box { if (q.isEmpty()) Txt("Search", Type.big.copy(color = Ink.Off)); inner() } },
                modifier = Modifier.fillMaxWidth().focusRequester(focus).semantics { contentDescription = "Search" },
            )
        }
    }
}

/** What [q] finds, and the words that answer belongs to, so "Nothing found" never flashes while still looking. */
@Composable
private fun rememberFound(q: String, tracks: List<Track>, empty: List<Track>): Pair<String, List<Track>> {
    var found by remember { mutableStateOf("" to empty) }
    LaunchedEffect(q, tracks) {
        val t = q.trim()
        if (t.isNotEmpty()) delay(90)
        found = t to if (t.isEmpty()) empty else withContext(Dispatchers.Default) { tracks.filterTracks(t) }
    }
    return found
}

@Composable
fun SearchPage(ui: Ui, bottom: Dp) {
    val tracks by ui.vm.trackList.collectAsState()
    val state by ui.calm.collectAsState()
    var q by rememberSaveable { mutableStateOf("") }
    val focus = remember { FocusRequester() }
    val keys = LocalSoftwareKeyboardController.current
    LaunchedEffect(Unit) { delay(150); runCatching { focus.requestFocus() } }
    val (searched, found) = rememberFound(q, tracks, emptyList())
    val list = rememberLazyListState()
    LaunchedEffect(searched) { list.scrollToItem(0) }
    Tucked({ list.scrolled() }, bar = {
        SearchBar(q, { q = it }, focus, start = { BackTap(ui) }, end = { if (q.isNotEmpty()) BarWord("Clear", Ink.Mute) { q = "" } })
    }) { top ->
        LazyColumn(Modifier.fillMaxSize().imePadding(), state = list, contentPadding = PaddingValues(top = top + 3.dp, bottom = bottom)) {
            if (q.isNotBlank() && searched == q.trim() && found.isEmpty()) {
                item { Quiet("Nothing found", "No song or artist matches “${q.trim()}”.") }
            }
            if (found.isNotEmpty()) {
                val all = Playlist(null, found)
                items(found, key = { "s:" + it.uri }, contentType = { "song" }) { t ->
                    SongRow(
                        t, playing = state.currentTrack?.uri == t.uri,
                        onClick = { keys?.hide(); ui.vm.onEvent(PlayerScreenEvent.OnTrackClick(t, all)) },
                        onLong = { ui.panel = Panel.Song(t) },
                    )
                }
            }
        }
    }
}

// ---------- add songs to Up next ----------

/** Every song, with a plus. Type to narrow it down; tap to add, tap again to take it out. */
@Composable
fun AddLayer(ui: Ui) {
    val tracks by ui.vm.trackList.collectAsState()
    val state by ui.calm.collectAsState()
    var q by remember { mutableStateOf("") }
    val focus = remember { FocusRequester() }
    val accent = LocalAccent.current
    val h = rememberHaptics()
    val (searched, found) = rememberFound(q, tracks, tracks)
    val list = rememberLazyListState()
    LaunchedEffect(searched) { list.scrollToItem(0) }
    val inLine = remember(state.queue) { state.queue.picks.mapTo(HashSet()) { it.uri } }
    Box(Modifier.fillMaxSize().background(Ink.Black)) {
        Tucked({ list.scrolled() }, bar = {
            SearchBar(q, { q = it }, focus, start = { IconTap(Glyph.Back, "Back to up next") { ui.layer = Layer.UpNext } }, end = { BarWord("Done", accent) { ui.layer = Layer.UpNext } })
        }) { top ->
            LazyColumn(Modifier.fillMaxSize().imePadding(), state = list, contentPadding = PaddingValues(top = top + 3.dp, bottom = 40.dp) + navPad()) {
                if (searched.isNotEmpty() && searched == q.trim() && found.isEmpty()) {
                    item { Quiet("Nothing found", "No song or artist matches “$searched”.") }
                }
                items(found, key = { it.uri.toString() }, contentType = { "song" }) { t ->
                    val now = state.currentTrack?.uri == t.uri
                    val added = t.uri in inLine
                    SongRow(
                        t, playing = now,
                        onClick = { if (!now) { h.click(); if (added) ui.vm.unpick(t) else ui.vm.pick(t) } },
                        onLong = { ui.panel = Panel.Song(t) },
                        modifier = Modifier.semantics { stateDescription = if (now) "Playing now" else if (added) "In Up next" else "Not in Up next" },
                    ) {
                        Spacer(Modifier.width(16.dp))
                        when {
                            now -> Txt("Playing", Type.sub.copy(fontSize = 13.sp, color = accent))
                            added -> Glyph(Glyph.Check, accent)
                            else -> Glyph(Glyph.Plus, Ink.Mute)
                        }
                    }
                }
            }
        }
    }
}

// ---------- settings: few, honest, calm ----------

@Composable
fun SetRow(title: String, sub: String? = null, value: String, on: Boolean = true, onClick: () -> Unit) {
    val h = rememberHaptics()
    val c by animateColorAsState(if (on) Ink.White else Ink.Off, tween(160), label = "v")
    Row(
        Modifier.fillMaxWidth().heightIn(min = 72.dp)
            .semantics(mergeDescendants = true) { role = Role.Button }
            .press { h.click(); onClick() }.padding(horizontal = 24.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Txt(title, Type.setting)
            if (sub != null) { Spacer(Modifier.height(3.dp)); Txt(sub, Type.sub.copy(fontSize = 13.sp), maxLines = 2, overflow = TextOverflow.Ellipsis) }
        }
        Spacer(Modifier.width(20.dp))
        Txt(value, Type.setting.copy(fontSize = 16.sp, fontWeight = androidx.compose.ui.text.font.FontWeight.Medium), color = { c })
    }
}

@Composable
fun SettingsPage(ui: Ui, bottom: Dp) {
    val s = ui.vm.settings
    val cover by s.useAlbumArtColor.collectAsState()
    val onOpen by s.scanOnAppLaunch.collectAsState()
    val music by s.scanMusicFolder.collectAsState()
    val extra by s.extraScanFolders.collectAsState()
    val clean by s.cleanNames.collectAsState()
    var restart by remember { mutableStateOf(s.jumpToBeginning) }
    var short by remember { mutableStateOf(s.ignoreShortTracks) }
    val names = listOfNotNull(if (music) "Music" else null) + extra.map { it.substringAfterLast('/') }
    val folders = when {
        names.isEmpty() -> "None chosen"
        names.size > 3 -> "${names[0]}, ${names[1]} and ${names.size - 2} more"
        else -> names.joinToString(", ")
    }
    val list = rememberLazyListState()
    Tucked({ list.scrolled() }, bar = { Bar("Settings", start = { BackTap(ui) }) }) { top ->
        LazyColumn(Modifier.fillMaxSize(), state = list, contentPadding = PaddingValues(top = top + 3.dp, bottom = bottom + 24.dp)) {
            item {
                SetRow("Folders", folders, "Edit", false) { ui.go(Page.Folders) }
                SetRow("Skip short files", "Under 30 seconds", if (short) "On" else "Off", short) { short = !short; s.ignoreShortTracks = short; ui.vm.rereadLibrary() }
                SetRow("Look for new music on open", null, if (onOpen) "On" else "Off", onOpen) { s.updateScanOnAppLaunch(!onOpen) }
                SetRow("Previous starts the song again", "After the first three seconds", if (restart) "On" else "Off", restart) {
                    restart = !restart; s.jumpToBeginning = restart
                }
                SetRow("Colour from the cover", "One tone from the artwork", if (cover) "On" else "Off", cover) { s.updateUseAlbumArtColor(!cover) }
                SetRow("Clean song names", "Only on screen. Files never change", if (clean) "On" else "Off", clean) { s.updateCleanNames(!clean) }
                SetRow("About", null, "Read", false) { ui.go(Page.About) }
            }
        }
    }
}

// ---------- about ----------

private val Book = FontFamily(Font(R.font.garamond), Font(R.font.garamond_italic, style = FontStyle.Italic))
private val book = TextStyle(fontFamily = Book, fontSize = 18.sp, lineHeight = 25.sp, letterSpacing = 0.05.em, color = Ink.White, textAlign = TextAlign.Center)

/** Words between stars are set in italics, with swash capitals. */
private fun set(text: String) = buildAnnotatedString {
    text.split('*').forEachIndexed { i, part ->
        if (i % 2 == 0) append(part) else withStyle(SpanStyle(fontStyle = FontStyle.Italic, fontFeatureSettings = "swsh", letterSpacing = 0.03.em)) { append(part) }
    }
}

/** Set like a page in a book: lines that widen, a block, lines that narrow down to the flower. */
@Composable
fun AboutPage(ui: Ui, bottom: Dp) {
    val list = rememberLazyListState()
    val ctx = LocalContext.current
    val version = remember { runCatching { ctx.packageManager.getPackageInfo(ctx.packageName, 0).versionName }.getOrNull().orEmpty() }
    Tucked({ list.scrolled() }, bar = { Bar("", start = { BackTap(ui) }) }) { top ->
        BoxWithConstraints(Modifier.fillMaxSize()) {
            // the flower fills the width, and gives way on a phone held sideways; the picture around it is wide and black
            val flower = min(maxWidth - 24.dp, 400.dp)
            LazyColumn(Modifier.fillMaxSize(), state = list, contentPadding = PaddingValues(top = top, bottom = bottom)) {
                item {
                    Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
                        Txt("ABOUT", TextStyle(fontFamily = FontFamily(Font(R.font.cinzel)), fontSize = 50.sp, letterSpacing = 0.01.em, color = Ink.White), modifier = Modifier.padding(top = 18.dp))
                        BasicText(set("A\nmusic player\nfor the *Songs Already*\non your phone."), Modifier.padding(top = 30.dp), book)
                        BasicText(
                            set("I’ve listened to music OFFLINE for years and tried a lot of players. *Lotus* came closest to what I wanted, so I built PEARL from it and kept working on it until it felt *Perfect to Me*."),
                            Modifier.padding(top = 30.dp).padding(horizontal = 40.dp).widthIn(max = 400.dp), book.copy(textAlign = TextAlign.Justify),
                        )
                        BasicText(set("Somewhere along the way the\n*Obsession* became *Art*, and the\nart became a place\nto listen to\n*Music*."), Modifier.padding(top = 30.dp), book)
                        Box(Modifier.padding(top = 26.dp).size(flower, flower * 1.065f).clipToBounds(), Alignment.Center) {
                            Image(painterResource(R.drawable.lily), null, Modifier.wrapContentSize(unbounded = true).requiredSize(flower * 1.675f))
                        }
                        Txt("Version $version, based on Lotus by dn0ne, GPL-3.0", book.copy(fontSize = 13.sp, color = Ink.Mute), modifier = Modifier.padding(top = 26.dp, bottom = 18.dp))
                    }
                }
            }
        }
    }
}

// ---------- folders ----------

@Composable
fun FoldersList(ui: Ui, find: suspend () -> Map<String, Int>) {
    val s = ui.vm.settings
    val music by s.scanMusicFolder.collectAsState()
    val extra by s.extraScanFolders.collectAsState()
    val search by ui.vm.search.collectAsState()
    var seen by remember { mutableStateOf<Map<String, Int>?>(null) }
    // looked up again after every folder searched, so new ones appear while the search goes on
    LaunchedEffect(search) { seen = withContext(Dispatchers.IO) { runCatching { find() }.getOrDefault(emptyMap()) } }
    val musicPath = remember { Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC)?.path.orEmpty() }
    val shown = remember(seen, extra) { foldersToShow(seen.orEmpty(), extra, musicPath) }
    fun inside(path: String) = seen.orEmpty().entries.sumOf { (p, n) -> if (p == path || p.startsWith("$path/")) n else 0 }

    val now = search
    SetRow(
        "Search the whole phone",
        when {
            now == null -> "Goes through every folder to find music"
            now.running -> if (now.of == 0) "Starting…" else "${now.folder}, ${now.number} of ${now.of}"
            now.found > 0 -> "Found ${songs(now.found).replace(" ", " new ")}"
            else -> "Nothing new. " + songs(seen.orEmpty().values.sum()) + " on this phone"
        },
        if (now?.running == true) "Stop" else "Search",
    ) { if (now?.running == true) ui.vm.stopSearch() else ui.vm.searchPhone() }
    SetRow("Music", if (seen == null) "Phone" else songs(inside(musicPath)) + " · Phone", if (music) "On" else "Off", music) { s.updateScanMusicFolder(!music); ui.vm.rereadLibrary() }
    shown.forEach { (path, count) ->
        val on = path in extra
        val fresh = now?.fresh?.any { it == path || it.startsWith("$path/") } == true
        SetRow(path.substringAfterLast('/'), (if (fresh) "New · " else "") + songs(count) + " · " + place(path.substringBeforeLast('/', "")), if (on) "On" else "Off", on) {
            s.updateExtraScanFolders(if (on) extra - path else extra + path)
            ui.vm.rereadLibrary()
        }
    }
    if (seen == null) Txt("Looking for folders with music…", Type.small, modifier = Modifier.padding(24.dp))
}

/** Folders with the most songs first. What lies inside Music or a folder that is on is counted there, not listed again. */
fun foldersToShow(found: Map<String, Int>, on: Set<String>, music: String): List<Pair<String, Int>> {
    fun covered(p: String) = p == music || p.startsWith("$music/") || on.any { p.startsWith("$it/") }
    return (found.keys + on).filter { it.isNotBlank() && !covered(it) }
        .map { p -> p to found.entries.sumOf { (f, n) -> if (f == p || (p in on && f.startsWith("$p/"))) n else 0 } }
        .sortedWith(compareBy({ -it.second }, { it.first.lowercase() }))
}

/** "/storage/emulated/0/Music/Sade" is "Phone / Music / Sade" to a person. */
fun place(folder: String): String {
    val phone = "/storage/emulated/0"
    return when {
        folder == phone -> "Phone"
        folder.startsWith("$phone/") -> "Phone / " + folder.removePrefix("$phone/").replace("/", " / ")
        folder.startsWith("/storage/") -> "Card / " + folder.removePrefix("/storage/").substringAfter('/', "").replace("/", " / ")
        else -> folder
    }.trimEnd(' ', '/')
}

@Composable
fun FoldersPage(ui: Ui, bottom: Dp, find: suspend () -> Map<String, Int>) {
    val list = rememberLazyListState()
    Tucked({ list.scrolled() }, bar = { Bar("Folders", start = { BackTap(ui) }, end = { BarWord("Add", Ink.Mute) { ui.outside.pickFolder() } }) }) { top ->
        LazyColumn(Modifier.fillMaxSize(), state = list, contentPadding = PaddingValues(top = top + 3.dp, bottom = bottom + 24.dp)) {
            item { FoldersList(ui, find) }
        }
    }
}
