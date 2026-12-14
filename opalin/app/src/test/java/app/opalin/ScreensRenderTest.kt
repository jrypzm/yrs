package app.opalin

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import app.opalin.core.model.VideoItem
import app.opalin.data.ThemeMode
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File

/** Renders the main screens in each theme as PNGs in build/screens for a visual check. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "w411dp-h891dp-xxhdpi")
class ScreensRenderTest {
    @get:Rule(order = 1) val service = ServiceRule()
    @get:Rule(order = 0) val rule = createAndroidComposeRule<MainActivity>()

    private fun theme(t: ThemeMode) {
        runBlocking { rule.activity.container.settings.update { it.copy(theme = t) } }
        rule.waitForIdle()
    }

    private fun shot(name: String) {
        rule.waitForIdle()
        val dir = File("build/screens").apply { mkdirs() }
        val bmp = capture()
        File(dir, "$name.png").outputStream().use { bmp.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    /** Regression: text without an explicit colour rendered black-on-black in dark themes. */
    @Test fun textIsVisibleInTrueBlack() {
        theme(ThemeMode.AMOLED)
        rule.onNodeWithText("Library").performClick()
        rule.waitForIdle()
        val b = rule.onNodeWithText("Downloads").fetchSemanticsNode().boundsInWindow
        val bmp = capture()
        var brightest = 0
        for (x in b.left.toInt() until b.right.toInt()) for (y in b.top.toInt() until b.bottom.toInt()) {
            val p = bmp.getPixel(x, y)
            brightest = maxOf(brightest, (android.graphics.Color.red(p) + android.graphics.Color.green(p) + android.graphics.Color.blue(p)) / 3)
        }
        assertTrue("Downloads label is invisible (brightest pixel $brightest)", brightest > 160)
    }

    private fun capture(): Bitmap = rule.runOnUiThread {
        val v = rule.activity.window.decorView
        Bitmap.createBitmap(v.width, v.height, Bitmap.Config.ARGB_8888).also { v.draw(Canvas(it)) }
    }

    @Test fun renderScreens() {
        for (t in listOf(ThemeMode.AMOLED, ThemeMode.DARK, ThemeMode.LIGHT)) {
            theme(t)
            shot("home-${t.name.lowercase()}")
            rule.onNodeWithText("Library").performClick()
            shot("library-${t.name.lowercase()}")
            rule.onNodeWithText("Settings").performClick()
            shot("settings-${t.name.lowercase()}")
            rule.activity.runOnUiThread { rule.activity.onBackPressedDispatcher.onBackPressed() }
            rule.onNodeWithText("Home").performClick()
        }
        theme(ThemeMode.AMOLED)
        rule.onNodeWithText("Library").performClick()
        rule.onAllNodesWithText("Sign in").onFirst().performClick()
        Thread.sleep(3_000) // device code request
        shot("signin-amoled")
        rule.activity.runOnUiThread { rule.activity.onBackPressedDispatcher.onBackPressed() }
        rule.runOnUiThread { rule.activity.container.playerState.open(VideoItem("dQw4w9WgXcQ", "Test video", "Test channel")) }
        Thread.sleep(4_000) // watch page
        shot("player-amoled")
        theme(ThemeMode.LIGHT)
        shot("player-light")
    }
}
