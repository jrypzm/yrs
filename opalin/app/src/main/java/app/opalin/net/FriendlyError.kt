package app.opalin.net

import app.opalin.core.innertube.SignedOut
import java.net.SocketTimeoutException
import java.net.UnknownHostException

/** What to show a person for a failure: what happened and what to try, not a stack-trace message. */
fun friendlyError(e: Throwable): String = when (e) {
    // Android reports this when the phone has no connection, a DNS filter blocks YouTube,
    // or the app's own network access is switched off.
    is UnknownHostException -> "Can't reach YouTube. Check your connection, and that Opalin is allowed to use Wi-Fi and mobile data (Settings > Apps > Opalin), and that no Private DNS, VPN or ad blocker is blocking YouTube."
    is SocketTimeoutException -> "YouTube took too long to answer. Check your connection and try again."
    is SignedOut -> "Your YouTube sign-in ended. Sign in again."
    else -> e.message ?: "Something went wrong. Try again."
}
