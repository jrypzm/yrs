package app.opalin

import coil3.ImageLoader
import coil3.PlatformContext
import coil3.test.FakeImage
import coil3.test.FakeImageLoaderEngine

/** The app under Robolectric (see robolectric.properties): images load instantly with no network, threads or decoding. */
class TestApp : App() {
    override fun newImageLoader(context: PlatformContext): ImageLoader =
        ImageLoader.Builder(context)
            .components { add(FakeImageLoaderEngine.Builder().default(FakeImage()).build()) }
            .build()
}
