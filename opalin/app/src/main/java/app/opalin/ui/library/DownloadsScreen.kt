package app.opalin.ui.library

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.work.WorkInfo
import androidx.work.WorkManager
import app.opalin.core.model.VideoItem
import app.opalin.download.DownloadStore
import app.opalin.download.DownloadWorker
import app.opalin.ui.LocalNav
import app.opalin.ui.LocalPlayer
import app.opalin.ui.components.Message
import app.opalin.ui.components.TopBar
import coil3.compose.AsyncImage

@Composable
fun DownloadsScreen() {
    val ctx = LocalContext.current
    val nav = LocalNav.current
    val player = LocalPlayer.current
    val work by remember { WorkManager.getInstance(ctx).getWorkInfosByTagFlow(DownloadWorker.TAG) }.collectAsStateWithLifecycle(emptyList())
    var version by remember { mutableIntStateOf(0) }
    val running = work.filter { it.state == WorkInfo.State.RUNNING || it.state == WorkInfo.State.ENQUEUED || it.state == WorkInfo.State.BLOCKED }
    val finishedCount = work.count { it.state == WorkInfo.State.SUCCEEDED }
    val done = remember(version, finishedCount) { DownloadStore.list(ctx) }
    LaunchedEffect(finishedCount) { version++ }

    Column(Modifier.fillMaxSize()) {
        TopBar("Downloads", onBack = { nav.pop() })
        if (running.isEmpty() && done.isEmpty()) {
            Message("Videos you download play here without a connection. Long-press any video and choose Download.")
            return@Column
        }
        LazyColumn(Modifier.fillMaxSize()) {
            items(running, key = { it.id.toString() }) { w ->
                val vid = w.tags.firstOrNull { it.startsWith("v:") }?.removePrefix("v:").orEmpty()
                val pct = w.progress.getInt(DownloadWorker.K_PROGRESS, -1)
                Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text(if (w.state == WorkInfo.State.RUNNING) "Downloading" else "Waiting for a connection", style = MaterialTheme.typography.bodyMedium)
                        Spacer(Modifier.height(6.dp))
                        if (pct >= 0) LinearProgressIndicator(progress = { pct / 100f }, modifier = Modifier.fillMaxWidth()) else LinearProgressIndicator(Modifier.fillMaxWidth())
                    }
                    IconButton(onClick = { DownloadWorker.cancel(ctx, vid) }) { Icon(Icons.Outlined.Close, "Cancel download") }
                }
            }
            items(done, key = { it.id }) { d ->
                Row(
                    Modifier.fillMaxWidth().clickable { player.open(VideoItem(d.id, d.title, d.channel)) }.padding(horizontal = 16.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Box(Modifier.width(140.dp).height(79.dp).clip(RoundedCornerShape(10.dp)).background(MaterialTheme.colorScheme.surfaceVariant)) {
                        AsyncImage(d.thumb ?: "https://i.ytimg.com/vi/${d.id}/hqdefault.jpg", null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
                    }
                    Column(Modifier.weight(1f).padding(horizontal = 12.dp)) {
                        Text(d.title, style = MaterialTheme.typography.bodyMedium, maxLines = 2, overflow = TextOverflow.Ellipsis)
                        Text("${d.channel}  ·  ${d.quality}  ·  ${d.bytes / (1024 * 1024)} MB", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1)
                    }
                    IconButton(onClick = { DownloadStore.delete(ctx, d.id); version++ }) { Icon(Icons.Outlined.Delete, "Delete download") }
                }
            }
        }
    }
}
