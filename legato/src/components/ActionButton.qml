import QtQuick

Rectangle {
    id: button
    property string label: "Action"
    property string kind: "ghost" // primary | ghost | quiet
    property bool enabled: true
    signal clicked()

    implicitWidth: labelText.implicitWidth + (kind === "quiet" ? 16 : 34)
    implicitHeight: kind === "quiet" ? 30 : 38
    radius: 8
    color: kind === "primary"
           ? theme.accent
           : kind === "ghost"
             ? (mouse.containsMouse ? "#1d1d23" : "transparent")
             : (mouse.containsMouse ? "#18181e" : "transparent")
    border.width: kind === "primary" ? 0 : 1
    border.color: kind === "quiet" ? "transparent" : theme.border
    opacity: enabled ? 1 : 0.38

    Text {
        id: labelText
        anchors.centerIn: parent
        text: button.label
        color: button.kind === "primary" ? theme.accentForeground
             : button.kind === "quiet" ? theme.muted : theme.text
        font.family: theme.sans
        font.pixelSize: 12
        font.weight: 600
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: if (button.enabled) button.clicked()
    }
}
