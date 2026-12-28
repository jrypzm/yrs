package com.dn0ne.player.app.di

import com.dn0ne.player.R
import com.dn0ne.player.app.data.SavedPlayerState
import com.dn0ne.player.app.data.repository.FilePlaylistRepository
import com.dn0ne.player.app.data.repository.PlaylistRepository
import com.dn0ne.player.app.data.repository.TrackRepository
import com.dn0ne.player.app.data.repository.TrackRepositoryImpl
import com.dn0ne.player.app.data.repository.oldPlaylists
import com.dn0ne.player.app.presentation.PlayerViewModel
import com.dn0ne.player.app.presentation.components.snackbar.SnackbarController
import com.dn0ne.player.app.presentation.components.snackbar.SnackbarEvent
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
        FilePlaylistRepository(ctx.filesDir, { oldPlaylists(ctx) }) {
            CoroutineScope(Dispatchers.Main).launch { SnackbarController.sendEvent(SnackbarEvent(R.string.lists_moved)) }
        }
    }
    viewModel<PlayerViewModel> {
        PlayerViewModel(savedPlayerState = get(), trackRepository = get(), playlistRepository = get(), settings = get(), musicScanner = get())
    }
}
