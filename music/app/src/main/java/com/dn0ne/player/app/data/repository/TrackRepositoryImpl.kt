package com.dn0ne.player.app.data.repository

import android.content.ContentUris
import android.content.Context
import android.database.ContentObserver
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import androidx.core.database.getIntOrNull
import androidx.core.database.getLongOrNull
import androidx.core.database.getStringOrNull
import com.dn0ne.player.app.domain.track.Track
import com.dn0ne.player.app.domain.track.mediaItemOf
import com.dn0ne.player.core.data.Settings
import kotlinx.coroutines.channels.awaitClose
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.callbackFlow
import kotlinx.coroutines.flow.conflate
import java.util.concurrent.TimeUnit

class TrackRepositoryImpl(
    private val context: Context,
    private val settings: Settings,
) : TrackRepository {
    override fun getTracks(): List<Track> {
        val collection =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                MediaStore.Audio.Media.getContentUri(
                    MediaStore.VOLUME_EXTERNAL
                )
            } else {
                MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
            }

        val projection = arrayOf(
            MediaStore.Audio.Media._ID,
            MediaStore.Audio.Media.DATA,
            MediaStore.Audio.Media.DURATION,
            MediaStore.Audio.Media.ALBUM_ID,
            MediaStore.Audio.Media.SIZE,
            MediaStore.Audio.Media.DATE_MODIFIED,

            MediaStore.Audio.Media.TITLE,
            MediaStore.Audio.Media.ALBUM,
            MediaStore.Audio.Media.ARTIST,
            MediaStore.Audio.Media.ALBUM_ARTIST,
            MediaStore.Audio.Media.YEAR,
            MediaStore.Audio.Media.TRACK,
        )

        val isScanModeInclusive = settings.isScanModeInclusive.value
        val scanMusicFolder = settings.scanMusicFolder.value
        val extraScanFolders = settings.extraScanFolders.value
        val excludedScanFolders = settings.excludedScanFolders.value
        val ignoreShortTracks = settings.ignoreShortTracks

        val selection = buildString {
            if (ignoreShortTracks) {
                append("${MediaStore.Audio.Media.DURATION} >= ? AND ")
            }

            append("(")
            var scanFilter = ""
            scanFilter = if (isScanModeInclusive) {
                (listOf(scanMusicFolder).filter { it } + extraScanFolders)
                    .joinToString(" OR ") {
                        "${MediaStore.Audio.Media.DATA} LIKE ?"
                    }
            } else {
                excludedScanFolders.joinToString(" AND ") {
                    "${MediaStore.Audio.Media.DATA} NOT LIKE ?"
                }
            }
            append(scanFilter.ifBlank { if (isScanModeInclusive) 0 else 1 })
            append(")")
        }

        val selectionArgs = mutableListOf<String>().apply {
            if (ignoreShortTracks) {
                add(TimeUnit.MILLISECONDS.convert(30, TimeUnit.SECONDS).toString())
            }

            if (isScanModeInclusive) {
                if (scanMusicFolder) {
                    Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MUSIC)?.path?.let {
                        add("$it/%")
                    }
                }
                addAll(extraScanFolders.map { "$it/%" })
            } else {
                addAll(excludedScanFolders.map { "$it/%" })
            }
        }.toTypedArray()

        val query = context.contentResolver.query(
            collection,
            projection,
            selection,
            selectionArgs,
            null
        )

        val tracks = mutableListOf<Track>()
        query?.use { cursor ->
            val idColumn = cursor.getColumnIndex(MediaStore.Audio.Media._ID)
            val dataColumn = cursor.getColumnIndex(MediaStore.Audio.Media.DATA)
            val durationColumn = cursor.getColumnIndex(MediaStore.Audio.Media.DURATION)
            val albumIdColumn = cursor.getColumnIndex(MediaStore.Audio.Media.ALBUM_ID)
            val sizeColumn = cursor.getColumnIndex(MediaStore.Audio.Media.SIZE)
            val dateModifiedColumn =
                cursor.getColumnIndex(MediaStore.Audio.Media.DATE_MODIFIED)

            val titleColumn = cursor.getColumnIndex(MediaStore.Audio.Media.TITLE)
            val albumColumn = cursor.getColumnIndex(MediaStore.Audio.Media.ALBUM)
            val artistColumn = cursor.getColumnIndex(MediaStore.Audio.Media.ARTIST)
            val albumArtistColumn = cursor.getColumnIndex(MediaStore.Audio.Media.ALBUM_ARTIST)
            val yearColumn = cursor.getColumnIndex(MediaStore.Audio.Media.YEAR)
            val trackNumberColumn = cursor.getColumnIndex(MediaStore.Audio.Media.TRACK)

            while (cursor.moveToNext()) {
                val id = cursor.getLongOrNull(idColumn) ?: continue
                val data = cursor.getStringOrNull(dataColumn) ?: continue
                val duration = cursor.getIntOrNull(durationColumn) ?: continue
                val albumId = cursor.getLongOrNull(albumIdColumn) ?: continue
                val size = cursor.getLongOrNull(sizeColumn) ?: continue
                val dateModified = cursor.getLongOrNull(dateModifiedColumn) ?: continue

                val title = cursor.getStringOrNull(titleColumn)
                val album = cursor.getStringOrNull(albumColumn)
                val artist = cursor.getStringOrNull(artistColumn)
                val albumArtist = cursor.getStringOrNull(albumArtistColumn)
                val year = cursor.getStringOrNull(yearColumn)
                val trackNumber = cursor.getStringOrNull(trackNumberColumn)
                val bitrate = calcBitrate(size = size, duration = duration)?.toString()

                val uri: Uri = ContentUris.withAppendedId(
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        MediaStore.Audio.Media.getContentUri(
                            MediaStore.VOLUME_EXTERNAL
                        )
                    } else {
                        MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
                    },
                    id
                )

                val albumArtUri = ContentUris.withAppendedId(
                    Uri.parse("content://media/external/audio/albumart"),
                    albumId
                )
                val mediaItem = mediaItemOf(uri)

                tracks += Track(
                    uri = uri,
                    mediaItem = mediaItem,
                    coverArtUri = albumArtUri,
                    duration = duration,
                    size = size,
                    dateModified = dateModified,
                    data = data,

                    title = title,
                    album = album,
                    artist = artist,
                    albumArtist = albumArtist,
                    year = year,
                    trackNumber = trackNumber,
                    bitrate = bitrate
                )
            }
        }

        return tracks
    }

    override fun getFoldersWithAudio(): Map<String, Int> {
        val collection =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                MediaStore.Audio.Media.getContentUri(
                    MediaStore.VOLUME_EXTERNAL
                )
            } else {
                MediaStore.Audio.Media.EXTERNAL_CONTENT_URI
            }

        val projection = arrayOf(
            MediaStore.Audio.Media.DATA
        )

        val selection = "${MediaStore.Audio.Media.DURATION} >= ?"

        val selectionArgs = arrayOf(
            TimeUnit.MILLISECONDS.convert(30, TimeUnit.SECONDS).toString()
        )

        val query = context.contentResolver.query(
            collection,
            projection,
            selection.takeIf { settings.ignoreShortTracks },
            selectionArgs. takeIf { settings.ignoreShortTracks },
            null
        )

        val paths = HashMap<String, Int>()
        query?.use { cursor ->
            val dataColumn = cursor.getColumnIndex(MediaStore.Audio.Media.DATA)
            if (dataColumn < 0) return emptyMap()

            while (cursor.moveToNext()) {
                val data = cursor.getStringOrNull(dataColumn) ?: continue
                paths.merge(data.substringBeforeLast('/'), 1, Int::plus)
            }
        }

        return paths
    }

    /** A tap on the shoulder whenever the phone's music list changes. */
    override fun changes(): Flow<Unit> = callbackFlow {
        val watcher = object : ContentObserver(Handler(Looper.getMainLooper())) {
            override fun onChange(selfChange: Boolean) { trySend(Unit) }
        }
        context.contentResolver.registerContentObserver(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, true, watcher)
        awaitClose { context.contentResolver.unregisterContentObserver(watcher) }
    }.conflate()

    fun calcBitrate(size: Long, duration: Int): Int? {
        if (duration <= 0) return null
        return ((size * 8) / duration).toInt()
    }
}
