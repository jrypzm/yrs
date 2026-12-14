package app.opalin.ui.playlist

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import app.opalin.container
import app.opalin.ui.feed.FeedScreen

@Composable
fun PlaylistScreen(id: String, title: String?) {
    val c = LocalContext.current.container
    var name by remember(id) { mutableStateOf(title) }
    FeedScreen(title = name, key = id, showBack = true) { t, _ ->
        val p = c.youTube.playlist(id, t)
        if (t == null) name = p.title.ifBlank { name }
        p.page
    }
}
