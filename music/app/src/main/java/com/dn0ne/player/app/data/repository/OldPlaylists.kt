// Pearl: modified from Lotus by dn0ne (GPL-3.0). The database of earlier versions, opened one last time to take the
// hearts and playlists out of it. The version after this one no longer has it.
package com.dn0ne.player.app.data.repository

import android.content.Context
import com.dn0ne.player.app.domain.track.Playlist
import io.realm.kotlin.Realm
import io.realm.kotlin.RealmConfiguration
import io.realm.kotlin.ext.query
import io.realm.kotlin.types.RealmObject
import io.realm.kotlin.types.annotations.PrimaryKey
import java.io.File
import kotlinx.serialization.json.Json

/** Null when this phone never had one. */
fun oldPlaylists(ctx: Context): List<Playlist>? {
    if (!File(ctx.filesDir, "default.realm").exists()) return null
    val realm = Realm.open(RealmConfiguration.create(schema = setOf(LyricsJson::class, PlaylistJson::class)))
    try {
        // it kept the newest last
        return realm.query<PlaylistJson>().find().map { Json.decodeFromString<Playlist>(it.json) }.reversed()
    } finally {
        realm.close()
    }
}

class PlaylistJson : RealmObject {
    @PrimaryKey
    var name: String = ""
    var json: String = ""
}

/** Long empty, but the database was made with it. */
class LyricsJson : RealmObject {
    @PrimaryKey
    var uri: String = ""
    var json: String = ""
}
