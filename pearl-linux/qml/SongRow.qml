import QtQuick
import Pearl

// Cover, song over artist, album when there is room, and what belongs at the end.
Item {
    id: root
    property string path
    property string name
    property string who
    property string album
    property bool roomy: width > 640
    property bool lit
    readonly property bool hovered: area.containsMouse || hover.hovered
    default property alias end: right.data
    signal clicked()
    signal menu()
    height: 64

    HoverHandler { id: hover }
    Rectangle {
        anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
        radius: 10
        color: root.hovered || root.lit ? Ink.hover : "transparent"
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: (e) => e.button === Qt.RightButton ? root.menu() : root.clicked()
    }
    Accessible.role: Accessible.ListItem
    Accessible.name: root.name + ", " + root.who
    Accessible.onPressAction: root.clicked()

    Rectangle { id: tile; x: 28; width: 46; height: 46; radius: 7; color: "#111113"; anchors.verticalCenter: parent.verticalCenter; visible: art.status !== Image.Ready
        Text { anchors.centerIn: parent; text: root.name.charAt(0).toUpperCase(); font: Ink.act; color: Ink.faint } }
    Image {
        id: art
        readonly property real dpr: Screen.devicePixelRatio
        x: Ink.snap(28, dpr); y: Ink.snap(9, dpr); width: Ink.snap(46, dpr); height: width
        readonly property int px: Math.round(46 * dpr)
        sourceSize: Qt.size(px, px)
        source: Ink.cover(root.path, 7, Screen.devicePixelRatio)
        asynchronous: true
    }
    Column {
        x: 90; spacing: 3
        width: (root.roomy ? Math.min(460, root.width * 0.52) : root.width - 90 - right.width - 58)
        anchors.verticalCenter: parent.verticalCenter
        Text { width: parent.width; text: root.name; font: Ink.title; color: Ink.white; elide: Text.ElideRight; textFormat: Text.PlainText; renderType: Text.NativeRendering }
        Text { width: parent.width; text: root.who; font: Ink.sub; color: Ink.mute; elide: Text.ElideRight; textFormat: Text.PlainText; renderType: Text.NativeRendering }
    }
    Text {
        visible: root.roomy
        x: 90 + Math.min(460, root.width * 0.52) + 24
        width: root.width - x - right.width - 64
        anchors.verticalCenter: parent.verticalCenter
        text: root.album; font: Ink.sub; color: Ink.dim; elide: Text.ElideRight; textFormat: Text.PlainText; renderType: Text.NativeRendering
    }
    Row {
        id: right
        anchors { right: parent.right; rightMargin: 40; verticalCenter: parent.verticalCenter }
        spacing: 26
    }
}
