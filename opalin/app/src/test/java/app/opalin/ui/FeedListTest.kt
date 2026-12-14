package app.opalin.ui

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.ui.unit.Density
import app.opalin.ui.components.FeedCacheWindow
import org.junit.Assert.assertEquals
import org.junit.Test

@OptIn(ExperimentalFoundationApi::class)
class FeedListTest {
    // Robolectric never runs Compose's prefetch scheduler, so this pins the decision rather than the prefetch itself.
    @Test fun feedsBuildOneScreenAheadAndKeepHalfAScreenBehind() {
        val screen = 2_400 // S24 Ultra viewport height in px, roughly
        with(FeedCacheWindow) {
            assertEquals(screen, Density(3f).calculateAheadWindow(screen))
            assertEquals(screen / 2, Density(3f).calculateBehindWindow(screen))
        }
    }
}
