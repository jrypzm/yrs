package app.opalin.ui

import androidx.activity.ComponentActivity
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import app.opalin.RegisterComponentActivity
import app.opalin.container
import app.opalin.core.model.VideoItem
import app.opalin.ui.components.VideoActionsSheet
import app.opalin.ui.player.PlayerState
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.runBlocking
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-xxhdpi")
class VideoActionsTest {
    @get:Rule(order = 0) val register = RegisterComponentActivity()
    @get:Rule(order = 1) val rule = createAndroidComposeRule<ComponentActivity>()

    @Test fun hidingAChannelSurvivesTheSheetClosing() {
        rule.setContent {
            CompositionLocalProvider(LocalPlayer provides PlayerState()) {
                var open by remember { mutableStateOf(true) }
                if (open) VideoActionsSheet(VideoItem("x1234567890", "A video", "Some channel", channelId = "UCtest"), onDismiss = { open = false })
            }
        }
        rule.onNodeWithText("Don't show this channel").performClick()
        val settings = rule.activity.container.settings
        rule.waitUntil(5_000) { runBlocking { "UCtest" in settings.flow.first().filters.blockedChannels } }
    }
}
