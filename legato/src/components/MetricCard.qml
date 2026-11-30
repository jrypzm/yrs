import QtQuick
import QtQuick.Layouts

Rectangle {
    id: card
    property string label: ""
    property string value: ""
    property string sub: ""
    property color valueColor: theme.text
    property bool compact: false

    implicitHeight: compact ? 74 : 96
    radius: theme.radius > 0 ? theme.radius : 10
    color: theme.panel
    border.width: 1
    border.color: theme.border

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: card.compact ? 10 : 13
        anchors.bottomMargin: card.compact ? 10 : 13
        spacing: card.compact ? 2 : 4

        Text {
            text: card.label.toUpperCase()
            color: theme.dim
            font.family: theme.mono
            font.pixelSize: 10
            font.letterSpacing: 1.2
        }
        Text {
            text: card.value
            color: card.valueColor
            font.family: theme.mono
            font.pixelSize: card.compact ? 20 : 26
            font.weight: 600
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
        Text {
            text: card.sub
            color: theme.muted
            font.family: theme.sans
            font.pixelSize: 11
            elide: Text.ElideRight
            Layout.fillWidth: true
            visible: card.sub.length > 0
        }
    }
}
