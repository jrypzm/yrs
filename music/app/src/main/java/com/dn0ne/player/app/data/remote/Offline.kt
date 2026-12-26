// yrs. music: modified from Lotus by dn0ne (GPL-3.0). This app has no internet access, so the
// service that used to download track details (MusicBrainz) answers locally.
package com.dn0ne.player.app.data.remote

import com.dn0ne.player.app.data.remote.metadata.MetadataProvider
import com.dn0ne.player.app.domain.metadata.MetadataSearchResult
import com.dn0ne.player.app.domain.result.DataError
import com.dn0ne.player.app.domain.result.Result

/** Track details are edited by hand; nothing is looked up online. */
class OfflineMetadataProvider : MetadataProvider {
    override suspend fun searchMetadata(query: String, trackDuration: Long): Result<List<MetadataSearchResult>, DataError> = Result.Error(DataError.Network.NoInternet)
    override suspend fun getCoverArtBytes(searchResult: MetadataSearchResult): Result<ByteArray, DataError> = Result.Error(DataError.Network.NoInternet)
}
