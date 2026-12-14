package app.opalin.ui.settings

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import app.opalin.appVersion
import app.opalin.ui.LocalNav
import app.opalin.ui.components.TopBar
import app.opalin.ui.theme.Opal

private val credits = listOf(
    "Opaline by verback2308, the iOS app this one follows" to "https://github.com/verback2308/Opaline",
    "NewPipe Extractor" to "https://github.com/TeamNewPipe/NewPipeExtractor",
    "SponsorBlock" to "https://sponsor.ajay.app",
    "Return YouTube Dislike" to "https://returnyoutubedislike.com",
    "AndroidX Media3 (ExoPlayer)" to "https://github.com/androidx/media",
)

@Composable
fun AboutScreen() {
    val ctx = LocalContext.current
    val nav = LocalNav.current
    Column(Modifier.fillMaxSize()) {
        TopBar("About", onBack = { nav.pop() })
        Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp)) {
            Spacer(Modifier.height(16.dp))
            Box(Modifier.size(56.dp).background(Opal.brush, CircleShape))
            Spacer(Modifier.height(12.dp))
            Text("Opalin ${ctx.appVersion}", style = MaterialTheme.typography.headlineSmall)
            Text(
                "A light, ad-free YouTube client for Android. No tracking, no accounts of its own: you sign in with Google's TV code, exactly like Opaline on iPhone.",
                style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(top = 8.dp),
            )
            Spacer(Modifier.height(24.dp))
            Text("Built on", style = MaterialTheme.typography.titleSmall)
            credits.forEach { (name, url) ->
                Text(
                    name, style = MaterialTheme.typography.bodyLarge, color = Opal.pearl,
                    modifier = Modifier.fillMaxWidth().clickable { ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) }.padding(vertical = 10.dp),
                )
            }
            Spacer(Modifier.height(16.dp))
            Text(
                "Licensed under the GNU GPL v3. Not affiliated with YouTube or Google.",
                style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.align(Alignment.Start).padding(bottom = 32.dp),
            )
        }
    }
}
