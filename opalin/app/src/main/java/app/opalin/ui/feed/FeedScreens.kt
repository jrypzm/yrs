package app.opalin.ui.feed

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.AccountCircle
import androidx.compose.material.icons.outlined.Search
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import app.opalin.container
import app.opalin.core.extra.filteredPage
import app.opalin.core.model.FeedPage
import app.opalin.core.model.VideoItem
import app.opalin.ui.LocalNav
import app.opalin.ui.LocalPlayer
import app.opalin.ui.LocalSettings
import app.opalin.ui.Screen
import app.opalin.ui.components.FeedList
import app.opalin.ui.components.Message
import app.opalin.ui.components.TopBar
import app.opalin.ui.components.VideoActionsSheet

/** A feed screen wired to filters, the player and the long-press menu. */
@Composable
fun FeedScreen(
    title: String?,
    key: Any,
    showBack: Boolean = false,
    rootActions: Boolean = false,
    empty: @Composable () -> Unit = { Message("Nothing here yet.") },
    chips: Boolean = false,
    load: suspend (token: String?, chip: String?) -> FeedPage,
) {
    val nav = LocalNav.current
    val player = LocalPlayer.current
    val settings = LocalSettings.current
    val scope = rememberCoroutineScope()
    var chip by remember(key) { mutableStateOf<String?>(null) }
    var sheetFor by remember { mutableStateOf<VideoItem?>(null) }
    val feed = remember(key, settings.filters, chip) {
        PagedFeed(scope) { t -> filteredPage({ tok -> load(tok, chip) }, settings.filters, t) }
    }
    LaunchedEffect(feed) { if (!feed.loadedOnce) feed.refresh() }

    Column(Modifier.fillMaxSize()) {
        TopBar(title, onBack = if (showBack) ({ nav.pop() }) else null) {
            if (rootActions) {
                IconButton(onClick = { nav.push(Screen.Search) }) { Icon(Icons.Outlined.Search, contentDescription = "Search") }
                IconButton(onClick = { nav.push(Screen.Settings) }) { Icon(Icons.Outlined.AccountCircle, contentDescription = "Settings") }
            }
        }
        FeedList(
            feed = feed,
            onVideo = { player.open(it) },
            onLongVideo = { sheetFor = it },
            empty = empty,
            selectedChip = chip,
            onChip = if (chips) ({ c -> chip = c?.token }) else null,
        )
    }
    sheetFor?.let { VideoActionsSheet(it) { sheetFor = null } }
}

@Composable
fun HomeScreen(signedIn: Boolean) {
    val c = LocalContext.current.container
    val nav = LocalNav.current
    FeedScreen(
        title = "Opalin", key = "home$signedIn", rootActions = true, chips = true,
        empty = {
            if (signedIn) Message("Your home feed is empty. Watch a few videos and it fills up.")
            else Message("Sign in to see your home feed and subscriptions.", "Sign in") { nav.push(Screen.SignIn) }
        },
    ) { t, chip -> if (chip != null && t == null) c.youTube.home(chip) else c.youTube.home(t) }
}

@Composable
fun SubscriptionsScreen(signedIn: Boolean) {
    val c = LocalContext.current.container
    val nav = LocalNav.current
    if (!signedIn) {
        Column(Modifier.fillMaxSize()) {
            TopBar("Subscriptions")
            Message("Sign in to see new videos from the channels you follow.", "Sign in") { nav.push(Screen.SignIn) }
        }
        return
    }
    FeedScreen("Subscriptions", key = "subs", rootActions = true) { t, _ -> c.youTube.subscriptions(t) }
}

@Composable
fun HistoryScreen() {
    val c = LocalContext.current.container
    FeedScreen("History", key = "history", showBack = true, empty = { Message("Videos you watch show up here.") }) { t, _ -> c.youTube.history(t) }
}

@Composable
fun WatchLaterScreen() {
    val c = LocalContext.current.container
    FeedScreen("Watch later", key = "wl", showBack = true, empty = { Message("Save videos from their menu to watch them later.") }) { t, _ -> c.youTube.watchLater(t) }
}
