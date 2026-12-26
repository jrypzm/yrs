import QtQuick
import Pearl

// The player: cover, song, pause, line, three words and a heart.
Item {
    id: root
    property bool page: false          // a page of its own in a narrow window
    property string pane: "songs"
    signal next()
    signal close()
    readonly property real side: page ? 24 : 48
    readonly property real dpr: Screen.devicePixelRatio
    readonly property real art: Ink.snap(Math.max(120, Math.min(width - side * 2, height - 84 - 336)), dpr)
    readonly property real gap: Math.round(Math.max(20, Math.min(40, (height - 84 - art - 290) * 0.6)))

    Head {
        width: parent.width; title: app.album; buttons: root.page; inset: body.x
        Word { visible: root.page; glyph: "down"; glyphHeight: 10.3; tip: "Back to the songs"; onPressed: root.close() }
    }
    Item {
        id: body
        x: Ink.snap(root.page ? (parent.width - root.art) / 2 : root.side, root.dpr)
        y: Ink.snap(root.page ? 84 + Math.max(0, (root.height - 84 - root.art - 336) * 0.4) : 84, root.dpr)
        width: root.art
        height: parent.height - y

        Cover { id: cover; width: root.art; height: root.art }
        Item {
            id: words
            y: root.art + root.gap; width: parent.width; height: name.height + who.height + 4
            Text { id: name; width: parent.width - 60; text: app.name || "Nothing playing"; font: Ink.big; color: Ink.white; elide: Text.ElideRight; maximumLineCount: 2; wrapMode: Text.Wrap; lineHeight: 0.95; textFormat: Text.PlainText; renderType: Text.NativeRendering }
            Text { id: who; anchors.top: name.bottom; anchors.topMargin: 4; width: parent.width - 60; text: app.who; font: Ink.artist; color: Ink.mute; elide: Text.ElideRight; textFormat: Text.PlainText; renderType: Text.NativeRendering }
            PauseButton { anchors { right: parent.right; verticalCenter: parent.verticalCenter } size: 36 }
        }
        Timeline { id: line; anchors.top: words.bottom; anchors.topMargin: root.gap - 8; width: parent.width }
        Item {
            id: row
            anchors.top: line.bottom; anchors.topMargin: Math.round(root.gap * 0.8); width: parent.width; height: 20
            Word { id: nextWord; text: "Up next"; color: root.pane !== "songs" ? Ink.white : Ink.mute; onPressed: root.next() }
            Word { anchors.left: nextWord.right; anchors.leftMargin: 30; text: app.mode === 2 ? "Repeat one" : "Repeat"; color: app.mode === 0 ? Ink.mute : app.accent; tip: text + (app.mode ? ", on" : ", off"); onPressed: app.nextMode() }
            Word { anchors.right: parent.right; glyph: "heart"; glyphHeight: 16.3; filled: app.loved; tip: app.loved ? "Remove from Loved" : "Love"; onPressed: app.love(app.path) }
        }
        Text { anchors { top: row.bottom; topMargin: root.gap; horizontalCenter: parent.horizontalCenter } text: app.quality; font.family: "Inter"; font.weight: Font.Medium; font.pixelSize: 11; font.letterSpacing: 1.35; font.capitalization: Font.AllUppercase; color: Ink.mute; visible: y + height < body.height - 12; renderType: Text.NativeRendering }
    }
}
