package app.opalin

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import app.opalin.data.AppSettings
import app.opalin.ui.OpalinApp
import app.opalin.ui.player.PlayerState
import app.opalin.ui.theme.OpalinTheme

class MainActivity : ComponentActivity() {
    val player = PlayerState()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        val c = container
        setContent {
            val settings by c.settings.flow.collectAsStateWithLifecycle(initialValue = AppSettings())
            OpalinTheme(settings.theme) {
                Box(Modifier.fillMaxSize().safeDrawingPadding()) {
                    OpalinApp(settings, remember { player })
                }
            }
        }
    }
}
