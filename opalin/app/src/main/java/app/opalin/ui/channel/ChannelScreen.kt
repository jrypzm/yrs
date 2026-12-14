package app.opalin.ui.channel

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.PrimaryScrollableTabRow
import androidx.compose.material3.Tab
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import app.opalin.container
import app.opalin.core.api.ChannelTab
import app.opalin.core.model.ChannelHeader
import app.opalin.ui.LocalNav
import app.opalin.ui.components.Avatar
import app.opalin.ui.components.TopBar
import app.opalin.ui.components.toast
import app.opalin.ui.feed.FeedScreen
import kotlinx.coroutines.launch

@Composable
fun ChannelScreen(id: String) {
    val ctx = LocalContext.current
    val c = ctx.container
    val nav = LocalNav.current
    val scope = rememberCoroutineScope()
    var header by remember(id) { mutableStateOf<ChannelHeader?>(null) }
    var tab by remember(id) { mutableStateOf(ChannelTab.VIDEOS) }
    var subscribed by remember(id) { mutableStateOf<Boolean?>(null) }

    Column(Modifier.fillMaxSize()) {
        TopBar(header?.title, onBack = { nav.pop() })
        header?.let { h ->
            Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                Avatar(h.avatar, size = 64)
                Spacer(Modifier.width(14.dp))
                Column(Modifier.weight(1f)) {
                    Text(h.title, style = MaterialTheme.typography.titleMedium)
                    Text(listOfNotNull(h.handle, h.subscribersText).joinToString("   "), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                if (c.auth.isSignedIn) {
                    val subbed = subscribed == true
                    val toggle: () -> Unit = {
                        scope.launch {
                            val ok = if (subbed) c.youTube.unsubscribe(id) else c.youTube.subscribe(id)
                            if (ok) subscribed = !subbed else toast(ctx, "Couldn't update your subscription")
                        }
                    }
                    if (subbed) OutlinedButton(onClick = toggle) { Text("Subscribed") } else Button(onClick = toggle) { Text("Subscribe") }
                }
            }
        }
        PrimaryScrollableTabRow(selectedTabIndex = tab.ordinal, edgePadding = 12.dp, divider = {}) {
            ChannelTab.entries.forEach { t ->
                Tab(selected = tab == t, onClick = { tab = t }, text = { Text(t.name.lowercase().replaceFirstChar { it.uppercase() }) })
            }
        }
        FeedScreen(title = null, key = id + tab) { t, _ ->
            val page = c.youTube.channel(id, tab, t)
            if (t == null) header = page.header
            page.page
        }
    }
}
