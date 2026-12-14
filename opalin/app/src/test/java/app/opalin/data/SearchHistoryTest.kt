package app.opalin.data

import org.junit.Assert.assertEquals
import org.junit.Test

class SearchHistoryTest {
    @Test fun newestFirstNoDuplicatesCapped() {
        var h = emptyList<String>()
        h = SearchHistory.add(h, "cats")
        h = SearchHistory.add(h, "dogs")
        h = SearchHistory.add(h, "  Cats ")
        assertEquals(listOf("Cats", "dogs"), h)
        repeat(30) { h = SearchHistory.add(h, "q$it") }
        assertEquals(SearchHistory.MAX, h.size)
        assertEquals("q29", h.first())
    }

    @Test fun blankIgnored() {
        assertEquals(listOf("a"), SearchHistory.add(listOf("a"), "   "))
    }
}
