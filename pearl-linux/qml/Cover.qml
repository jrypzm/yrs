import QtQuick
import Pearl

// The big cover. Two clicks on a side: two seconds that way.
Item {
    id: root
    property real radius: 12
    property int way: 1
    Rectangle { anchors.fill: parent; radius: root.radius; color: "#111113"; visible: b.status !== Image.Ready && a.status !== Image.Ready
        Text { anchors.centerIn: parent; text: app.name.charAt(0).toUpperCase(); font.family: "Inter Display"; font.weight: Font.Bold; font.pixelSize: Math.max(1, Math.round(root.width * 0.3)); color: "#2C2C2E" } }
    // two pictures take turns, so one song's cover melts into the next
    property bool turn: false
    property string shown
    readonly property int px: Math.round(width * Screen.devicePixelRatio)
    function show() {
        if (shown === app.path) return
        shown = app.path
        turn = !turn;
        (turn ? b : a).source = Qt.binding(() => Ink.cover(app.path, root.radius, Screen.devicePixelRatio))
        const old = turn ? a : b
        old.source = "" + old.source
    }
    Component.onCompleted: show()
    Connections { target: app; function onSongChanged() { root.show() } }
    Image { id: a; anchors.fill: parent; sourceSize: Qt.size(root.px, root.px); asynchronous: true; opacity: root.turn ? 0 : status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 260 } } }
    Image { id: b; anchors.fill: parent; sourceSize: Qt.size(root.px, root.px); asynchronous: true; opacity: root.turn && status === Image.Ready ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 260 } } }
    Rectangle {
        id: hint
        opacity: 0; visible: opacity > 0
        width: parent.width / 2; height: parent.height; x: root.way < 0 ? 0 : width
        radius: root.radius
        gradient: Gradient { orientation: Gradient.Horizontal
            GradientStop { position: 0; color: root.way < 0 ? "#AA000000" : "#00000000" }
            GradientStop { position: 1; color: root.way < 0 ? "#00000000" : "#AA000000" } }
        Text { anchors.centerIn: parent; text: root.way < 0 ? "−2 s" : "+2 s"; font: Ink.big; color: Ink.white }
        SequentialAnimation { id: fade; PropertyAction { target: hint; property: "opacity"; value: 1 } PauseAnimation { duration: 260 } NumberAnimation { target: hint; property: "opacity"; to: 0; duration: 420 } }
    }
    MouseArea {
        anchors.fill: parent
        onDoubleClicked: (e) => { root.way = e.x < width / 2 ? -1 : 1; app.jump(root.way * 2); fade.restart() }
    }
}
