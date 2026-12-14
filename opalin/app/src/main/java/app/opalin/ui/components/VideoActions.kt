package app.opalin.ui.components

import android.content.Context
import android.content.Intent
import android.widget.Toast
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Block
import androidx.compose.material.icons.outlined.Download
import androidx.compose.material.icons.outlined.PlaylistPlay
import androidx.compose.material.icons.outlined.Share
import androidx.compose.material.icons.outlined.WatchLater
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import app.opalin.container
import app.opalin.core.model.VideoItem
import app.opalin.download.Downloads
import app.opalin.ui.LocalPlayer
import kotlinx.coroutines.launch

/** Long-press menu on any video. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun VideoActionsSheet(v: VideoItem, onDismiss: () -> Unit) {
    val ctx = LocalContext.current
    val c = ctx.container
    val scope = rememberCoroutineScope()
    val player = LocalPlayer.current
    ModalBottomSheet(onDismissRequest = onDismiss) {
        Column(Modifier.navigationBarsPadding().padding(bottom = 12.dp)) {
            Text(v.title, style = MaterialTheme.typography.titleSmall, maxLines = 2, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(horizontal = 20.dp, vertical = 8.dp))
            Action(Icons.Outlined.PlaylistPlay, "Play next") { player.queueNext(v); toast(ctx, "Playing next"); onDismiss() }
            if (c.auth.isSignedIn) Action(Icons.Outlined.WatchLater, "Save to Watch later") {
                scope.launch { toast(ctx, if (c.youTube.addToWatchLater(v.id)) "Saved to Watch later" else "Couldn't save to Watch later") }
                onDismiss()
            }
            Action(Icons.Outlined.Download, "Download") { Downloads.start(ctx, v); toast(ctx, "Download started"); onDismiss() }
            Action(Icons.Outlined.Share, "Share") {
                ctx.startActivity(Intent.createChooser(Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, "https://youtu.be/${v.id}"), null))
                onDismiss()
            }
            val channelKey = v.channelId ?: v.channel.ifBlank { null }
            if (channelKey != null) Action(Icons.Outlined.Block, "Don't show this channel") {
                scope.launch { c.settings.update { s -> s.copy(filters = s.filters.copy(blockedChannels = s.filters.blockedChannels + channelKey)) } }
                toast(ctx, "Channel hidden from your feeds")
                onDismiss()
            }
        }
    }
}

@Composable
private fun Action(icon: ImageVector, label: String, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().clickable(onClick = onClick).padding(horizontal = 20.dp, vertical = 14.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(icon, contentDescription = null)
        Spacer(Modifier.width(18.dp))
        Text(label, style = MaterialTheme.typography.bodyLarge)
    }
}

fun toast(ctx: Context, msg: String) = Toast.makeText(ctx, msg, Toast.LENGTH_SHORT).show()
