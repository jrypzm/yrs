package app.opalin.core

import org.junit.Assert.assertTrue
import org.junit.Test

class SmokeTest {
    @Test fun versionIsSet() {
        assertTrue(Opalin.VERSION.isNotBlank())
    }
}
