package app.opalin.ui.player

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material.icons.outlined.Bedtime
import androidx.compose.material.icons.outlined.Check
import androidx.compose.material.icons.outlined.HighQuality
import androidx.compose.material.icons.outlined.Info
import androidx.compose.material.icons.outlined.Loop
import androidx.compose.material.icons.outlined.MusicNote
import androidx.compose.material.icons.outlined.RecordVoiceOver
import androidx.compose.material.icons.outlined.Speed
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.media3.common.util.UnstableApi
import app.opalin.container
import app.opalin.core.model.Comment
import app.opalin.player.PlayerController
import app.opalin.ui.components.Avatar
import kotlinx.coroutines.launch
import java.util.Locale

private enum class Page { MAIN, QUALITY, SPEED, AUDIO, SLEEP }

@OptIn(ExperimentalMaterial3Api::class)
@UnstableApi
@Composable
fun OptionsSheet(p: PlayerController, onDismiss: () -> Unit) {
    var page by remember { mutableStateOf(Page.MAIN) }
    ModalBottomSheet(onDismissRequest = onDismiss) {
        Column(Modifier.navigationBarsPadding().padding(bottom = 12.dp).verticalScroll(rememberScrollState())) {
            if (page != Page.MAIN) {
                Row(Modifier.fillMaxWidth().clickable { page = Page.MAIN }.padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.AutoMirrored.Outlined.ArrowBack, "Back")
                    Spacer(Modifier.width(16.dp))
                    Text(page.title(), style = MaterialTheme.typography.titleMedium)
                }
            }
            when (page) {
                Page.MAIN -> {
                    val autoCap = p.settings.quality.capForNetwork(p.network)
                    val current = p.exo.videoFormat?.let { "${minOf(it.width, it.height).takeIf { h -> h > 0 } ?: it.height}p" }
                    Option(Icons.Outlined.HighQuality, "Quality", p.manualHeight?.let { "${it}p" } ?: ("Auto · up to ${autoCap}p" + (current?.let { " · now $it" } ?: ""))) { page = Page.QUALITY }
                    Option(Icons.Outlined.Speed, "Speed", if (p.speed == 1f) "Normal" else "${fmt(p.speed)}×") { page = Page.SPEED }
                    if (p.streams?.audioTracks().orEmpty().size > 1) Option(Icons.Outlined.RecordVoiceOver, "Audio track", p.audioLang?.let(::langName) ?: "Original") { page = Page.AUDIO }
                    Toggle(Icons.Outlined.MusicNote, "Audio only", p.audioOnly) { p.changeAudioOnly(it) }
                    Toggle(Icons.Outlined.Loop, "Loop video", p.loop) { p.changeLoop(it) }
                    Option(Icons.Outlined.Bedtime, "Sleep timer", p.sleepAtMs?.let { "${((it - android.os.SystemClock.elapsedRealtime()) / 60_000) + 1} min left" } ?: "Off") { page = Page.SLEEP }
                    Toggle(Icons.Outlined.Info, "Stats for nerds", p.showStats) { p.showStats = it }
                }
                Page.QUALITY -> {
                    Choice("Auto (${p.settings.quality.capForNetwork(p.network)}p on ${if (p.network.name == "WIFI") "Wi-Fi" else "mobile data"})", p.manualHeight == null) { p.setQuality(null); onDismiss() }
                    p.videoFormats.forEach { f -> Choice(f.label, p.manualHeight == f.height) { p.setQuality(f.height); onDismiss() } }
                    if (p.videoFormats.isEmpty()) Text("This stream picks its own quality.", Modifier.padding(20.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                Page.SPEED -> listOf(0.25f, 0.5f, 0.75f, 1f, 1.25f, 1.5f, 1.75f, 2f, 2.5f, 3f).forEach { s ->
                    Choice(if (s == 1f) "Normal" else "${fmt(s)}×", p.speed == s) { p.changeSpeed(s); onDismiss() }
                }
                Page.AUDIO -> {
                    Choice("Original", p.audioLang == null) { p.changeAudioLang(null); onDismiss() }
                    p.streams?.audioTracks().orEmpty().forEach { t ->
                        val lang = t.id.substringBefore('.')
                        Choice(t.name + if (t.isDefault) " (original)" else "", p.audioLang == lang) { p.changeAudioLang(lang); onDismiss() }
                    }
                }
                Page.SLEEP -> {
                    Choice("Off", p.sleepAtMs == null) { p.sleepIn(null); onDismiss() }
                    listOf(10, 15, 30, 45, 60, 90).forEach { m -> Choice("$m minutes", false) { p.sleepIn(m); onDismiss() } }
                }
            }
        }
    }
}

private fun Page.title() = when (this) {
    Page.QUALITY -> "Quality"
    Page.SPEED -> "Speed"
    Page.AUDIO -> "Audio track"
    Page.SLEEP -> "Sleep timer"
    Page.MAIN -> ""
}

private fun fmt(f: Float) = if (f % 1f == 0f) f.toInt().toString() else f.toString()

private fun langName(code: String) = Locale.forLanguageTag(code).displayLanguage.ifBlank { code }

@OptIn(ExperimentalMaterial3Api::class)
@UnstableApi
@Composable
fun CaptionsSheet(p: PlayerController, onDismiss: () -> Unit) {
    ModalBottomSheet(onDismissRequest = onDismiss) {
        Column(Modifier.navigationBarsPadding().padding(bottom = 12.dp).verticalScroll(rememberScrollState())) {
            Text("Captions", style = MaterialTheme.typography.titleMedium, modifier = Modifier.padding(horizontal = 20.dp, vertical = 8.dp))
            Choice("Off", p.captionLang == null) { p.setCaptions(null); onDismiss() }
            val caps = p.streams?.captions.orEmpty()
            if (caps.isEmpty()) Text("No captions for this video.", Modifier.padding(20.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
            caps.forEach { cap ->
                Choice(cap.name, p.captionLang == cap.lang) { p.setCaptions(cap.lang); onDismiss() }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@UnstableApi
@Composable
fun CommentsSheet(p: PlayerController, onDismiss: () -> Unit) {
    val c = LocalContext.current.container
    val scope = rememberCoroutineScope()
    val comments = remember { mutableStateListOf<Comment>() }
    var next by remember { mutableStateOf(p.info?.commentsToken) }
    var loading by remember { mutableStateOf(false) }
    var failed by remember { mutableStateOf(false) }
    fun more() {
        val t = next ?: return
        if (loading) return
        loading = true
        scope.launch {
            runCatching { c.youTube.comments(t) }
                .onSuccess { comments += it.items; next = it.next; failed = false }
                .onFailure { failed = true; c.log.log("comments: ${it.message}") }
            loading = false
        }
    }
    LaunchedEffect(Unit) { more() }
    ModalBottomSheet(onDismissRequest = onDismiss) {
        LazyColumn(Modifier.fillMaxWidth().heightIn(max = 640.dp).navigationBarsPadding()) {
            item { Text("Comments", style = MaterialTheme.typography.titleMedium, modifier = Modifier.padding(horizontal = 20.dp, vertical = 8.dp)) }
            items(comments) { cm -> CommentRow(cm) }
            item {
                when {
                    loading -> CircularProgressIndicator(Modifier.padding(24.dp).size(28.dp))
                    failed -> TextButton(onClick = { more() }, modifier = Modifier.padding(12.dp)) { Text("Couldn't load comments. Try again") }
                    next != null -> { LaunchedEffect(comments.size) { more() } }
                    comments.isEmpty() -> Text("No comments", Modifier.padding(20.dp), color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        }
    }
}

@Composable
private fun CommentRow(cm: Comment) {
    Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp)) {
        Avatar(cm.avatar, 32)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(listOfNotNull(cm.author, cm.published).joinToString("  ·  "), style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Text(cm.text, style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(vertical = 2.dp))
            val meta = listOfNotNull(cm.likes?.let { "$it likes" }, cm.replies?.let { "$it replies" }).joinToString("  ·  ")
            if (meta.isNotEmpty()) Text(meta, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@Composable
private fun Option(icon: ImageVector, title: String, value: String, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().clickable(onClick = onClick).padding(horizontal = 20.dp, vertical = 14.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(icon, null)
        Spacer(Modifier.width(20.dp))
        Text(title, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
        Text(value, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
    }
}

@Composable
private fun Toggle(icon: ImageVector, title: String, on: Boolean, onChange: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth().clickable { onChange(!on) }.padding(horizontal = 20.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(icon, null)
        Spacer(Modifier.width(20.dp))
        Text(title, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
        Switch(checked = on, onCheckedChange = onChange)
    }
}

@Composable
private fun Choice(label: String, selected: Boolean, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().clickable(onClick = onClick).padding(horizontal = 20.dp, vertical = 14.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(label, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
        if (selected) Icon(Icons.Outlined.Check, "Selected")
    }
}
