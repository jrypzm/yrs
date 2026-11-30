import QtQuick
import QtQuick.Layouts

// F1 help: the keymap and what every number means, so nothing is a mystery.
Item {
    id: help
    anchors.fill: parent
    visible: active
    property bool active: false
    function toggle() { active = !active }
    function close() { active = false }

    readonly property var keyRows: [
        ["any key", "type — starts the clock"],
        ["Space", "next word"],
        ["Backspace", "fix this word, then the last"],
        ["Tab", "restart this test"],
        ["Esc", "command menu (pauses a run)"],
        ["Enter", "the screen's main action"],
        ["↑ / ↓", "previous / next lesson (coach)"],
        ["← / →", "previous / next stage (coach)"],
        ["D", "run the diagnostic (coach)"],
        ["F1", "this help"],
        ["Ctrl+E", "export history"],
        ["Ctrl+Q", "quit"]
    ]
    readonly property var metricRows: [
        ["WPM", "correct characters ÷ 5 ÷ minutes"],
        ["Raw", "every keystroke ÷ 5 ÷ minutes"],
        ["Accuracy", "first-try correct ÷ all keystrokes"],
        ["Consistency", "how steady your per-second speed is"],
        ["Confidence", "your key speed ÷ the target speed"],
        ["Pace caret", "a ghost caret gliding at your target WPM"]
    ]

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.5)
        MouseArea { anchors.fill: parent; onClicked: help.close() }
    }

    Panel {
        elevated: true
        anchors.centerIn: parent
        width: Math.min(parent.width - 80, 680)
        height: Math.min(parent.height - 80, content.implicitHeight + 48)

        ColumnLayout {
            id: content
            anchors.fill: parent
            anchors.margins: 24
            spacing: 18

            RowLayout {
                Layout.fillWidth: true
                Text {
                    text: "legato"
                    color: theme.text
                    font.family: theme.sans; font.pixelSize: 18; font.weight: Font.DemiBold
                }
                Item { Layout.fillWidth: true }
                Text {
                    text: "F1 or Esc to close"
                    color: theme.dim; font.family: theme.mono; font.pixelSize: 10
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 28

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    spacing: 9
                    SectionLabel { text: "Keys"; tone: theme.accent }
                    Repeater {
                        model: help.keyRows
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 12
                            Rectangle {
                                Layout.preferredWidth: 92
                                height: 20; radius: 5
                                color: theme.track
                                border.width: 1; border.color: theme.borderSoft
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData[0]
                                    color: theme.muted; font.family: theme.mono; font.pixelSize: 10
                                }
                            }
                            Text {
                                Layout.fillWidth: true
                                text: modelData[1]
                                color: theme.muted; font.family: theme.sans; font.pixelSize: 12
                                wrapMode: Text.WordWrap
                            }
                        }
                    }
                }

                Rectangle { Layout.preferredWidth: 1; Layout.fillHeight: true; color: theme.borderSoft }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    spacing: 9
                    SectionLabel { text: "What the numbers mean"; tone: theme.accent }
                    Repeater {
                        model: help.metricRows
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            Text {
                                text: modelData[0]
                                color: theme.text; font.family: theme.sans; font.pixelSize: 13; font.weight: Font.DemiBold
                            }
                            Text {
                                Layout.fillWidth: true
                                text: modelData[1]
                                color: theme.muted; font.family: theme.sans; font.pixelSize: 11
                                wrapMode: Text.WordWrap
                            }
                        }
                    }
                }
            }
        }
    }
}
