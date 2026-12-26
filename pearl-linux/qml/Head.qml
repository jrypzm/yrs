import QtQuick
import Pearl

// The top of a page. The empty part moves the window.
Item {
    id: root
    property alias title: caps.text
    property bool buttons: true
    default property alias extra: right.data
    height: 64
    property bool typing: false
    property real inset: 28

    MouseArea {
        anchors.fill: parent
        onPressed: app.moveWindow(root.Window.window)
        onDoubleClicked: win.zoom()
    }
    Text {
        id: caps
        visible: !root.typing
        anchors { left: parent.left; leftMargin: root.inset; right: right.left; rightMargin: 24; verticalCenter: parent.verticalCenter }
        font: Ink.caps; color: Ink.mute; elide: Text.ElideRight; textFormat: Text.PlainText
        renderType: Text.NativeRendering
    }
    Row {
        id: right
        anchors { right: frame.left; verticalCenter: parent.verticalCenter }
        spacing: 28
    }
    Row {
        id: frame
        anchors { right: parent.right; rightMargin: root.buttons ? 40 : 28; verticalCenter: parent.verticalCenter }
        leftPadding: root.buttons ? 32 : 0
        spacing: 22
        visible: true
        Word { visible: root.buttons; glyph: "min"; glyphWidth: 11; glyphHeight: 11; color: Ink.mute; tip: "Minimise"; reach: 10; onPressed: win.showMinimized() }
        Word { visible: root.buttons; glyph: "max"; glyphWidth: 11; glyphHeight: 11; color: Ink.mute; tip: "Maximise"; reach: 10; onPressed: win.zoom() }
        Word { visible: root.buttons; glyph: "close"; glyphWidth: 11; glyphHeight: 11; color: Ink.mute; tip: "Close"; reach: 10; onPressed: win.close() }
    }
}
