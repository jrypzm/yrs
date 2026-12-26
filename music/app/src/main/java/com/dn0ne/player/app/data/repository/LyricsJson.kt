// yrs. music: modified from Lotus by dn0ne (GPL-3.0).
package com.dn0ne.player.app.data.repository

import io.realm.kotlin.types.RealmObject
import io.realm.kotlin.types.annotations.PrimaryKey

/**
 * Lyrics are gone from the app, but the database on phones was made with this table in it.
 * Keeping the empty shape means the playlists beside it open without a migration.
 */
class LyricsJson() : RealmObject {
    @PrimaryKey
    var uri: String = ""
    var json: String = ""
}
