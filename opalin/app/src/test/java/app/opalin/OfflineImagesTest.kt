package app.opalin

import coil3.SingletonImageLoader
import coil3.request.ImageRequest
import coil3.request.SuccessResult
import coil3.test.FakeImage
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment

/**
 * Tests never download or decode real thumbnails: background decoding through Robolectric's native
 * graphics made the test JVM abort at random ("Class not found: java/nio/FloatBuffer").
 */
@RunWith(RobolectricTestRunner::class)
class OfflineImagesTest {
    @Test fun thumbnailsInTestsComeFromAFakeLoaderNotTheNetwork() = runBlocking {
        val ctx = RuntimeEnvironment.getApplication()
        val result = SingletonImageLoader.get(ctx).execute(ImageRequest.Builder(ctx).data("https://i.ytimg.com/vi/dQw4w9WgXcQ/hqdefault.jpg").build())
        assertTrue("got $result", result is SuccessResult && result.image is FakeImage)
    }
}
