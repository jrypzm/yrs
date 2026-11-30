import QtQuick
import QtQuick.Layouts

Item {
    id: palette
    property bool shown: false
    property var commands: []
    property int index: 0
    signal chosen(string action)
    signal dismissed()

    anchors.fill: parent
    visible: shown
    z: 40

    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: 0.58
        MouseArea { anchors.fill: parent; onClicked: palette.dismissed() }
    }

    Rectangle {
        width: 520
        height: header.height + list.height + footer.height + 24
        anchors.centerIn: parent
        radius: theme.radius > 0 ? theme.radius : 12
        color: "#15151a"
        border.width: 1
        border.color: theme.border

        Column {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 8

            Item {
                id: header
                width: parent.width
                height: 36
                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Command"
                    color: theme.dim
                    font.family: theme.mono
                    font.pixelSize: 10
                    font.letterSpacing: 1.4
                }
                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: "esc to close"
                    color: theme.dim
                    font.family: theme.mono
                    font.pixelSize: 10
                }
            }

            Column {
                id: list
                width: parent.width
                spacing: 2

                Repeater {
                    model: palette.commands

                    Rectangle {
                        id: row
                        width: list.width
                        height: 46
                        radius: 8
                        color: palette.index === index ? "#23232b"
                             : rowMouse.containsMouse ? "#1d1d24" : "transparent"

                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.label
                            color: palette.index === index ? theme.text : theme.muted
                            font.family: theme.sans
                            font.pixelSize: 13
                        }
                        Text {
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.detail
                            color: theme.dim
                            font.family: theme.mono
                            font.pixelSize: 10
                        }
                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: palette.index = index
                            onClicked: palette.chosen(modelData.action)
                        }
                    }
                }
            }

            Item {
                id: footer
                width: parent.width
                height: 24
                Text {
                    anchors.centerIn: parent
                    text: "↑ ↓ move    enter run    esc close"
                    color: theme.dim
                    font.family: theme.mono
                    font.pixelSize: 10
                }
            }
        }
    }
}
