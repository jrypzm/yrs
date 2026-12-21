// Type: Inter, set the way iOS sets SF Pro. Like SF Pro, Inter comes in a Text cut (open spacing, for small
// sizes) and a Display cut (tighter, for titles), and the app switches at 20 sp just as iOS switches from
// SF Pro Text to SF Pro Display. Letter spacing follows Inter's own size curve, so big titles sit tight and
// small labels breathe, the way SF's per-size tracking does. (SF Pro itself may only ship on Apple platforms.)

package app.yrs.pins

import androidx.compose.material3.Typography
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import kotlin.math.exp
import kotlin.math.roundToInt

val InterText = FontFamily(
    Font(R.font.inter_regular, FontWeight.Normal),
    Font(R.font.inter_medium, FontWeight.Medium),
    Font(R.font.inter_semibold, FontWeight.SemiBold),
    Font(R.font.inter_bold, FontWeight.Bold),
)

val InterDisplay = FontFamily(
    Font(R.font.inter_display_semibold, FontWeight.SemiBold),
    Font(R.font.inter_display_bold, FontWeight.Bold),
    Font(R.font.inter_display_black, FontWeight.Black),
)

/** Inter's dynamic metrics: tracking (in em) for a size, tighter as type gets bigger. */
private fun tracking(size: Float) = (-0.0223 + 0.185 * exp(-0.1745 * size)).toFloat()

private val trim = LineHeightStyle(LineHeightStyle.Alignment.Center, LineHeightStyle.Trim.None)

/**
 * A text style at `size` sp: the Display cut from 20 sp up, the Text cut below, with matching tracking and a
 * line height of about 1.2 (1.3 for body sizes), like iOS's text styles.
 */
fun type(size: Int, weight: FontWeight = FontWeight.Normal): TextStyle {
    val display = size >= 20
    val lh = if (size <= 17) (size * 1.3f).roundToInt() else (size * 1.2f).roundToInt()
    return TextStyle(
        fontFamily = if (display) InterDisplay else InterText,
        fontWeight = if (display && weight < FontWeight.SemiBold) FontWeight.SemiBold else weight,
        fontSize = size.sp,
        lineHeight = lh.sp,
        letterSpacing = tracking(size.toFloat()).em,
        lineHeightStyle = trim,
        platformStyle = PlatformTextStyle(includeFontPadding = false),
    )
}

/** iOS's text styles (at the default size), named the same way. */
object T {
    val largeTitle = type(32, FontWeight.Bold)
    val title2 = type(22, FontWeight.Bold)
    val title3 = type(20, FontWeight.SemiBold)
    val headline = type(17, FontWeight.SemiBold)
    val body = type(17)
    val callout = type(16)
    val subhead = type(15)
    val subheadStrong = type(15, FontWeight.SemiBold)
    val footnote = type(13)
    val footnoteStrong = type(13, FontWeight.SemiBold)
    val caption = type(12)
    val tab = type(11, FontWeight.Medium)
}

/** Everything Material draws (dialog buttons, text fields, menus) uses Inter too. */
val PinsTypography = Typography(
    displayLarge = type(48, FontWeight.Bold), displayMedium = type(40, FontWeight.Bold), displaySmall = type(34, FontWeight.Bold),
    headlineLarge = type(32, FontWeight.Bold), headlineMedium = type(28, FontWeight.Bold), headlineSmall = type(24, FontWeight.Bold),
    titleLarge = type(20, FontWeight.SemiBold), titleMedium = type(17, FontWeight.SemiBold), titleSmall = type(15, FontWeight.SemiBold),
    bodyLarge = type(17), bodyMedium = type(15), bodySmall = type(13),
    labelLarge = type(15, FontWeight.SemiBold), labelMedium = type(13, FontWeight.Medium), labelSmall = type(11, FontWeight.Medium),
)
