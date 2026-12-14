package app.opalin.core.innertube

/** Innertube clients Opalin speaks as. Versions live here so they are easy to bump. */
enum class ClientKind { TV, WEB, ANDROID_VR }

data class ClientSpec(
    val name: String,
    val version: String,
    val id: Int,
    val userAgent: String,
    val extra: Map<String, Any> = emptyMap(),
)

object Clients {
    // Signed-in calls (home, subscriptions, history, likes): the TV client accepts the device-flow token.
    val TV = ClientSpec(
        name = "TVHTML5",
        version = "7.20260311.12.00",
        id = 7,
        userAgent = "Mozilla/5.0 (ChromiumStylePlatform) Cobalt/Version",
    )

    // Anonymous search / channel / comments (the WEB client rejects the TV token).
    val WEB = ClientSpec(
        name = "WEB",
        version = "2.20260206.01.00",
        id = 1,
        userAgent = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
    )

    // Player requests: returns adaptive streams with direct URLs (no JS challenge).
    val ANDROID_VR = ClientSpec(
        name = "ANDROID_VR",
        version = "1.65.10",
        id = 28,
        userAgent = "com.google.android.apps.youtube.vr.oculus/1.65.10 (Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip",
        extra = mapOf(
            "deviceMake" to "Oculus",
            "deviceModel" to "Quest 3",
            "androidSdkVersion" to 32,
            "osName" to "Android",
            "osVersion" to "12L",
        ),
    )

    fun of(kind: ClientKind) = when (kind) {
        ClientKind.TV -> TV
        ClientKind.WEB -> WEB
        ClientKind.ANDROID_VR -> ANDROID_VR
    }
}
