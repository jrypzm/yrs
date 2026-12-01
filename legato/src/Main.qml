import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "components"
import "screens"

ApplicationWindow {
    id: win
    visible: true
    width: 1180
    height: 760
    minimumWidth: 960
    minimumHeight: 680
    color: theme.background
    title: "legato"

    // ---- Global input -------------------------------------------------------
    function handleKey(event) {
        if (palette.active || customText.active) return;   // an overlay owns the keyboard
        var k = event.key, mod = event.modifiers;

        if (mod & Qt.ControlModifier) {
            if (k === Qt.Key_Q) { Qt.quit(); event.accepted = true; return; }
            if (k === Qt.Key_E) { backend.exportData(); event.accepted = true; return; }
        }
        if (k === Qt.Key_F1) { help.toggle(); event.accepted = true; return; }
        if (k === Qt.Key_Escape) {
            if (help.active) help.close();
            else { backend.pauseForMenu(); palette.open(); }
            event.accepted = true; return;
        }
        if (help.active) { event.accepted = true; return; }

        var s = backend.screen;
        if (s === "coach") {
            if (backend.coachTab === 0) {
                if (k === Qt.Key_Up) { backend.curriculum.stepLesson(-1); event.accepted = true; return; }
                if (k === Qt.Key_Down) { backend.curriculum.stepLesson(1); event.accepted = true; return; }
                if (k === Qt.Key_Left) { backend.curriculum.stepLevel(-1); event.accepted = true; return; }
                if (k === Qt.Key_Right) { backend.curriculum.stepLevel(1); event.accepted = true; return; }
                if (k === Qt.Key_Return || k === Qt.Key_Enter) {
                    backend.startLesson(backend.curriculum.selectedIndex); event.accepted = true; return;
                }
            } else {
                if (k === Qt.Key_Left) { backend.coachTab = 0; event.accepted = true; return; }
            }
            if (k === Qt.Key_Right && backend.coachTab === 0) { backend.coachTab = 1; event.accepted = true; return; }
            if (k === Qt.Key_D) { backend.startDiagnostic(); event.accepted = true; return; }
            if (k === Qt.Key_Tab) { backend.coachTab = backend.coachTab === 0 ? 1 : 0; event.accepted = true; return; }
            return;
        }
        if (s === "results") {
            if (k === Qt.Key_Return || k === Qt.Key_Enter) { backend.continueFromResults(); event.accepted = true; return; }
            if (k === Qt.Key_Tab) { backend.restart(); event.accepted = true; return; }
            return;
        }
        if (s === "progress") {
            if (k === Qt.Key_Return || k === Qt.Key_Enter) { backend.showTest(); event.accepted = true; return; }
            return;
        }

        // Test screen: this is where typing happens.
        if ((k === Qt.Key_Return || k === Qt.Key_Enter) && backend.testKind === "zen") {
            backend.endRun(); event.accepted = true; return;
        }
        if (k === Qt.Key_Tab) { backend.restart(); event.accepted = true; return; }
        if (k === Qt.Key_Backspace) { backend.backspace(); event.accepted = true; return; }
        if (k === Qt.Key_Space) { backend.space(); event.accepted = true; return; }
        if (event.text && event.text.length === 1 && event.text.charCodeAt(0) >= 32
            && !(mod & Qt.ControlModifier) && !(mod & Qt.AltModifier)) {
            backend.typeChar(event.text); event.accepted = true; return;
        }
    }

    function refocus() {
        if (!palette.active && !help.active && !customText.active)
            root.forceActiveFocus();
    }

    Item {
        id: root
        anchors.fill: parent
        focus: true
        Keys.onPressed: (event) => win.handleKey(event)
        Component.onCompleted: root.forceActiveFocus()

        Connections {
            target: backend
            function onScreenChanged() { win.refocus() }
        }

        // ---- Top bar -------------------------------------------------------
        Item {
            id: topbar
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 46
            opacity: backend.running ? 0.0 : 1.0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 180 } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 22
                anchors.rightMargin: 18
                spacing: 16

                RowLayout {
                    spacing: 7
                    Rectangle { width: 8; height: 8; radius: 4; color: theme.accent; Layout.alignment: Qt.AlignVCenter }
                    Text { text: "legato"; color: theme.text; font.family: theme.mono; font.pixelSize: 15; font.weight: Font.DemiBold }
                    Text { text: "— a quiet path to 150"; color: theme.dim; font.family: theme.sans; font.pixelSize: 11
                           Layout.alignment: Qt.AlignVCenter; visible: win.width > 820 }
                }

                Item { Layout.fillWidth: true }

                Repeater {
                    model: [{ t: "Test", s: "test", a: function(){ backend.showTest() } },
                            { t: "Coach", s: "coach", a: function(){ backend.showCoach() } },
                            { t: "Progress", s: "progress", a: function(){ backend.showProgress() } }]
                    Item {
                        Layout.preferredWidth: navText.implicitWidth + 4
                        Layout.preferredHeight: 28
                        property bool on: backend.screen === modelData.s
                                          || (modelData.s === "test" && backend.screen === "results")
                        Text {
                            id: navText
                            anchors.centerIn: parent
                            text: modelData.t
                            color: parent.on ? theme.text : theme.dim
                            font.family: theme.sans; font.pixelSize: 13
                            font.weight: parent.on ? Font.DemiBold : Font.Normal
                        }
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            width: parent.on ? navText.implicitWidth : 0
                            height: 2; radius: 1; color: theme.accent
                            Behavior on width { NumberAnimation { duration: 160 } }
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: modelData.a() }
                    }
                }
                Item { Layout.preferredWidth: 6 }
                Text {
                    text: "esc"
                    color: theme.dim; font.family: theme.mono; font.pixelSize: 10
                    Rectangle {
                        anchors.fill: parent; anchors.margins: -5; radius: 5; z: -1
                        color: theme.panel; border.width: 1; border.color: theme.borderSoft
                    }
                    MouseArea { anchors.fill: parent; anchors.margins: -5; cursorShape: Qt.PointingHandCursor
                                onClicked: { backend.pauseForMenu(); palette.open() } }
                }
            }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: theme.borderSoft }
        }

        // ---- Screens -------------------------------------------------------
        Item {
            id: host
            anchors.top: topbar.visible ? topbar.bottom : parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom

            TestScreen {
                anchors.fill: parent
                opacity: (backend.screen === "test") ? 1 : 0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 150 } }
            }
            ResultsScreen {
                anchors.fill: parent
                opacity: (backend.screen === "results") ? 1 : 0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 150 } }
            }
            CoachScreen {
                anchors.fill: parent
                opacity: (backend.screen === "coach") ? 1 : 0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 150 } }
            }
            ProgressScreen {
                anchors.fill: parent
                opacity: (backend.screen === "progress") ? 1 : 0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 150 } }
            }
        }
    }

    // ---- Overlays ----------------------------------------------------------
    CommandPalette {
        id: palette
        onClosed: { backend.resumeFromMenu(); win.refocus() }
        onRequestHelp: { help.active = true }
        onRequestCustomText: { customText.open() }
    }
    HelpOverlay { id: help; onActiveChanged: win.refocus() }
    CustomTextOverlay { id: customText; onActiveChanged: win.refocus() }
    Toast { id: toast }
}
