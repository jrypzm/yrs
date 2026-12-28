package com.dn0ne.player.app.di

import com.dn0ne.player.R
import com.dn0ne.player.app.data.SavedPlayerState
import com.dn0ne.player.app.data.repository.FilePlaylistRepository
import com.dn0ne.player.app.data.repository.PlaylistRepository
import com.dn0ne.player.app.data.repository.TrackRepository
import com.dn0ne.player.app.data.repository.TrackRepositoryImpl
import com.dn0ne.player.app.presentation.PlayerViewModel
import com.dn0ne.player.app.presentation.components.snackbar.SnackbarController
import com.dn0ne.player.app.presentation.components.snackbar.SnackbarEvent
import java.io.File
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import org.koin.android.ext.koin.androidContext
import org.koin.core.module.dsl.viewModel
import org.koin.dsl.module

val playerModule = module {
    single<TrackRepository> { TrackRepositoryImpl(context = androidContext(), settings = get()) }
    single<SavedPlayerState> { SavedPlayerState(context = androidContext()) }
    single<PlaylistRepository> {
        val ctx = androidContext()
        // Up to 1.0.22 a large database held the lists. That version took them out; its files go only when that is certain.
        val old = ctx.filesDir.listFiles { f -> f.name.startsWith("default.realm") }.orEmpty()
        if (File(ctx.filesDir, "playlists.moved").exists()) old.forEach { it.deleteRecursively() }
        else if (old.isNotEmpty()) CoroutineScope(Dispatchers.Main).launch { SnackbarController.sendEvent(SnackbarEvent(R.string.lists_not_moved)) }
        FilePlaylistRepository(ctx.filesDir)
    }
    viewModel<PlayerViewModel> {
        PlayerViewModel(savedPlayerState = get(), trackRepository = get(), playlistRepository = get(), settings = get(), musicScanner = get())
    }
}
