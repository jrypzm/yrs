pragma Singleton
import QtQuick

// The same few colours and letters as on the phone.
QtObject {
    readonly property color white: "#FFFFFF"
    readonly property color mute: "#8E8E93"
    readonly property color dim: "#6A6A6E"
    readonly property color faint: "#48484A"
    readonly property color hover: "#0F0F11"
    readonly property color edge: "#1F1F22"
    readonly property color hair: "#161618"

    readonly property font big: Qt.font({ family: "Inter Display", weight: Font.Bold, pixelSize: 30, letterSpacing: -0.84 })
    readonly property font title: Qt.font({ family: "Inter", weight: Font.Medium, pixelSize: 16, letterSpacing: -0.16 })
    readonly property font sub: Qt.font({ family: "Inter", weight: Font.Normal, pixelSize: 14 })
    readonly property font artist: Qt.font({ family: "Inter", weight: Font.Normal, pixelSize: 17 })
    readonly property font act: Qt.font({ family: "Inter", weight: Font.DemiBold, pixelSize: 15, letterSpacing: -0.15 })
    readonly property font time: Qt.font({ family: "Inter", weight: Font.Medium, pixelSize: 13 })
    readonly property font caps: Qt.font({ family: "Inter", weight: Font.Medium, pixelSize: 11, letterSpacing: 1.5, capitalization: Font.AllUppercase })
    readonly property font body: Qt.font({ family: "Inter", weight: Font.Normal, pixelSize: 15 })

    /** To a whole pixel of the screen, so pictures are shown dot for dot. */
    function snap(v, dpr) { return Math.round(v * dpr) / dpr }
    function cover(path, radius, dpr) { return path ? "image://cover/" + (radius * dpr) + "/" + encodeURIComponent(path) : "" }
}
