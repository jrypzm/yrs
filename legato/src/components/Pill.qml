import QtQuick

// A small selectable chip for modes and toggles. Mono, quiet, with one accent
// state. Clicking emits activated(); the parent decides what it means.
Item {
    id: pill
    property string text: ""
    property bool selected: false
    property bool subtle: false
    signal activated()

    implicitWidth: label.implicitWidth + 24
    implicitHeight: 30

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: pill.selected ? theme.accent
                              : (mouse.containsMouse ? theme.panelHi : "transparent")
        border.width: 1
        border.color: pill.selected ? theme.accent
                                    : (mouse.containsMouse ? theme.border : theme.borderSoft)
        Behavior on color { ColorAnimation { duration: 110 } }
        Behavior on border.color { ColorAnimation { duration: 110 } }
    }

    Text {
        id: label
        anchors.centerIn: parent
        text: pill.text
        color: pill.selected ? theme.accentForeground
                             : (pill.subtle ? theme.dim : theme.muted)
        font.family: theme.mono
        font.pixelSize: 12
        font.weight: pill.selected ? Font.DemiBold : Font.Medium
        renderType: Text.NativeRendering
        Behavior on color { ColorAnimation { duration: 110 } }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: pill.activated()
    }
}
