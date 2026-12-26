import QtQuick
import Pearl

// The whole screen: the cover and the song, nothing else.
Item {
    id: root
    signal close()
    readonly property real unit: Math.min(width / 1600, height / 1000)
    Rectangle { anchors.fill: parent; color: "black" }
    Cover { id: cover; radius: 14 * root.unit; width: 660 * root.unit; height: width; x: (root.width - 1340 * root.unit) / 2; anchors.verticalCenter: parent.verticalCenter }
    Item {
        anchors { left: cover.right; leftMargin: 90 * root.unit; top: cover.top; bottom: cover.bottom } width: 590 * root.unit
        Text { width: parent.width; text: app.album; font.family: "Inter"; font.weight: Font.Medium; font.pixelSize: Math.round(Math.max(12, 14 * root.unit)); font.letterSpacing: 1.8; font.capitalization: Font.AllUppercase; color: Ink.mute; elide: Text.ElideRight; textFormat: Text.PlainText }
        Column {
            anchors { verticalCenter: parent.verticalCenter; verticalCenterOffset: -60 * root.unit } width: parent.width; spacing: 10 * root.unit
            Text { width: parent.width; text: app.name; font.family: "Inter Display"; font.weight: Font.Bold; font.pixelSize: Math.round(92 * root.unit); minimumPixelSize: Math.round(34 * root.unit); fontSizeMode: Text.Fit; height: Math.min(implicitHeight, 230 * root.unit); font.letterSpacing: -2.4 * root.unit; lineHeight: 0.92; wrapMode: Text.Wrap; maximumLineCount: 3; elide: Text.ElideRight; color: Ink.white; textFormat: Text.PlainText }
            Text { width: parent.width; text: app.who; font.family: "Inter"; font.pixelSize: Math.round(30 * root.unit); color: Ink.mute; elide: Text.ElideRight; textFormat: Text.PlainText }
        }
        PauseButton { id: pause; size: 56 * root.unit; transformOrigin: Item.Left; anchors { left: parent.left; leftMargin: app.playing ? -0.28 * size : 0; bottom: line.top; bottomMargin: 44 * root.unit } }
        Word { glyph: "heart"; glyphWidth: 26 * root.unit; glyphHeight: 24.6 * root.unit; filled: app.loved; tip: app.loved ? "Remove from Loved" : "Love"; anchors { right: parent.right; verticalCenter: pause.verticalCenter } onPressed: app.love(app.path) }
        Timeline { id: line; width: parent.width; line: 3; font: Qt.font({ family: "Inter", weight: Font.Medium, pixelSize: Math.round(Math.max(13, 17 * root.unit)) }); anchors.bottom: parent.bottom }
    }
    Text { anchors { bottom: parent.bottom; bottomMargin: 50 * root.unit; horizontalCenter: parent.horizontalCenter } text: app.quality; font: Ink.caps; color: Ink.mute }
    // the way out shows itself when the mouse moves
    MouseArea { anchors.fill: parent; z: -1; hoverEnabled: true; onPositionChanged: rest.restart(); cursorShape: rest.running ? Qt.ArrowCursor : Qt.BlankCursor }
    Timer { id: rest; interval: 2200 }
    HoverHandler { onPointChanged: rest.restart() }
    Word { glyph: "close"; glyphWidth: 14; glyphHeight: 14; color: Ink.mute; tip: "Leave full screen"; anchors { top: parent.top; right: parent.right; margins: 36 } opacity: rest.running ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 200 } } onPressed: root.close() }
}
