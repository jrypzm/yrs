package app.opalin.debug

import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** In-memory log for Settings → Debug → Share debug log. Tokens are scrubbed before storing. */
class LogBuffer(private val capacity: Int = 600, private val clock: () -> Long = System::currentTimeMillis) {
    private val lines = ArrayDeque<String>()
    private val fmt = SimpleDateFormat("HH:mm:ss.SSS", Locale.US)

    @Synchronized fun log(msg: String) {
        val clean = msg
            .replace(Regex("Bearer\\s+[A-Za-z0-9._\\-]+"), "Bearer ***")
            .replace(Regex("(access_token|refresh_token|client_secret|code)=[^&\\s]+"), "$1=***")
        lines.addLast("${fmt.format(Date(clock()))} $clean")
        while (lines.size > capacity) lines.removeFirst()
        android.util.Log.i("Opalin", clean)
    }

    @Synchronized fun dump(): String = lines.joinToString("\n")
}
