package app.opalin.player

import kotlinx.coroutines.CancellationException
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

class AttemptTest {
    @Test fun failuresBecomeResults() {
        assertTrue(attempt { error("offline") }.isFailure)
    }

    @Test fun cancellationIsNeverSwallowed() {
        // A superseded load must stop quietly, not write "was cancelled" over the next video.
        try { attempt { throw CancellationException("superseded") }; fail("cancellation swallowed") } catch (_: CancellationException) {}
    }
}
