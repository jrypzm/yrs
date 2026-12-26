import QtQuick
import Pearl

// The whole screen: the cover and the song, nothing else.
Item {
    id: root
    readonly property real unit: Math.min(width / 1600, height / 1000)
    Rectangle { anchors.fill: parent; color: "black" }
    Cover { id: cover; radius: 14 * root.unit; width: Ink.snap(660 * root.unit, Screen.devicePixelRatio); height: width; x: Ink.snap((root.width - 1340 * root.unit) / 2, Screen.devicePixelRatio); y: Ink.snap((root.height - height) / 2, Screen.devicePixelRatio) }
    Item {
        anchors { left: cover.right; leftMargin: 90 * root.unit; top: cover.top; bottom: cover.bottom } width: 590 * root.unit
        Text { width: parent.width; text: app.album; font.family: "Inter"; font.weight: Font.Medium; font.pixelSize: Math.round(Math.max(12, 14 * root.unit)); font.letterSpacing: 1.8; font.capitalization: Font.AllUppercase; color: Ink.mute; elide: Text.ElideRight; textFormat: Text.PlainText }
        Column {
            anchors { verticalCenter: parent.verticalCenter; verticalCenterOffset: -60 * root.unit } width: parent.width; spacing: 10 * root.unit
            Text { width: parent.width; text: app.name; font.family: "Inter Display"; font.weight: Font.Bold; font.pixelSize: Math.round(92 * root.unit); minimumPixelSize: Math.round(34 * root.unit); fontSizeMode: Text.Fit; height: Math.min(implicitHeight, 230 * root.unit); font.letterSpacing: -2.4 * root.unit; lineHeight: 0.92; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight; color: Ink.white; textFormat: Text.PlainText }
            Text { width: parent.width; text: app.who; font.family: "Inter"; font.pixelSize: Math.round(30 * root.unit); color: Ink.mute; elide: Text.ElideRight; textFormat: Text.PlainText }
        }
        PauseButton { id: pause; size: 56 * root.unit; fromLeft: true; anchors { left: parent.left; bottom: line.top; bottomMargin: 44 * root.unit } }
        Word { glyph: "heart"; glyphWidth: 26 * root.unit; glyphHeight: 24.6 * root.unit; filled: app.loved; tip: app.loved ? "Remove from Loved" : "Love"; anchors { right: parent.right; verticalCenter: pause.verticalCenter } onPressed: app.love(app.path) }
        Timeline { id: line; width: parent.width; line: 3; font: Qt.font({ family: "Inter", weight: Font.Medium, pixelSize: Math.round(Math.max(13, 17 * root.unit)) }); anchors.bottom: parent.bottom }
    }
    Text { anchors { bottom: parent.bottom; bottomMargin: 50 * root.unit; horizontalCenter: parent.horizontalCenter } text: app.quality; font: Ink.caps; color: Ink.mute }
    // no mouse here: no pointer, nothing to click. Space, the arrows and L do it all, and Esc leaves
    MouseArea { anchors.fill: parent; z: 100; hoverEnabled: true; acceptedButtons: Qt.AllButtons; preventStealing: true; cursorShape: Qt.BlankCursor; onWheel: {} }
}
