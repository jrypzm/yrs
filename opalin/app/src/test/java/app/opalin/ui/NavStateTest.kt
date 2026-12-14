package app.opalin.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class NavStateTest {
    @Test fun pushAndPopWithinTab() {
        val nav = NavState(Tab.HOME)
        nav.push(Screen.Channel("UC1"))
        assertEquals(Screen.Channel("UC1"), nav.current)
        assertTrue(nav.pop())
        assertEquals(Screen.Root(Tab.HOME), nav.current)
        assertFalse(nav.pop()) // at a root: let the system handle back
    }

    @Test fun eachTabKeepsItsOwnStack() {
        val nav = NavState(Tab.HOME)
        nav.push(Screen.Channel("UC1"))
        nav.select(Tab.SUBSCRIPTIONS)
        assertEquals(Screen.Root(Tab.SUBSCRIPTIONS), nav.current)
        nav.select(Tab.HOME)
        assertEquals(Screen.Channel("UC1"), nav.current)
    }

    @Test fun reselectingTabPopsToRoot() {
        val nav = NavState(Tab.HOME)
        nav.push(Screen.Search)
        nav.push(Screen.Playlist("PL1"))
        nav.select(Tab.HOME)
        assertEquals(Screen.Root(Tab.HOME), nav.current)
    }

    @Test fun backFromOtherTabRootGoesToStartTab() {
        val nav = NavState(Tab.HOME)
        nav.select(Tab.LIBRARY)
        assertTrue(nav.pop())
        assertEquals(Tab.HOME, nav.tab)
    }
}
