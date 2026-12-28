package com.dn0ne.player

import android.app.Application
import coil3.ImageLoader
import coil3.SingletonImageLoader
import coil3.memory.MemoryCache
import coil3.request.crossfade
import com.dn0ne.player.app.di.playerModule
import com.dn0ne.player.core.di.appModule
import com.dn0ne.player.setup.di.setupModule
import org.koin.android.ext.koin.androidContext
import org.koin.core.context.startKoin

class PlayerApp: Application() {
    override fun onCreate() {
        super.onCreate()

        startKoin {
            androidContext(this@PlayerApp)
            modules(appModule, setupModule, playerModule)
        }

        // here, because a widget may want a cover before there is any screen
        SingletonImageLoader.setSafe {
            ImageLoader.Builder(this)
                .crossfade(220)
                .memoryCache { MemoryCache.Builder().maxSizePercent(this, 0.25).build() }
                .build()
        }
    }
}