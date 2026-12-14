package app.opalin.ui.feed

import app.opalin.core.model.FeedPage
import app.opalin.core.model.Shelf
import app.opalin.core.model.VideoItem
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlinx.coroutines.launch
import kotlinx.coroutines.asCoroutineDispatcher
import kotlin.coroutines.EmptyCoroutineContext

@OptIn(ExperimentalCoroutinesApi::class)
class PagedFeedTest {
    private fun page(vararg ids: String, next: String? = null) =
        FeedPage(listOf(Shelf("s", ids.map { VideoItem(it, "t$it") })), next = next)

    @Test fun loadsFirstPageThenMoreAtEnd() = runTest {
        val asked = mutableListOf<String?>()
        val feed = PagedFeed(this, EmptyCoroutineContext) { t -> asked += t; if (t == null) page("a", "b", next = "p2") else page("c") }
        feed.refresh(); advanceUntilIdle()
        assertEquals(listOf("a", "b"), feed.items.map { it.id })
        assertTrue(feed.canLoadMore)
        feed.loadMore(); advanceUntilIdle()
        assertEquals(listOf("a", "b", "c"), feed.items.map { it.id })
        assertFalse(feed.canLoadMore)
        feed.loadMore(); advanceUntilIdle()
        assertEquals(listOf(null, "p2"), asked) // no request once the end is reached
    }

    @Test fun errorShowsRetryAndKeepsItems() = runTest {
        var fail = false
        val feed = PagedFeed(this, EmptyCoroutineContext) { t -> if (fail) error("offline") else page("a", next = "p2") }
        feed.refresh(); advanceUntilIdle()
        fail = true
        feed.loadMore(); advanceUntilIdle()
        assertNotNull(feed.error)
        assertEquals(listOf("a"), feed.items.map { it.id })
        fail = false
        feed.retry(); advanceUntilIdle()
        assertNull(feed.error)
    }

    @Test fun duplicatesAcrossPagesDropped() = runTest {
        val feed = PagedFeed(this, EmptyCoroutineContext) { t -> if (t == null) page("a", "b", next = "x") else page("b", "c") }
        feed.refresh(); advanceUntilIdle()
        feed.loadMore(); advanceUntilIdle()
        assertEquals(listOf("a", "b", "c"), feed.items.map { it.id })
    }

    @Test fun refreshReplacesItems() = runTest {
        var n = 0
        val feed = PagedFeed(this, EmptyCoroutineContext) { n++; page("v$n") }
        feed.refresh(); advanceUntilIdle()
        feed.refresh(); advanceUntilIdle()
        assertEquals(listOf("v2"), feed.items.map { it.id })
    }

    @Test fun continuationWithNothingNewKeepsLoading() = runTest {
        val feed = PagedFeed(this, EmptyCoroutineContext) { t ->
            when (t) { null -> page("a", "b", next = "p2"); "p2" -> page("a", "b", next = "p3"); else -> page("c") }
        }
        feed.refresh(); advanceUntilIdle()
        feed.loadMore(); advanceUntilIdle()
        assertEquals(listOf("a", "b", "c"), feed.items.map { it.id })
    }

    @Test fun emptyFirstPageWithMoreKeepsLoading() = runTest {
        val feed = PagedFeed(this, EmptyCoroutineContext) { t -> if (t == null) FeedPage(emptyList(), next = "p2") else page("a") }
        feed.refresh(); advanceUntilIdle()
        assertEquals(listOf("a"), feed.items.map { it.id })
    }

    @Test fun endlessEmptyPagesStopEventually() = runTest {
        var asked = 0
        val feed = PagedFeed(this, EmptyCoroutineContext) { asked++; FeedPage(emptyList(), next = "again") }
        feed.refresh(); advanceUntilIdle()
        assertTrue(asked in 2..10)
        assertFalse(feed.loading)
    }

    @Test fun pagesAreFetchedOffTheCallingThread() = kotlinx.coroutines.runBlocking {
        val main = java.util.concurrent.Executors.newSingleThreadExecutor { Thread(it, "fake-main") }
        val scope = kotlinx.coroutines.CoroutineScope(main.asCoroutineDispatcher())
        var thread = ""
        val done = kotlinx.coroutines.CompletableDeferred<Unit>()
        val feed = PagedFeed(scope, kotlinx.coroutines.Dispatchers.Default) { thread = Thread.currentThread().name; done.complete(Unit); page("a") }
        scope.launch { feed.refresh() }
        kotlinx.coroutines.withTimeout(5_000) { done.await() }
        main.shutdown()
        assertFalse("parsing a feed on the main thread drops frames", thread.startsWith("fake-main"))
    }
}
