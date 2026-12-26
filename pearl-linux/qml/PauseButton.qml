import QtQuick
import Pearl

Item {
    id: root
    property real size: 36
    // as wide as the triangle, so the right edge stands still while it changes
    width: size * 0.78; height: size
    Accessible.role: Accessible.Button
    Accessible.name: app.playing ? "Pause" : "Play"
    Accessible.onPressAction: app.toggle()
    Glyph {
        anchors.fill: parent
        shape: "play"
        lean: app.playing ? 0 : 1
        Behavior on lean { NumberAnimation { duration: 240; easing.type: Easing.InOutCubic } }
    }
    MouseArea { id: area; anchors.fill: parent; anchors.margins: -14; cursorShape: Qt.PointingHandCursor; onClicked: app.toggle() }
    scale: area.pressed ? 0.92 : 1
    transformOrigin: Item.Right
    Behavior on scale { NumberAnimation { duration: 120 } }
}
