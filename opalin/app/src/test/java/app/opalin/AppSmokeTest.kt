package app.opalin

import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.test.hasScrollAction
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithContentDescription
import android.content.ComponentName
import android.content.Intent
import androidx.media3.session.MediaSessionService
import androidx.test.core.app.ApplicationProvider
import app.opalin.core.model.VideoItem
import app.opalin.player.PlaybackService
import org.junit.After
import org.junit.Before
import org.robolectric.android.controller.ServiceController
import org.robolectric.Robolectric
import org.robolectric.Shadows.shadowOf
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/**
 * Boots the real app (container, DataStore, theme, navigation, player) inside Robolectric to
 * catch crashes before a build reaches the phone. Network results don't matter here.
 */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-xxhdpi")
class AppSmokeTest {
    @get:Rule val rule = createAndroidComposeRule<MainActivity>()

    @Before fun realService() {
        // Robolectric's bindService hands back nothing unless told which service answers:
        // give it the real PlaybackService so the media session is built like on a phone.
        val app = ApplicationProvider.getApplicationContext<App>()
        val intent = Intent(MediaSessionService.SERVICE_INTERFACE).setClass(app, PlaybackService::class.java)
        service = Robolectric.buildService(PlaybackService::class.java, intent).create()
        shadowOf(app).setComponentNameAndServiceForBindService(ComponentName(app, PlaybackService::class.java), service!!.get().onBind(intent))
    }

    private var service: ServiceController<PlaybackService>? = null

    @After fun stopService() { service?.destroy() }

    @Test fun launchesAndShowsTabs() {
        rule.onNodeWithText("Home").assertExists()
        rule.onNodeWithText("Library").assertExists()
    }

    @Test fun opensSettingsAndAbout() {
        rule.onNodeWithText("Library").performClick()
        rule.onNodeWithText("Settings").performClick()
        rule.onAllNodes(hasScrollAction()).onFirst().performScrollToNode(hasText("Quality on Wi-Fi"))
        rule.onNodeWithText("Quality on Wi-Fi").assertExists()
        rule.onAllNodes(hasScrollAction()).onFirst().performScrollToNode(hasText("About Opalin"))
        rule.onNodeWithText("About Opalin").performClick()
        rule.onNodeWithText("Built on").assertExists()
    }

    @Test fun opensTheWatchScreenAndMinimizes() {
        rule.runOnUiThread { rule.activity.container.playerState.open(VideoItem("dQw4w9WgXcQ", "Test video", "Test channel")) }
        // The title may be replaced by the real one from the watch page, so check the fixed parts.
        rule.onNodeWithText("Subscribe").assertExists()
        rule.onNodeWithText("Download").assertExists()
        rule.onNodeWithContentDescription("Minimize").assertExists()
        println("LOG>>" + rule.activity.container.log.dump())
        rule.runOnUiThread { rule.activity.container.playerState.collapse() }
        rule.onNodeWithContentDescription("Close").assertExists() // mini player
        rule.onNodeWithText("Home").assertExists()
    }

    @Test fun opensDownloads() {
        rule.onNodeWithText("Library").performClick()
        rule.onNodeWithText("Downloads").performClick()
        rule.onNodeWithText("Videos you download play here", substring = true).assertExists()
    }
}
