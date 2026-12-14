package app.opalin.ui.signin

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.opalin.container
import app.opalin.core.auth.DeviceCode

/** Device-code sign-in, exactly like Opaline: show a code, the user approves it at google.com/device. */
@Composable
fun SignInScreen(onDone: () -> Unit) {
    val ctx = LocalContext.current
    val c = ctx.container
    var code by remember { mutableStateOf<DeviceCode?>(null) }
    var error by remember { mutableStateOf<String?>(null) }
    var attempt by remember { mutableIntStateOf(0) }

    LaunchedEffect(attempt) {
        error = null
        code = null
        try {
            val dc = c.auth.start()
            code = dc
            c.auth.poll(dc)
            c.log.log("Signed in")
            c.refreshSignIn()
            onDone()
        } catch (e: kotlinx.coroutines.CancellationException) {
            throw e
        } catch (e: Exception) {
            c.log.log("Sign-in failed: ${e.message}")
            error = e.message ?: "Sign-in failed. Check your connection and try again."
        }
    }

    Column(
        Modifier.fillMaxSize().padding(horizontal = 28.dp),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text("Sign in to YouTube", style = MaterialTheme.typography.titleLarge)
        Spacer(Modifier.height(10.dp))
        Text(
            "Open google.com/device on this phone or any other device, sign in, and enter this code.",
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            textAlign = TextAlign.Center,
        )
        Spacer(Modifier.height(32.dp))
        val dc = code
        when {
            error != null -> {
                Text(error!!, color = MaterialTheme.colorScheme.error, textAlign = TextAlign.Center)
                Spacer(Modifier.height(16.dp))
                Button(onClick = { attempt++ }) { Text("Get a new code") }
            }
            dc == null -> CircularProgressIndicator()
            else -> {
                Text(dc.userCode, fontFamily = FontFamily.Monospace, fontWeight = FontWeight.SemiBold, fontSize = 34.sp, letterSpacing = 3.sp)
                Spacer(Modifier.height(28.dp))
                Button(onClick = {
                    copy(ctx, dc.userCode)
                    ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(dc.verificationUrl)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                }) { Text("Copy code and open google.com/device") }
                Spacer(Modifier.height(8.dp))
                OutlinedButton(onClick = { copy(ctx, dc.userCode) }) { Text("Copy code") }
                Spacer(Modifier.height(24.dp))
                Text("Waiting for approval…", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
        Spacer(Modifier.height(24.dp))
        TextButton(onClick = onDone) { Text("Not now") }
    }
}

private fun copy(ctx: Context, text: String) {
    (ctx.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).setPrimaryClip(ClipData.newPlainText("YouTube code", text))
}
