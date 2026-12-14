package app.opalin.core.innertube

/** Innertube clients Opalin speaks as. Versions live here so they are easy to bump. */
enum class ClientKind { TV, WEB, ANDROID_VR, VISIONOS }

data class ClientSpec(
    val name: String,
    val version: String,
    val id: Int,
    val userAgent: String,
    val extra: Map<String, Any> = emptyMap(),
    /** Extra request headers this client sends. */
    val headers: Map<String, String> = emptyMap(),
) {
    /** The user agent with `{gl}` filled in (the visionOS app puts the country in it). */
    fun userAgent(gl: String) = userAgent.replace("{gl}", gl)
}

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

    // Player requests (since Aug 2026, when googlevideo began refusing ANDROID_VR URLs): the Apple
    // Vision Pro app. Direct URLs, no PO token or JS challenge, AV1/VP9 up to 2160p incl. HDR.
    // Values mirror NewPipe Extractor v0.27.1 (ClientsConstants / InnertubeClientRequestInfo).
    val VISIONOS = ClientSpec(
        name = "VISIONOS",
        version = "1.04",
        id = 101,
        userAgent = "com.google.visionos.youtube/1.04(RealityDevice17,1; U; CPU visionOS 26_6_0 like Mac OS X; {gl})",
        extra = mapOf(
            "clientScreen" to "WATCH",
            "platform" to "MOBILE",
            "deviceMake" to "Apple",
            "deviceModel" to "RealityDevice17,1",
            "osName" to "visionOS",
            "osVersion" to "26.6.0.23O770",
        ),
        headers = mapOf("X-Goog-Api-Format-Version" to "2"),
    )

    // Old player client: googlevideo has answered 403 to its URLs since 2026-08-17. Kept for the
    // user agent of links it made and as a manual choice.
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
        ClientKind.VISIONOS -> VISIONOS
    }

    /** googlevideo links name the client that made them (`c=`); fetch them as that client. */
    fun mediaUserAgent(url: String): String = when (Regex("[?&]c=([A-Z_]+)").find(url)?.groupValues?.get(1)) {
        "ANDROID_VR" -> ANDROID_VR.userAgent
        else -> VISIONOS.userAgent("US")
    }
}
