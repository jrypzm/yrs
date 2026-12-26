import QtQuick
import Pearl

// Every song with a plus. Type to narrow it down, click to add, click again to take it out.
Item {
    id: root
    property bool buttons: true
    signal close()
    onVisibleChanged: if (visible) { field.text = ""; field.forceActiveFocus(); list.toTop() }

    Tucked {
        id: list
        anchors.fill: parent
        model: app.adds
        delegate: SongRow {
            required property var model
            readonly property bool now: app.path === model.path
            width: ListView.view.width
            path: model.path; name: model.name; who: model.who; album: model.album
            onClicked: if (!now) model.picked ? app.unpick(model.path) : app.pick(model.path)
            Text { visible: now; text: "Playing"; font: Ink.time; color: app.accent; renderType: Text.NativeRendering }
            Glyph { visible: !now; shape: model.picked ? "check" : "plus"; width: 14; height: 14; color: model.picked ? app.accent : Ink.mute; anchors.verticalCenter: parent.verticalCenter }
        }
        head: Head {
            id: head
            width: list.width
            typing: true
            buttons: root.buttons
            Word { text: "Done"; color: app.accent; onPressed: root.close() }
        }
    }
    Word { id: back; parent: head; glyph: "back"; glyphWidth: 10.3; x: 28; anchors.verticalCenter: parent ? parent.verticalCenter : undefined; tip: "Back to Up next"; onPressed: root.close() }
    TextInput {
        id: field
        parent: head
        anchors { left: parent.left; leftMargin: 62; right: parent.right; rightMargin: root.buttons ? 220 : 100; verticalCenter: parent.verticalCenter }
        font.family: "Inter Display"; font.weight: Font.Bold; font.pixelSize: 24; font.letterSpacing: -0.6
        color: Ink.white; selectionColor: Ink.faint; clip: true
        cursorDelegate: Rectangle { width: 2; color: app.accent; visible: field.activeFocus }
        onTextChanged: { app.adds.filter = text; list.toTop() }
        Keys.onEscapePressed: text ? text = "" : root.close()
        Text { visible: !field.text; text: "Search and add"; font: field.font; color: Ink.faint }
    }
    Text { visible: list.count === 0; x: 28; y: 92; text: "Nothing found."; font: Ink.body; color: Ink.mute }
}
