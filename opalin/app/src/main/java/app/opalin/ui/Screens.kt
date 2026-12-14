package app.opalin.ui

import androidx.compose.runtime.Composable
import app.opalin.ui.channel.ChannelScreen
import app.opalin.ui.feed.HistoryScreen
import app.opalin.ui.feed.HomeScreen
import app.opalin.ui.feed.SubscriptionsScreen
import app.opalin.ui.feed.WatchLaterScreen
import app.opalin.ui.library.DownloadsScreen
import app.opalin.ui.library.LibraryScreen
import app.opalin.ui.playlist.PlaylistScreen
import app.opalin.ui.search.SearchResultsScreen
import app.opalin.ui.search.SearchScreen
import app.opalin.ui.settings.AboutScreen
import app.opalin.ui.settings.SettingsScreen
import app.opalin.ui.shorts.ShortsScreen
import app.opalin.ui.signin.SignInScreen

/** Routes a screen to its composable. */
@Composable
fun Screens(screen: Screen, signedIn: Boolean) {
    val nav = LocalNav.current
    when (screen) {
        is Screen.Root -> when (screen.tab) {
            Tab.HOME -> HomeScreen(signedIn)
            Tab.SHORTS -> ShortsScreen(signedIn)
            Tab.SUBSCRIPTIONS -> SubscriptionsScreen(signedIn)
            Tab.LIBRARY -> LibraryScreen(signedIn)
        }
        Screen.Search -> SearchScreen()
        is Screen.SearchResults -> SearchResultsScreen(screen.query)
        is Screen.Channel -> ChannelScreen(screen.id)
        is Screen.Playlist -> PlaylistScreen(screen.id, screen.title)
        Screen.History -> HistoryScreen()
        Screen.WatchLater -> WatchLaterScreen()
        Screen.Downloads -> DownloadsScreen()
        Screen.Settings -> SettingsScreen()
        Screen.About -> AboutScreen()
        Screen.SignIn -> SignInScreen(onDone = { nav.pop() })
    }
}
