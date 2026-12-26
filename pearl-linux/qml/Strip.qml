import QtQuick
import Pearl

// The song in one line, for a narrow or a tiny window.
Item {
    id: root
    property bool alone: false
    signal open()
    height: 86
    Rectangle { anchors.fill: parent; color: "black"; radius: win.round }
    MouseArea { anchors.fill: parent; onPressed: if (root.alone) app.moveWindow(root.Window.window); onClicked: if (!root.alone) root.open(); onDoubleClicked: if (root.alone) win.mini() }
    Rectangle { visible: art.status !== Image.Ready; anchors.fill: art; radius: 8; color: "#111113" }
    Image {
        id: art
        readonly property real dpr: Screen.devicePixelRatio
        x: Ink.snap(root.alone ? 20 : 14, dpr); y: Ink.snap((parent.height - 56) / 2, dpr); width: Ink.snap(56, dpr); height: width
        readonly property int px: Math.round(56 * dpr)
        sourceSize: Qt.size(px, px); source: Ink.cover(app.path, 8, Screen.devicePixelRatio); asynchronous: true
    }
    Column {
        anchors { left: art.right; leftMargin: 16; right: pause.left; rightMargin: 24; verticalCenter: parent.verticalCenter } spacing: 3
        Text { width: parent.width; text: app.name || "Nothing playing"; font: Ink.title; color: Ink.white; elide: Text.ElideRight; textFormat: Text.PlainText; renderType: Text.NativeRendering }
        Text { width: parent.width; text: app.who; font: Ink.sub; color: Ink.mute; elide: Text.ElideRight; textFormat: Text.PlainText; renderType: Text.NativeRendering }
    }
    PauseButton { id: pause; size: 24; anchors { right: parent.right; rightMargin: 28; verticalCenter: parent.verticalCenter } }
    Rectangle {
        y: root.alone ? parent.height - height : 0
        x: root.alone ? win.round : 0; width: parent.width - 2 * x; height: 2; color: Ink.faint
        Rectangle { height: parent.height; width: app.duration ? parent.width * app.position / app.duration : 0; color: app.accent; antialiasing: true }
    }
}
