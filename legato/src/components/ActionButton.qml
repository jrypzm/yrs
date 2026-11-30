import QtQuick

// The one button style, in three weights. `primary` carries the accent, `ghost`
// is an outline, `quiet` is text only. An optional keyhint sits on the right.
Item {
    id: button
    property string label: ""
    property string kind: "ghost"      // primary | ghost | quiet
    property string keyhint: ""
    property bool enabledState: true
    signal clicked()

    implicitWidth: row.implicitWidth + (kind === "quiet" ? 12 : 34)
    implicitHeight: kind === "quiet" ? 28 : 40
    opacity: enabledState ? 1.0 : 0.4

    Rectangle {
        anchors.fill: parent
        radius: theme.radius > 0 ? Math.min(theme.radius, 12) : 10
        visible: button.kind !== "quiet"
        color: {
            if (button.kind === "primary")
                return mouse.containsMouse && button.enabledState
                       ? Qt.lighter(theme.accent, 1.08) : theme.accent
            return mouse.containsMouse && button.enabledState ? theme.panelHi : "transparent"
        }
        border.width: button.kind === "primary" ? 0 : 1
        border.color: mouse.containsMouse && button.enabledState ? theme.border : theme.borderSoft
        Behavior on color { ColorAnimation { duration: 110 } }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 9
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: button.label
            color: button.kind === "primary" ? theme.accentForeground
                   : (mouse.containsMouse && button.enabledState ? theme.text : theme.muted)
            font.family: theme.sans
            font.pixelSize: 13
            font.weight: button.kind === "primary" ? Font.DemiBold : Font.Medium
            renderType: Text.NativeRendering
            Behavior on color { ColorAnimation { duration: 110 } }
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            visible: button.keyhint.length > 0
            width: hint.implicitWidth + 12
            height: 18
            radius: 5
            color: button.kind === "primary" ? Qt.rgba(0, 0, 0, 0.16) : theme.track
            border.width: button.kind === "primary" ? 0 : 1
            border.color: theme.borderSoft
            Text {
                id: hint
                anchors.centerIn: parent
                text: button.keyhint
                color: button.kind === "primary" ? theme.accentForeground : theme.dim
                font.family: theme.mono
                font.pixelSize: 10
                renderType: Text.NativeRendering
            }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: button.enabledState
        cursorShape: Qt.PointingHandCursor
        onClicked: button.clicked()
    }
}
