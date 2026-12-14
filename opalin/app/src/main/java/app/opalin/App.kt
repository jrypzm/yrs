package app.opalin

import android.app.Application
import android.content.Context
import androidx.work.Configuration
import coil3.ImageLoader
import coil3.PlatformContext
import coil3.SingletonImageLoader
import coil3.disk.DiskCache
import coil3.disk.directory
import coil3.memory.MemoryCache
import coil3.network.okhttp.OkHttpNetworkFetcherFactory
import coil3.request.crossfade

open class App : Application(), SingletonImageLoader.Factory, Configuration.Provider {
    /** WorkManager starts on first use (a download) instead of at every app launch. */
    override val workManagerConfiguration: Configuration get() = Configuration.Builder().build()

    val container by lazy { AppContainer(this) }

    override fun newImageLoader(context: PlatformContext): ImageLoader =
        ImageLoader.Builder(context)
            .components { add(OkHttpNetworkFetcherFactory(callFactory = { container.okHttp })) }
            .memoryCache { MemoryCache.Builder().maxSizePercent(context, 0.2).build() }
            .diskCache { DiskCache.Builder().directory(context.cacheDir.resolve("img")).maxSizeBytes(150L * 1024 * 1024).build() }
            .crossfade(120)
            .build()
}

val Context.container: AppContainer get() = (applicationContext as App).container

/** "1.0.<CI run>" from the installed package, for About and the debug log. */
val Context.appVersion: String
    get() = runCatching { packageManager.getPackageInfo(packageName, 0).versionName }.getOrNull() ?: app.opalin.core.Opalin.VERSION
