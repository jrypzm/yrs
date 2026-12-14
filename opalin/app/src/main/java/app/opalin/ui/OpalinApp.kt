package app.opalin.ui

import androidx.compose.foundation.layout.Row
import androidx.compose.material3.TextButton
import androidx.compose.material3.Surface
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.Subscriptions
import androidx.compose.material.icons.filled.VideoLibrary
import androidx.compose.material.icons.outlined.Bolt
import androidx.compose.material.icons.outlined.Home
import androidx.compose.material.icons.outlined.Subscriptions
import androidx.compose.material.icons.outlined.VideoLibrary
import androidx.compose.material.icons.filled.Bolt
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.opalin.container
import app.opalin.data.AppSettings
import app.opalin.ui.player.MiniPlayer
import app.opalin.ui.player.PlayerHost
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.media3.common.util.UnstableApi
import app.opalin.ui.player.PlayerState
import app.opalin.ui.theme.Opal
import androidx.compose.ui.platform.LocalContext

val LocalNav = staticCompositionLocalOf<NavState> { error("no nav") }
val LocalPlayer = staticCompositionLocalOf<PlayerState> { error("no player") }
val LocalSettings = staticCompositionLocalOf { AppSettings() }

@UnstableApi
@Composable
fun OpalinApp(settings: AppSettings, player: PlayerState) {
    val nav = remember { NavState(settings.launchTab) }
    val c = LocalContext.current.container
    val signedIn by c.signedIn.collectAsStateWithLifecycle()
    val sessionEnded by c.sessionEnded.collectAsStateWithLifecycle()

    BackHandler(enabled = player.expanded || nav.depth > 1 || nav.tab != settings.launchTab) {
        when {
            player.fullscreen -> player.fullscreen = false
            player.expanded -> player.collapse()
            else -> nav.pop()
        }
    }

    CompositionLocalProvider(LocalNav provides nav, LocalPlayer provides player, LocalSettings provides settings) {
        Box(Modifier.fillMaxSize().background(MaterialTheme.colorScheme.background)) {
            Column(Modifier.fillMaxSize()) {
                Box(Modifier.weight(1f).windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Top + WindowInsetsSides.Horizontal))) {
                    Column {
                        if (sessionEnded) SessionEndedBanner(
                            onSignIn = { c.sessionEnded.value = false; nav.push(Screen.SignIn) },
                            onDismiss = { c.sessionEnded.value = false },
                        )
                        AnimatedContent(nav.current, transitionSpec = { fadeIn() togetherWith fadeOut() }, label = "screen") { screen ->
                            Screens(screen, signedIn)
                        }
                    }
                }
                MiniPlayer(player)
                if (!player.expanded) BottomBar(nav, settings)
            }
            PlayerHost(player)
        }
    }
}

/** Shown once Google rejects the saved sign-in; the app keeps working signed out. */
@Composable
private fun SessionEndedBanner(onSignIn: () -> Unit, onDismiss: () -> Unit) {
    Surface(color = MaterialTheme.colorScheme.surfaceVariant, modifier = Modifier.fillMaxWidth()) {
        Row(Modifier.padding(start = 16.dp, end = 4.dp, top = 6.dp, bottom = 6.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(
                "Your YouTube sign-in ended. Sign in again to see your feed.",
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.weight(1f),
            )
            TextButton(onClick = onSignIn) { Text("Sign in") }
            TextButton(onClick = onDismiss) { Text("Dismiss") }
        }
    }
}

@Composable
private fun BottomBar(nav: NavState, settings: AppSettings) {
    val tabs = Tab.entries.filter { it != Tab.SHORTS || settings.showShortsTab }
    NavigationBar(containerColor = MaterialTheme.colorScheme.background, tonalElevation = 0.dp) {
        tabs.forEach { t ->
            val selected = nav.tab == t
            NavigationBarItem(
                selected = selected,
                onClick = { nav.select(t) },
                icon = {
                    Box(contentAlignment = Alignment.BottomCenter) {
                        Icon(icon(t, selected), contentDescription = t.label)
                        if (selected) Box(Modifier.padding(top = 30.dp).width(18.dp).height(3.dp).background(Opal.brush, RoundedCornerShape(2.dp)))
                    }
                },
                label = { Text(t.label, style = MaterialTheme.typography.labelSmall) },
                colors = NavigationBarItemDefaults.colors(indicatorColor = MaterialTheme.colorScheme.background),
            )
        }
    }
}

private fun icon(t: Tab, selected: Boolean): ImageVector = when (t) {
    Tab.HOME -> if (selected) Icons.Filled.Home else Icons.Outlined.Home
    Tab.SHORTS -> if (selected) Icons.Filled.Bolt else Icons.Outlined.Bolt
    Tab.SUBSCRIPTIONS -> if (selected) Icons.Filled.Subscriptions else Icons.Outlined.Subscriptions
    Tab.LIBRARY -> if (selected) Icons.Filled.VideoLibrary else Icons.Outlined.VideoLibrary
}
