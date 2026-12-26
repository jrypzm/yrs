import QtQuick
import Pearl

// The song that plays, then the ones you picked.
Item {
    id: root
    property bool buttons: true
    property bool page: false
    signal add()
    signal close()
    signal details(string path)

    Tucked {
        id: list
        anchors { fill: parent; bottomMargin: foot.visible ? foot.height : 0 }
        model: app.upNext
        reuseItems: false
        interactive: held < 0
        property int held: -1
        move: Transition { NumberAnimation { property: "y"; duration: 260; easing.type: Easing.OutCubic } }
        moveDisplaced: Transition { NumberAnimation { property: "y"; duration: 200; easing.type: Easing.OutCubic } }
        removeDisplaced: moveDisplaced
        addDisplaced: moveDisplaced
        add: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 200 } }
        remove: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 140 } }
        delegate: Item {
            id: place
            required property int index
            required property var model
            readonly property bool now: index === 0
            width: ListView.view.width; height: 64
            z: grip.pressed ? 2 : 1
            SongRow {
                id: row
                width: parent.width
                y: grip.pressed ? grip.lift : 0
                lit: grip.pressed
                path: place.model.path ?? ""; name: place.model.name ?? ""; who: place.model.who ?? ""; album: place.model.album ?? ""
                onClicked: place.now ? app.toggle() : app.playPick(place.index)
                onMenu: root.details(path)
                Word { visible: row.hovered && !place.now && list.held < 0; glyph: "close"; glyphWidth: 11; glyphHeight: 11; color: Ink.mute; tip: "Take out"; reach: 9; onPressed: app.unpick(place.model.path); anchors.verticalCenter: parent.verticalCenter }
                Text { visible: place.now; text: "Playing"; font: Ink.time; color: app.accent; renderType: Text.NativeRendering }
                Glyph { visible: !place.now; shape: "grip"; width: 12.6; height: 6; color: grip.containsMouse || grip.pressed ? Ink.white : Ink.dim; anchors.verticalCenter: parent.verticalCenter }
            }
            MouseArea {
                id: grip
                enabled: !place.now
                anchors { right: parent.right; rightMargin: 24 } width: 42; height: 64
                hoverEnabled: true
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                preventStealing: true
                property real from: 0
                property real lift: 0
                onPressed: (e) => { from = e.y; lift = 0; list.held = place.index }
                onPositionChanged: (e) => {
                    if (!pressed) return
                    const y = mapToItem(list.contentItem, 0, e.y).y
                    const to = Math.max(1, Math.min(list.count - 1, Math.floor(y / 64)))
                    if (to !== place.index) app.movePick(place.index, to)
                    lift = y - from - place.index * 64 - 0
                }
                onReleased: { lift = 0; list.held = -1 }
                onCanceled: { lift = 0; list.held = -1 }
            }
        }
        head: Head {
            width: list.width
            buttons: root.buttons
            title: app.mode === 2 ? "Repeating " + app.name : "Up next"
            Word { text: "Add"; onPressed: root.add() }
            Word { text: "Done"; color: Ink.mute; onPressed: root.close() }
        }
        footer: Column {
            visible: app.upNext.count <= 1
            height: visible ? implicitHeight : 0
            leftPadding: 28; topPadding: 16; spacing: 12
            Text { text: app.loops ? "Only this song goes round." : "Pick the songs that play after this one."; font: Ink.body; color: Ink.mute; renderType: Text.NativeRendering }
            Word { text: "Add songs"; color: app.accent; onPressed: root.add() }
        }
    }
    Item {
        id: foot
        visible: app.loops || app.upNext.count > 1
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 72
        Word { x: 28; anchors.verticalCenter: parent.verticalCenter; text: "Repeat this list"; color: app.loops ? app.accent : Ink.mute; tip: text + (app.loops ? ", on" : ", off"); onPressed: app.loopUpNext(!app.loops) }
        Word { anchors { right: parent.right; rightMargin: 40; verticalCenter: parent.verticalCenter } text: "Clear"; color: Ink.mute; onPressed: app.clearUpNext() }
    }
}
