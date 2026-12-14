package app.opalin

import android.content.Context
import androidx.compose.ui.test.junit4.createEmptyComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onAllNodesWithText
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
import app.opalin.ui.Tab
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** The first frame already uses the saved settings: no theme flash, and "Open on" is honoured. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-xxhdpi")
class StartupTest {
    @get:Rule val rule = createEmptyComposeRule()
    private var scenario: ActivityScenario<MainActivity>? = null

    @After fun close() { scenario?.close() }

    // No ServiceRule here: that rule starts the playback service (and so the player) by itself.
    @Test fun startingTheAppDoesNotBuildThePlayer() {
        // Phones support picture-in-picture, so the PiP setup runs at launch as it does on the S24.
        org.robolectric.Shadows.shadowOf(ApplicationProvider.getApplicationContext<Context>().packageManager)
            .setSystemFeature(android.content.pm.PackageManager.FEATURE_PICTURE_IN_PICTURE, true)
        scenario = ActivityScenario.launch(MainActivity::class.java)
        rule.waitUntil(5_000) { rule.onAllNodesWithText("Library").fetchSemanticsNodes().isNotEmpty() }
        rule.waitForIdle()
        org.junit.Assert.assertFalse(
            "the player, its network watcher and timer wait for the first video",
            ApplicationProvider.getApplicationContext<Context>().container.playerStarted,
        )
    }

    @Test fun opensOnTheSavedTab() {
        val ctx = ApplicationProvider.getApplicationContext<Context>()
        runBlocking { ctx.container.settings.update { it.copy(launchTab = Tab.LIBRARY) } }
        scenario = ActivityScenario.launch(MainActivity::class.java)
        rule.waitUntil(5_000) { runCatching { rule.onNodeWithText("Downloads").assertExists() }.isSuccess }
    }
}
