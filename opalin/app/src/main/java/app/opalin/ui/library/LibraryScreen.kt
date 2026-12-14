package app.opalin.ui.library

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.Logout
import androidx.compose.material.icons.outlined.AccountCircle
import androidx.compose.material.icons.outlined.Download
import androidx.compose.material.icons.outlined.History
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material.icons.outlined.WatchLater
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import app.opalin.container
import app.opalin.ui.LocalNav
import app.opalin.ui.Screen
import app.opalin.ui.components.TopBar

@Composable
fun LibraryScreen(signedIn: Boolean) {
    val c = LocalContext.current.container
    val nav = LocalNav.current
    Column(Modifier.fillMaxSize()) {
        TopBar("Library")
        LazyColumn {
            if (signedIn) {
                item { Row(Icons.Outlined.History, "History") { nav.push(Screen.History) } }
                item { Row(Icons.Outlined.WatchLater, "Watch later") { nav.push(Screen.WatchLater) } }
            }
            item { Row(Icons.Outlined.Download, "Downloads") { nav.push(Screen.Downloads) } }
            item { HorizontalDivider(Modifier.padding(vertical = 8.dp), color = MaterialTheme.colorScheme.outlineVariant) }
            item { Row(Icons.Outlined.Settings, "Settings") { nav.push(Screen.Settings) } }
            item {
                if (signedIn) Row(Icons.AutoMirrored.Outlined.Logout, "Sign out") { c.auth.signOut(); c.refreshSignIn() }
                else Row(Icons.Outlined.AccountCircle, "Sign in") { nav.push(Screen.SignIn) }
            }
        }
    }
}

@Composable
private fun Row(icon: ImageVector, label: String, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().clickable(onClick = onClick).padding(horizontal = 20.dp, vertical = 16.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(icon, contentDescription = null)
        Spacer(Modifier.width(20.dp))
        Text(label, style = MaterialTheme.typography.bodyLarge)
    }
}
