import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "components"
import "screens"

ApplicationWindow {
    id: win
    width: 1120
    height: 760
    minimumWidth: 840
    minimumHeight: 680
    visible: true
    title: "legato"
    color: theme.background

    Material.theme: Material.Dark
    Material.accent: theme.accent

    property bool paletteOpen: false
    property bool helpOpen: false
    property int paletteIndex: 0
    property color accentColor: theme.accent
    property var commands: [
        { label: "New test", detail: "n", action: "new" },
        { label: "Restart this test", detail: "tab", action: "restart" },
        { label: "Recommended drill", detail: "d", action: "drill" },
        { label: "Chunk drill", detail: "c", action: "chunks" },
        { label: "Coach", detail: "g", action: "coach" },
        { label: "My diagnosis", detail: "y", action: "diagnosis" },
        { label: "Run diagnostic", detail: "i", action: "diagnostic" },
        { label: "Progress", detail: "p", action: "progress" },
        { label: "Toggle punctuation", detail: "punct", action: "punct" },
        { label: "Toggle numbers", detail: "nums", action: "nums" },
        { label: "Export history", detail: "e", action: "export" },
        { label: "Quit", detail: "ctrl q", action: "quit" }
    ]

    function openPalette() {
        if (helpOpen)
            return;
        paletteOpen = true;
        paletteIndex = 0;
        backend.pauseForMenu();
        root.forceActiveFocus();
    }

    function closePalette() {
        paletteOpen = false;
        backend.resumeFromMenu();
        root.forceActiveFocus();
    }

    function openHelp() {
        if (helpOpen)
            return;
        helpOpen = true;
        backend.pauseForMenu();
        root.forceActiveFocus();
    }

    function closeHelp() {
        helpOpen = false;
        backend.resumeFromMenu();
        root.forceActiveFocus();
    }

    function runCommand(action) {
        paletteOpen = false;
        backend.resumeFromMenu();
        root.forceActiveFocus();
        switch (action) {
        case "new": backend.newTest(); break;
        case "restart": backend.restart(); break;
        case "drill": backend.startAction("drill"); break;
        case "chunks": backend.startAction("chunks"); break;
        case "coach": backend.showCoach(); break;
        case "diagnosis": backend.showDiagnosis(); break;
        case "diagnostic": backend.startDiagnostic(); break;
        case "progress": backend.showProgress(); break;
        case "punct": backend.punctuation = !backend.punctuation; break;
        case "nums": backend.numbers = !backend.numbers; break;
        case "export": backend.exportData(); break;
        case "quit": Qt.quit(); break;
        }
    }

    function handleKey(event) {
        if (paletteOpen) {
            if (event.key === Qt.Key_Escape) {
                closePalette();
            } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) {
                paletteIndex = (paletteIndex + 1) % commands.length;
            } else if (event.key === Qt.Key_Up) {
                paletteIndex = (paletteIndex + commands.length - 1) % commands.length;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                runCommand(commands[paletteIndex].action);
            } else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
                var index = event.key - Qt.Key_1;
                if (index < commands.length)
                    runCommand(commands[index].action);
            }
            event.accepted = true;
            return;
        }

        if (helpOpen) {
            if (event.key === Qt.Key_Escape || event.key === Qt.Key_Return
                    || event.key === Qt.Key_Enter || event.key === Qt.Key_F1)
                closeHelp();
            event.accepted = true;
            return;
        }

        if (event.key === Qt.Key_F1) {
            openHelp();
            event.accepted = true;
            return;
        }

        if (backend.screen === "coach" && !(event.modifiers & Qt.ControlModifier)
                && event.key !== Qt.Key_Escape) {
            switch (event.key) {
            case Qt.Key_Up:
                backend.curriculum.stepLesson(-1);
                break;
            case Qt.Key_Down:
                backend.curriculum.stepLesson(1);
                break;
            case Qt.Key_Left:
                backend.curriculum.stepLevel(-1);
                break;
            case Qt.Key_Right:
                backend.curriculum.stepLevel(1);
                break;
            case Qt.Key_Return:
            case Qt.Key_Enter:
            case Qt.Key_Space:
                if (backend.curriculum.selectedIndex >= 0)
                    backend.startLesson(backend.curriculum.selectedIndex);
                break;
            case Qt.Key_D:
                backend.startDiagnostic();
                break;
            default:
                break;
            }
            event.accepted = true;
            return;
        }

        if (event.modifiers & Qt.ControlModifier) {
            if (event.key === Qt.Key_Q) {
                event.accepted = true;
                Qt.quit();
                return;
            }
            if (event.key === Qt.Key_E) {
                event.accepted = true;
                backend.exportData();
                return;
            }
            return;
        }

        switch (event.key) {
        case Qt.Key_Escape:
            openPalette();
            event.accepted = true;
            break;
        case Qt.Key_Tab:
            backend.restart();
            event.accepted = true;
            break;
        case Qt.Key_Backspace:
            if (backend.screen === "test")
                backend.backspace();
            event.accepted = true;
            break;
        case Qt.Key_Space:
            if (backend.screen === "test")
                backend.space();
            else if (backend.screen === "results")
                backend.newTest();
            else if (backend.screen === "progress")
                backend.showTest();
            event.accepted = true;
            break;
        case Qt.Key_Return:
        case Qt.Key_Enter:
            if (backend.screen === "results")
                backend.continueFromResults();
            else if (backend.screen === "progress")
                backend.showTest();
            event.accepted = true;
            break;
        default:
            if (backend.screen === "test") {
                var text = event.text;
                if (text && text.length === 1 && text.charCodeAt(0) >= 32 && text.charCodeAt(0) !== 127) {
                    backend.typeChar(text);
                    event.accepted = true;
                }
            }
            break;
        }
    }

    Rectangle {
        anchors.fill: parent
        color: theme.background
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: 340
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(win.accentColor.r, win.accentColor.g, win.accentColor.b, 0.055) }
            GradientStop { position: 1.0; color: Qt.rgba(win.accentColor.r, win.accentColor.g, win.accentColor.b, 0.0) }
        }
    }

    Item {
        id: root
        anchors.fill: parent
        focus: true
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        Keys.onPressed: (event) => win.handleKey(event)

        Rectangle {
            id: header
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 58
            color: "transparent"
            z: 5

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: theme.border
                opacity: 0.55
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 34
                anchors.rightMargin: 30
                spacing: 12

                Item {
                    width: wordRow.width
                    height: 40
                    Row {
                        id: wordRow
                        height: 40
                        spacing: 10
                        Rectangle {
                            width: 8
                            height: 8
                            radius: 4
                            y: 16
                            color: theme.accent
                        }
                        Text {
                            height: 40
                            text: "legato"
                            color: theme.text
                            font.family: theme.mono
                            font.pixelSize: 17
                            font.weight: 600
                            verticalAlignment: Text.AlignVCenter
                        }
                        Text {
                            height: 40
                            text: "type faster, deliberately"
                            color: theme.dim
                            font.family: theme.sans
                            font.pixelSize: 11
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: backend.newTest()
                    }
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    visible: (backend.coach.streak || 0) > 0
                    width: streakText.implicitWidth + 18
                    height: 26
                    radius: 6
                    color: "transparent"
                    border.width: 1
                    border.color: theme.border
                    Text {
                        id: streakText
                        anchors.centerIn: parent
                        text: "▲ " + (backend.coach.streak || 0) + "d streak"
                        color: theme.muted
                        font.family: theme.mono
                        font.pixelSize: 10
                    }
                }

                Text {
                    text: (backend.coach.todayMinutes || 0) + "/" + (backend.coach.dailyGoal || 25) + "m today"
                    color: theme.dim
                    font.family: theme.mono
                    font.pixelSize: 10
                }

                ActionButton {
                    label: "Coach"
                    kind: backend.screen === "coach" ? "primary" : "quiet"
                    onClicked: backend.showCoach()
                }
                ActionButton {
                    label: "Progress"
                    kind: backend.screen === "progress" ? "primary" : "quiet"
                    onClicked: backend.showProgress()
                }
                ActionButton {
                    label: "?"
                    kind: "quiet"
                    onClicked: win.openHelp()
                }
            }
        }

        Item {
            id: stage
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: header.bottom
            anchors.bottom: parent.bottom

            TestScreen {
                anchors.fill: parent
                visible: backend.screen === "test"
                onRequestFocus: root.forceActiveFocus()
            }
            ResultsScreen {
                anchors.fill: parent
                visible: backend.screen === "results"
            }
            ProgressScreen {
                anchors.fill: parent
                visible: backend.screen === "progress"
            }
            CoachScreen {
                anchors.fill: parent
                visible: backend.screen === "coach"
            }
        }

        Toast {
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 22
            z: 20
        }

        CommandPalette {
            shown: win.paletteOpen
            commands: win.commands
            index: win.paletteIndex
            onChosen: (action) => win.runCommand(action)
            onDismissed: win.closePalette()
        }

        HelpOverlay {
            shown: win.helpOpen
            onDismissed: win.closeHelp()
        }

        Component.onCompleted: root.forceActiveFocus()
    }
}
