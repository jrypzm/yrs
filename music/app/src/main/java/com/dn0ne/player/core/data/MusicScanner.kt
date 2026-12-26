package com.dn0ne.player.core.data

import android.content.Context
import android.media.MediaScannerConnection
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import com.dn0ne.player.R
import com.dn0ne.player.app.presentation.components.snackbar.SnackbarController
import com.dn0ne.player.app.presentation.components.snackbar.SnackbarEvent
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.io.File
import java.util.concurrent.atomic.AtomicInteger
import kotlin.coroutines.coroutineContext
import kotlin.coroutines.resume

/**
 * Brings the phone's own list of sound files up to date.
 *
 * Since Android 11 an app only sees the files that are on that list already, so walking the folders here
 * finds nothing new. The phone's scanner does see everything: it is handed whole folders, goes through all that is
 * inside, and only opens files that are new or have changed.
 */
class MusicScanner(
    private val context: Context,
    private val settings: Settings
) {
    private val byPhone = Build.VERSION.SDK_INT >= Build.VERSION_CODES.R

    /** The chosen folders only. Returns once the phone is done with them. */
    suspend fun refreshMedia(showMessages: Boolean = true) = withContext(Dispatchers.IO) {
        try {
            val folders = if (settings.isScanModeInclusive.value) {
                settings.extraScanFolders.value.map { File(it) } +
                    if (settings.scanMusicFolder.value) listOf(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC)) else emptyList()
            } else {
                everywhere().filter { it.path !in settings.excludedScanFolders.value }
            }
            val known = if (byPhone) emptyMap() else knownFiles()
            outermost(folders).forEach { look(it, known) }
            if (showMessages) say(R.string.refreshed_successfully)
        } catch (e: CancellationException) {
            throw e
        } catch (_: Exception) {
            if (showMessages) say(R.string.failed_to_refresh)
        }
    }

    /** One folder, picked by hand. */
    suspend fun scanFolder(path: String) = withContext(Dispatchers.IO) {
        try {
            look(File(path), if (byPhone) emptyMap() else knownFiles())
            say(R.string.scanned_successfully)
        } catch (e: CancellationException) {
            throw e
        } catch (_: Exception) {
            say(R.string.failed_to_scan)
        }
    }

    /** The whole phone and any memory card, folder by folder. [step] hears which one is next. */
    suspend fun searchEverywhere(step: (folder: String, number: Int, of: Int) -> Unit) = withContext(Dispatchers.IO) {
        val all = everywhere()
        val known = if (byPhone) emptyMap() else knownFiles()
        all.forEachIndexed { i, folder ->
            coroutineContext.ensureActive()
            step(folder.name, i + 1, all.size)
            // one unreadable folder is no reason to stop
            try { look(folder, known) } catch (e: CancellationException) { throw e } catch (_: Exception) {}
        }
    }

    private fun everywhere(): List<File> =
        context.getExternalFilesDirs(null).filterNotNull().map { File(it.path.substringBefore("/Android/")) }.distinct().flatMap { foldersOf(it) }

    private suspend fun look(folder: File, known: Map<String, Pair<Long, Long>>) {
        if (byPhone) { index(listOf(folder.path)); return }
        // Older phones show an app every file, and their scanner takes files only: hand over what is new, changed or gone.
        val here = folder.walkTopDown().onEnter { !it.name.startsWith(".") && !File(it, ".nomedia").exists() }
            .filter { it.isFile && it.extension.lowercase() in sounds }.toList()
        val changed = here.filter { f -> known[f.path].let { it == null || it.first != f.length() || it.second != f.lastModified() / 1000 } }.map { it.path }
        val seen = here.mapTo(HashSet()) { it.path }
        val gone = known.keys.filter { it.startsWith(folder.path + "/") && it !in seen && !File(it).exists() }
        index(changed + gone)
    }

    /** Hands [paths] to the phone's scanner and waits for its answer; a scanner that never answers is not waited for. */
    private suspend fun index(paths: List<String>) {
        if (paths.isEmpty()) return
        withTimeoutOrNull(120_000) {
            suspendCancellableCoroutine { done ->
                val left = AtomicInteger(paths.size)
                MediaScannerConnection.scanFile(context, paths.toTypedArray(), null) { _, _ -> if (left.decrementAndGet() == 0 && done.isActive) done.resume(Unit) }
            }
        }
    }

    /** Every sound file the phone already lists: its path, size and the time it last changed. */
    private fun knownFiles(): Map<String, Pair<Long, Long>> {
        val out = HashMap<String, Pair<Long, Long>>()
        context.contentResolver.query(
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
            arrayOf(MediaStore.Audio.Media.DATA, MediaStore.Audio.Media.SIZE, MediaStore.Audio.Media.DATE_MODIFIED),
            null, null, null,
        )?.use { c ->
            while (c.moveToNext()) c.getString(0)?.let { out[it] = c.getLong(1) to c.getLong(2) }
        }
        return out
    }

    private suspend fun say(message: Int) = SnackbarController.sendEvent(SnackbarEvent(message = message))

    companion object {
        private val sounds = setOf("mp3", "wav", "aac", "flac", "ogg", "oga", "opus", "m4a", "m4b", "mka", "wma", "amr", "3gp", "aif", "aiff", "alac", "ape", "wv")
        private val first = listOf("Music", "Download", "Downloads", "Audiobooks", "Podcasts", "Recordings")
        // mostly pictures, so slow and unlikely
        private val last = listOf("Pictures", "Movies", "DCIM")

        /** The folders of a storage in the order most likely to hold music. Of Android's own, only the part apps share. */
        fun foldersOf(root: File): List<File> =
            root.listFiles().orEmpty().filter { it.isDirectory && !it.name.startsWith(".") }
                .flatMap { if (it.name == "Android") File(it, "media").listFiles().orEmpty().filter { d -> d.isDirectory } else listOf(it) }
                .sortedWith(compareBy({ d -> first.indexOf(d.name).let { if (it >= 0) it else if (d.name in last) 200 else 100 } }, { it.name.lowercase() }))

        /** A folder inside another one on the list is already covered. */
        fun outermost(folders: List<File>): List<File> =
            folders.distinctBy { it.path }.filter { f -> folders.none { it.path != f.path && f.path.startsWith(it.path + "/") } }
    }
}
