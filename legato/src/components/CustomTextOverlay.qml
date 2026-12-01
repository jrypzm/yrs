import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Paste or type your own text and drill it. Purely additive — it just hands the
// words to the engine like any other run.
Item {
    id: overlay
    anchors.fill: parent
    visible: active
    property bool active: false

    function open() {
        active = true;
        field.text = "";
        field.forceActiveFocus();
    }
    function close() { active = false }
    function start() {
        if (field.text.trim().length === 0) return;
        backend.startCustomText(field.text);
        active = false;
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.5)
        MouseArea { anchors.fill: parent; onClicked: overlay.close() }
    }

    Panel {
        elevated: true
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(64, parent.height * 0.14)
        width: Math.min(parent.width - 80, 620)
        height: Math.min(parent.height - y - 48, 360)

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 20
            spacing: 14

            RowLayout {
                Layout.fillWidth: true
                SectionLabel { text: "Type your own text"; tone: theme.accent }
                Item { Layout.fillWidth: true }
                Text { text: "Esc to cancel"; color: theme.dim; font.family: theme.mono; font.pixelSize: 10 }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 10
                color: theme.background
                border.width: 1
                border.color: theme.borderSoft
                Flickable {
                    anchors.fill: parent
                    anchors.margins: 12
                    clip: true
                    TextArea.flickable: TextArea {
                        id: field
                        wrapMode: TextArea.Wrap
                        color: theme.text
                        font.family: theme.sans
                        font.pixelSize: 14
                        selectionColor: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.3)
                        placeholderText: "Paste a paragraph, your notes, a snippet of code — anything. It becomes the drill."
                        placeholderTextColor: theme.dim
                        background: null
                        Keys.onEscapePressed: overlay.close()
                    }
                    ScrollBar.vertical: ScrollBar {}
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Text {
                    text: field.text.trim().length > 0
                          ? (field.text.trim().split(/\s+/).length + " words") : "nothing yet"
                    color: theme.dim; font.family: theme.mono; font.pixelSize: 11
                    Layout.alignment: Qt.AlignVCenter
                }
                Item { Layout.fillWidth: true }
                ActionButton { kind: "ghost"; label: "Cancel"; onClicked: overlay.close() }
                ActionButton { kind: "primary"; label: "Type this"; enabledState: field.text.trim().length > 0
                               onClicked: overlay.start() }
            }
        }
    }
}
