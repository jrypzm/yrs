package com.dn0ne.player.setup.di

import com.dn0ne.player.setup.data.SetupState
import org.koin.android.ext.koin.androidContext
import org.koin.dsl.module

val setupModule = module {
    single<SetupState> { SetupState(context = androidContext()) }
}
