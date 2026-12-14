package app.opalin.download

import java.io.File

/** Names partial download files so a retry never appends one format's bytes onto another's. */
object DownloadParts {
    fun part(dir: File, name: String, itag: Int, length: Long?): File = File(dir, "$name.$itag-${length ?: 0}.part")

    /** Deletes [name]'s partial files from earlier attempts with a different format. */
    fun dropStale(dir: File, name: String, keep: File) {
        dir.listFiles { f -> f.name.startsWith("$name.") && f.name.endsWith(".part") && f != keep }?.forEach { it.delete() }
    }
}
