package app.opalin.ui.settings

import android.content.Intent
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Check
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Checkbox
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import app.opalin.container
import app.opalin.appVersion
import app.opalin.core.extra.SponsorBlock
import app.opalin.data.AppSettings
import app.opalin.data.SkipMode
import app.opalin.data.ThemeMode
import app.opalin.ui.LocalNav
import app.opalin.ui.LocalSettings
import app.opalin.ui.Screen
import app.opalin.ui.Tab
import app.opalin.ui.components.TopBar
import app.opalin.ui.player.label
import kotlinx.coroutines.launch
import java.io.File
import java.util.Locale

/** One pick-list dialog in flight: its title, options (label to value) and what to do on pick. */
private class Picker(val title: String, val options: List<Pair<String, Any?>>, val selected: Any?, val onPick: (Any?) -> Unit)

@Composable
fun SettingsScreen() {
    val ctx = LocalContext.current
    val c = ctx.container
    val nav = LocalNav.current
    val s = LocalSettings.current
    val scope = rememberCoroutineScope()
    var picker by remember { mutableStateOf<Picker?>(null) }
    var listEdit by remember { mutableStateOf<String?>(null) }
    fun update(f: (AppSettings) -> AppSettings) { scope.launch { c.settings.update(f) } }

    Column(Modifier.fillMaxSize()) {
        TopBar("Settings", onBack = { nav.pop() })
        LazyColumn(Modifier.fillMaxSize()) {
            item { Section("Look") }
            item {
                Choice("Theme", themeName(s.theme)) {
                    picker = Picker("Theme", ThemeMode.entries.map { themeName(it) to it }, s.theme) { v -> update { it.copy(theme = v as ThemeMode) } }
                }
            }
            item {
                Choice("Open on", s.launchTab.label) {
                    picker = Picker("Open on", Tab.entries.map { it.label to it }, s.launchTab) { v -> update { it.copy(launchTab = v as Tab) } }
                }
            }
            item { Toggle("Shorts tab", s.showShortsTab) { on -> update { it.copy(showShortsTab = on) } } }

            item { Section("Playback") }
            item {
                Choice("Quality on Wi-Fi", "Up to ${s.quality.wifiMax}p") {
                    picker = Picker("Quality on Wi-Fi", heights.map { "Up to ${it}p" to it }, s.quality.wifiMax) { v -> update { it.copy(quality = it.quality.copy(wifiMax = v as Int)) } }
                }
            }
            item {
                Choice("Quality on mobile data", "Up to ${s.quality.cellMax}p") {
                    picker = Picker("Quality on mobile data", heights.map { "Up to ${it}p" to it }, s.quality.cellMax) { v -> update { it.copy(quality = it.quality.copy(cellMax = v as Int)) } }
                }
            }
            item { Toggle("Prefer HDR", s.quality.preferHdr, "Play the HDR version when a video has one") { on -> update { it.copy(quality = it.quality.copy(preferHdr = on)) } } }
            item { Toggle("Use AV1", s.av1, "Smaller streams; turn off if videos stutter") { on -> update { it.copy(av1 = on) } } }
            item { Toggle("Autoplay", s.autoplay, "Play a related video when one ends") { on -> update { it.copy(autoplay = on) } } }
            item { Toggle("Background play", s.backgroundPlay, "Keep playing when you leave the app or lock the screen") { on -> update { it.copy(backgroundPlay = on) } } }
            item { Toggle("Captions on by default", s.captionsByDefault) { on -> update { it.copy(captionsByDefault = on) } } }
            item {
                Choice("Dubbed audio", s.dubLanguage?.let(::langName) ?: "Original") {
                    val langs = listOf(null, Locale.getDefault().language, "en", "es", "fr", "de", "pt", "hi", "ar", "ja", "ko", "it", "ru", "id", "tr").distinct()
                    picker = Picker("Dubbed audio", langs.map { (it?.let(::langName) ?: "Original") to it }, s.dubLanguage) { v -> update { it.copy(dubLanguage = v as String?) } }
                }
            }
            item {
                Choice("Stream source", s.source) {
                    picker = Picker("Stream source", c.sources.keys.map { it to it }, s.source) { v -> update { it.copy(source = v as String) } }
                }
            }

            item { Section("SponsorBlock") }
            item {
                Choice("When a segment starts", skipName(s.skipMode)) {
                    picker = Picker("When a segment starts", SkipMode.entries.map { skipName(it) to it }, s.skipMode) { v -> update { it.copy(skipMode = v as SkipMode) } }
                }
            }
            SponsorBlock.CATEGORIES.filter { it != "poi_highlight" }.forEach { cat ->
                item(cat) {
                    Row(Modifier.fillMaxWidth().clickable { update { it.copy(sponsorCategories = it.sponsorCategories.toggle(cat)) } }.padding(horizontal = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                        Checkbox(checked = cat in s.sponsorCategories, onCheckedChange = { update { it.copy(sponsorCategories = it.sponsorCategories.toggle(cat)) } })
                        Text("Skip ${label(cat)}", style = MaterialTheme.typography.bodyLarge)
                    }
                }
            }

            item { Section("Feeds") }
            item { Toggle("Show dislikes", s.dislikes, "Counts from Return YouTube Dislike") { on -> update { it.copy(dislikes = on) } } }
            item { Toggle("Hide Shorts in feeds", s.filters.hideShorts) { on -> update { it.copy(filters = it.filters.copy(hideShorts = on)) } } }
            item { Choice("Blocked channels", "${s.filters.blockedChannels.size}") { listEdit = "channels" } }
            item { Choice("Blocked words", "${s.filters.keywords.size}") { listEdit = "keywords" } }

            item { Section("Help") }
            item {
                Choice("Share debug log", "For reporting playback or sign-in problems") {
                    val dir = File(ctx.cacheDir, "logs").apply { mkdirs() }
                    val f = File(dir, "opalin-log.txt")
                    f.writeText("Opalin ${ctx.appVersion} on ${android.os.Build.MODEL} (Android ${android.os.Build.VERSION.RELEASE})\n" + c.log.dump())
                    val uri = FileProvider.getUriForFile(ctx, ctx.packageName + ".files", f)
                    ctx.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION), "Share log"))
                }
            }
            item { Choice("About Opalin", ctx.appVersion) { nav.push(Screen.About) } }
            item { Spacer(Modifier.padding(24.dp).navigationBarsPadding()) }
        }
    }

    picker?.let { p ->
        AlertDialog(
            onDismissRequest = { picker = null },
            title = { Text(p.title) },
            text = {
                Column(Modifier.verticalScroll(rememberScrollState())) {
                    p.options.forEach { (lbl, value) ->
                        Row(Modifier.fillMaxWidth().clickable { p.onPick(value); picker = null }.padding(vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text(lbl, Modifier.weight(1f))
                            if (value == p.selected) Icon(Icons.Outlined.Check, "Selected")
                        }
                    }
                }
            },
            confirmButton = { TextButton(onClick = { picker = null }) { Text("Close") } },
        )
    }

    listEdit?.let { which ->
        val items = if (which == "channels") s.filters.blockedChannels else s.filters.keywords
        var text by remember(which) { mutableStateOf("") }
        val set = { f: (Set<String>) -> Set<String> ->
            update { st -> if (which == "channels") st.copy(filters = st.filters.copy(blockedChannels = f(st.filters.blockedChannels))) else st.copy(filters = st.filters.copy(keywords = f(st.filters.keywords))) }
        }
        AlertDialog(
            onDismissRequest = { listEdit = null },
            title = { Text(if (which == "channels") "Blocked channels" else "Blocked words") },
            text = {
                Column(Modifier.verticalScroll(rememberScrollState())) {
                    OutlinedTextField(text, { text = it }, singleLine = true, placeholder = { Text(if (which == "channels") "Channel name" else "Word in a title") }, modifier = Modifier.fillMaxWidth())
                    TextButton(onClick = { if (text.isNotBlank()) { set { it + text.trim() }; text = "" } }) { Text("Add") }
                    if (items.isEmpty()) Text("Nothing blocked yet. Long-press a video to hide its channel.", style = MaterialTheme.typography.bodySmall)
                    items.sorted().forEach { item ->
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(item, Modifier.weight(1f))
                            IconButton(onClick = { set { it - item } }) { Icon(Icons.Outlined.Close, "Remove $item") }
                        }
                    }
                }
            },
            confirmButton = { TextButton(onClick = { listEdit = null }) { Text("Done") } },
        )
    }
}

private val heights = listOf(2160, 1440, 1080, 720, 480, 360)

private fun Set<String>.toggle(x: String) = if (x in this) this - x else this + x

private fun themeName(t: ThemeMode) = when (t) {
    ThemeMode.SYSTEM -> "Follow system"
    ThemeMode.LIGHT -> "Light"
    ThemeMode.DARK -> "Dark"
    ThemeMode.AMOLED -> "True black"
}

private fun skipName(m: SkipMode) = when (m) {
    SkipMode.AUTO -> "Skip automatically"
    SkipMode.BUTTON -> "Show a skip button"
    SkipMode.OFF -> "Do nothing"
}

private fun langName(code: String) = Locale.forLanguageTag(code).displayLanguage.ifBlank { code }

@Composable
private fun Section(title: String) {
    HorizontalDivider(Modifier.padding(top = 8.dp), color = MaterialTheme.colorScheme.surfaceVariant)
    Text(title, style = MaterialTheme.typography.titleSmall, color = MaterialTheme.colorScheme.secondary, modifier = Modifier.padding(start = 20.dp, top = 16.dp, bottom = 4.dp))
}

@Composable
private fun Choice(title: String, value: String, onClick: () -> Unit) {
    Column(Modifier.fillMaxWidth().clickable(onClick = onClick).padding(horizontal = 20.dp, vertical = 12.dp)) {
        Text(title, style = MaterialTheme.typography.bodyLarge)
        Text(value, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
private fun Toggle(title: String, on: Boolean, detail: String? = null, onChange: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth().clickable { onChange(!on) }.padding(horizontal = 20.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.bodyLarge)
            if (detail != null) Text(detail, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        Spacer(Modifier.width(12.dp))
        Switch(checked = on, onCheckedChange = onChange)
    }
}
