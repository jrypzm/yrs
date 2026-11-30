import QtQuick

Rectangle {
    id: pill
    property string label: ""
    property bool selected: false
    property bool enabled: true
    signal clicked()

    implicitWidth: Math.max(40, pillText.implicitWidth + 22)
    implicitHeight: 30
    radius: 7
    color: selected ? theme.accent : (mouse.containsMouse ? "#1c1c22" : "transparent")
    border.width: selected ? 0 : 1
    border.color: theme.border
    opacity: enabled ? 1 : 0.38

    Text {
        id: pillText
        anchors.centerIn: parent
        text: pill.label
        color: pill.selected ? theme.accentForeground : theme.muted
        font.family: theme.mono
        font.pixelSize: 12
        font.weight: pill.selected ? 600 : 400
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: if (pill.enabled) pill.clicked()
    }
}
