package app.opalin.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp
import app.opalin.data.ThemeMode

/** The opal shimmer: used only on the seek bar and the active tab marker. */
object Opal {
    val pearl = Color(0xFF9DB7FF)
    val lilac = Color(0xFFC8A8FF)
    val mint = Color(0xFF9FE6D0)
    val brush = Brush.linearGradient(listOf(pearl, lilac, mint))
}

private val Dark = darkColorScheme(
    primary = Color(0xFFE6E8F0),
    onPrimary = Color(0xFF15161B),
    secondary = Color(0xFFB8BCCB),
    background = Color(0xFF121317),
    onBackground = Color(0xFFF2F2F5),
    surface = Color(0xFF121317),
    onSurface = Color(0xFFF2F2F5),
    surfaceVariant = Color(0xFF1E2026),
    onSurfaceVariant = Color(0xFF9A9CA8),
    surfaceContainer = Color(0xFF1A1B20),
    surfaceContainerHigh = Color(0xFF23252B),
    outline = Color(0xFF3A3C44),
    outlineVariant = Color(0xFF2A2C33),
    error = Color(0xFFFF8A80),
)

private val Amoled = Dark.copy(
    background = Color.Black,
    surface = Color.Black,
    surfaceVariant = Color(0xFF16171B),
    surfaceContainer = Color(0xFF0F1013),
    surfaceContainerHigh = Color(0xFF18191D),
    outlineVariant = Color(0xFF1F2025),
)

private val Light = lightColorScheme(
    primary = Color(0xFF15161B),
    onPrimary = Color.White,
    secondary = Color(0xFF4A4D57),
    background = Color(0xFFFAFAFC),
    onBackground = Color(0xFF15161B),
    surface = Color(0xFFFAFAFC),
    onSurface = Color(0xFF15161B),
    surfaceVariant = Color(0xFFEDEEF2),
    onSurfaceVariant = Color(0xFF5E616C),
    surfaceContainer = Color(0xFFF1F2F5),
    surfaceContainerHigh = Color(0xFFE8E9EE),
    outline = Color(0xFFC9CBD3),
    outlineVariant = Color(0xFFE1E2E8),
)

private val Type = Typography(
    titleLarge = TextStyle(fontSize = 22.sp, lineHeight = 28.sp, fontWeight = FontWeight.SemiBold, letterSpacing = (-0.2).sp),
    titleMedium = TextStyle(fontSize = 16.sp, lineHeight = 22.sp, fontWeight = FontWeight.Medium),
    titleSmall = TextStyle(fontSize = 14.sp, lineHeight = 20.sp, fontWeight = FontWeight.Medium),
    bodyLarge = TextStyle(fontSize = 15.sp, lineHeight = 22.sp),
    bodyMedium = TextStyle(fontSize = 14.sp, lineHeight = 20.sp),
    bodySmall = TextStyle(fontSize = 12.5.sp, lineHeight = 17.sp),
    labelLarge = TextStyle(fontSize = 14.sp, lineHeight = 20.sp, fontWeight = FontWeight.Medium),
    labelMedium = TextStyle(fontSize = 12.sp, lineHeight = 16.sp, fontWeight = FontWeight.Medium),
    labelSmall = TextStyle(fontSize = 11.sp, lineHeight = 14.sp, fontWeight = FontWeight.Medium),
)

val LocalIsDark = staticCompositionLocalOf { true }

@Composable
fun OpalinTheme(mode: ThemeMode, content: @Composable () -> Unit) {
    val dark = when (mode) {
        ThemeMode.SYSTEM -> isSystemInDarkTheme()
        ThemeMode.LIGHT -> false
        ThemeMode.DARK, ThemeMode.AMOLED -> true
    }
    val scheme = when {
        !dark -> Light
        mode == ThemeMode.AMOLED || mode == ThemeMode.SYSTEM -> Amoled
        else -> Dark
    }
    androidx.compose.runtime.CompositionLocalProvider(LocalIsDark provides dark) {
        MaterialTheme(colorScheme = scheme, typography = Type) {
            // Without a Surface at the root, plain Text falls back to black: give every screen the
            // theme's text colour so dark and true-black modes stay readable.
            androidx.compose.runtime.CompositionLocalProvider(
                androidx.compose.material3.LocalContentColor provides scheme.onBackground,
                content = content,
            )
        }
    }
}
