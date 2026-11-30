import QtQuick
import QtQuick.Layouts

Item {
    id: overlay
    property bool shown: false
    signal dismissed()

    anchors.fill: parent
    visible: shown
    z: 30

    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: 0.64
        MouseArea { anchors.fill: parent; onClicked: overlay.dismissed() }
    }

    Rectangle {
        width: 660
        height: content.implicitHeight + 60
        anchors.centerIn: parent
        radius: theme.radius > 0 ? theme.radius : 12
        color: "#15151a"
        border.width: 1
        border.color: theme.border

        ColumnLayout {
            id: content
            anchors.fill: parent
            anchors.margins: 26
            spacing: 18

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "How legato works"
                    color: theme.text
                    font.family: theme.sans
                    font.pixelSize: 18
                    font.weight: 600
                }
                Item { Layout.fillWidth: true }
                ActionButton {
                    label: "Close"
                    kind: "quiet"
                    onClicked: overlay.dismissed()
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 28

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 9
                    Text { text: "TYPING"; color: theme.dim; font.family: theme.mono; font.pixelSize: 10; font.letterSpacing: 1.4 }
                    Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; text: "Type the shown words. Space advances. Backspace corrects. The timer starts on your first key."; color: theme.muted; font.family: theme.sans; font.pixelSize: 12; lineHeight: 1.25 }
                    Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; text: "Accuracy opens the next gate. Anything under 97% means slow down, not push harder."; color: theme.muted; font.family: theme.sans; font.pixelSize: 12; lineHeight: 1.25 }
                    Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; text: "Opening this menu or the command palette pauses the run, and a paused run cannot set a personal best."; color: theme.muted; font.family: theme.sans; font.pixelSize: 12; lineHeight: 1.25 }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 9
                    Text { text: "KEYS"; color: theme.dim; font.family: theme.mono; font.pixelSize: 10; font.letterSpacing: 1.4 }
                    Repeater {
                        model: [
                            ["tab", "restart this test"],
                            ["esc", "command palette"],
                            ["f1", "this help"],
                            ["ctrl + q", "quit"],
                            ["enter", "next after results"]
                        ]
                        RowLayout {
                            Layout.fillWidth: true
                            Text { text: modelData[0]; color: theme.accent; font.family: theme.mono; font.pixelSize: 11; Layout.preferredWidth: 76 }
                            Text { text: modelData[1]; color: theme.muted; font.family: theme.sans; font.pixelSize: 12; Layout.fillWidth: true }
                        }
                    }
                }
            }

            Rectangle { Layout.fillWidth: true; height: 1; color: theme.border }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8
                Text { text: "THE NUMBERS"; color: theme.dim; font.family: theme.mono; font.pixelSize: 10; font.letterSpacing: 1.4 }
                Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; text: "WPM counts correct characters, including spaces, divided by five per minute. Raw WPM counts every printable keystroke. Consistency measures how steady each second was. The coach reads all three plus your per-key speed."; color: theme.muted; font.family: theme.sans; font.pixelSize: 12; lineHeight: 1.3 }
                Text { Layout.fillWidth: true; wrapMode: Text.WordWrap; text: "150 WPM is roughly the top 0.1% of typists. legato will not promise it, but it will keep the next useful step in front of you every day."; color: theme.accent; font.family: theme.sans; font.pixelSize: 12; lineHeight: 1.3 }
            }
        }
    }
}
