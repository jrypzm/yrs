import QtQuick
import Pearl

// Every song. The header leaves on the way down and comes back on the way up.
Item {
    id: root
    property alias typing: head.typing
    property bool buttons: true
    signal more()
    signal details(string path)
    signal leave()                      // the keyboard goes back to the player
    property int mark: 0                // the result that Enter plays
    function search(first) {
        head.typing = true
        field.forceActiveFocus()
        if (first) { field.text = first; field.cursorPosition = field.length }
        else field.selectAll()
    }
    function endSearch() { field.text = ""; head.typing = false; root.leave(); showPlaying() }
    function choose(row) { app.play(row); root.leave() }
    function step(by) { root.mark = Math.max(0, Math.min(list.count - 1, root.mark + by)); list.reveal(root.mark) }
    Connections { target: app; function onSortChanged() { list.toTop() } }
    readonly property bool loved: app.songs.lovedOnly
    onLovedChanged: list.toTop()
    function showPlaying() { const r = app.rowOf(app.path); if (r * 64 + 128 < list.height) list.toTop(); else { list.positionViewAtIndex(r, ListView.Center); list.shift = 0 } }

    Tucked {
        id: list
        anchors.fill: parent
        model: app.songs
        delegate: SongRow {
            required property int index
            required property var model
            readonly property bool now: app.path === model.path
            width: ListView.view.width
            path: model.path; name: model.name; who: model.who; album: model.album
            lit: head.typing && field.activeFocus && field.text !== "" && root.mark === index
            onClicked: now ? app.toggle() : root.choose(index)
            onMenu: root.details(model.path)
            Word { visible: parent.parent.hovered; glyph: "heart"; glyphWidth: 16.3; glyphHeight: 15.5; filled: model.loved; tip: model.loved ? "Remove from Loved" : "Love"; reach: 9; onPressed: app.love(model.path); anchors.verticalCenter: parent.verticalCenter }
            Word { visible: parent.parent.hovered && !now; glyph: model.picked ? "check" : "plus"; glyphWidth: 14; glyphHeight: 14; color: model.picked ? app.accent : Ink.white; tip: model.picked ? "Take out of Up next" : "Add to Up next"; reach: 9; onPressed: model.picked ? app.unpick(model.path) : app.pick(model.path); anchors.verticalCenter: parent.verticalCenter }
            Text { text: model.length; font: Ink.time; color: now ? app.accent : Ink.dim; renderType: Text.NativeRendering }
        }
        head: Head {
            id: head
            width: list.width
            buttons: root.buttons
            title: app.songs.lovedOnly ? "Loved" : app.scanning && app.total === 0 ? "Looking for music" : app.total === 1 ? "1 song" : app.total.toLocaleString(Qt.locale("en_US"), "f", 0) + " songs"
            Word { text: !head.typing ? "Search" : field.text ? "Clear" : "Close"; color: head.typing ? Ink.mute : Ink.white
                onPressed: { if (!head.typing) root.search(""); else if (field.text) { field.text = ""; field.forceActiveFocus() } else root.endSearch() } }
            Word { glyph: "more"; glyphHeight: 17; tip: "More"; onPressed: root.more(); anchors.verticalCenter: parent.verticalCenter }
        }
    }
    TextInput {
        id: field
        parent: head
        visible: head.typing
        anchors { left: parent.left; leftMargin: 28; right: parent.right; rightMargin: root.buttons ? 270 : 130; verticalCenter: parent.verticalCenter }
        font.family: "Inter Display"; font.weight: Font.Bold; font.pixelSize: 24; font.letterSpacing: -0.6
        color: Ink.white; selectionColor: Ink.faint; clip: true
        cursorDelegate: Rectangle { width: 2; color: app.accent; visible: field.activeFocus }
        onTextChanged: { app.songs.filter = text; root.mark = 0; list.toTop() }
        onAccepted: if (text && list.count) root.choose(root.mark)
        Keys.onEscapePressed: root.endSearch()
        Keys.onDownPressed: root.step(1)
        Keys.onUpPressed: root.step(-1)
        Text { visible: !field.text; text: "Search"; font: field.font; color: Ink.faint }
    }
    Column {
        visible: list.count === 0 && !(app.scanning && app.total === 0)
        x: 28; y: 100; spacing: 10; width: Math.min(360, parent.width - 56)
        Text { text: field.text ? "Nothing found" : app.songs.lovedOnly ? "Nothing loved yet" : "No music yet"; font: Ink.big; color: Ink.white }
        Text { width: parent.width; wrapMode: Text.Wrap; lineHeight: 1.25; font: Ink.body; color: Ink.mute; text: field.text ? "No song, artist or album matches “" + field.text + "”." : app.songs.lovedOnly ? "Press the heart in the player and the song lands here." : "Drop a folder of music on this window, or choose one." }
        Word { visible: !field.text && !app.songs.lovedOnly; text: "Choose a folder"; color: app.accent; onPressed: win.chooseFolder() }
    }
}
