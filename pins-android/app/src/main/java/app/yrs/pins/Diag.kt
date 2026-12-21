// Diagnostics: a short in-memory log of what the app asked Pinterest and how long it took, sign-in events,
// video errors and the key timings. Shown in Account › Diagnostics so one screenshot says what went wrong.
// Never logs cookies, tokens, passwords or query strings.

package app.yrs.pins

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.os.SystemClock
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import kotlinx.coroutines.launch

object Diag {
    /** When the process started, for "time to first pins". */
    val startedAt: Long = SystemClock.elapsedRealtime()
    val lines = mutableStateListOf<String>()
    private val fmt = SimpleDateFormat("HH:mm:ss", Locale.US)
    private val timings = LinkedHashMap<String, Long>()

    fun log(s: String) {
        val now = Date()
        // formatting happens on the main thread: SimpleDateFormat isn't safe to share between threads
        appScope.launch { lines.add(0, "${fmt.format(now)}  $s"); while (lines.size > 120) lines.removeAt(lines.size - 1) }
    }

    /** Record a named timing once (e.g. "first pins"), in ms since launch. */
    fun mark(name: String) {
        synchronized(timings) { if (timings.containsKey(name)) return; timings[name] = SystemClock.elapsedRealtime() - startedAt }
        log("⏱ $name: ${timings[name]} ms after launch")
    }

    fun ms(since: Long) = SystemClock.elapsedRealtime() - since

    fun summary(): String = buildString {
        appendLine("yrs. pins ${BuildConfigInfo.version} · Android ${android.os.Build.VERSION.RELEASE} · ${android.os.Build.MODEL}")
        appendLine("Signed in: ${Account.signedIn} · sign-in cookie present: ${Account.hasAuthCookie()} · rejected: ${Account.expired}")
        synchronized(timings) { timings.forEach { (k, v) -> appendLine("$k: $v ms") } }
        appendLine()
        lines.forEach { appendLine(it) }
    }
}

/** The app's version name, read once from the package. */
object BuildConfigInfo {
    var version = "?"
    fun init(ctx: Context) {
        version = runCatching { ctx.packageManager.getPackageInfo(ctx.packageName, 0).versionName }.getOrNull() ?: "?"
    }
}

/** The Diagnostics screen. */
class DiagnosticsRoute : Route() {
    @Composable override fun Content(nav: Nav) {
        val ctx = LocalContext.current
        Column(Modifier.fillMaxSize().background(Style.bg)) {
            TopBar("Diagnostics", nav) {
                TextAction("Copy", Style.accent) {
                    val cm = ctx.getSystemService(ClipboardManager::class.java)
                    cm.setPrimaryClip(ClipData.newPlainText("yrs. pins diagnostics", Diag.summary()))
                    Toasts.show("Copied. Paste it in a message.")
                }
            }
            Text(Diag.summary().substringBefore("\n\n"), color = Color.White, style = T.footnote,
                modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp))
            LazyColumn(Modifier.fillMaxSize().padding(horizontal = 16.dp)) {
                items(Diag.lines.toList()) { l -> Text(l, color = Style.dim, style = T.caption, modifier = Modifier.padding(vertical = 3.dp)) }
            }
        }
    }
}
