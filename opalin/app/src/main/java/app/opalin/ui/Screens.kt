package app.opalin.ui

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import app.opalin.ui.signin.SignInScreen

/** Routes a screen to its composable. Filled in screen by screen. */
@Composable
fun Screens(screen: Screen, signedIn: Boolean) {
    val nav = LocalNav.current
    when (screen) {
        Screen.SignIn -> SignInScreen(onDone = { nav.pop() })
        else -> Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { Text(screen.toString()) }
    }
}
