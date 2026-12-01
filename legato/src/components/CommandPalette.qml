import QtQuick
import QtQuick.Layouts

// MonkeyType-style command menu on Esc: type to filter, ↑/↓ to move, Enter to
// run. There is no big settings page; everything lives here.
Item {
    id: palette
    anchors.fill: parent
    visible: active
    property bool active: false
    signal requestHelp()
    signal requestCustomText()
    signal closed()

    function open() {
        query.text = "";
        selected = 0;
        active = true;
        query.forceActiveFocus();
    }
    function close() {
        if (!active) return;
        active = false;
        closed();
    }

    property int selected: 0
    property var items: [
        { id: "time15",  title: "Time · 15 seconds", group: "Mode", hint: "" },
        { id: "time30",  title: "Time · 30 seconds", group: "Mode", hint: "" },
        { id: "time60",  title: "Time · 60 seconds", group: "Mode", hint: "" },
        { id: "time120", title: "Time · 120 seconds", group: "Mode", hint: "" },
        { id: "words10", title: "Words · 10", group: "Mode", hint: "" },
        { id: "words25", title: "Words · 25", group: "Mode", hint: "" },
        { id: "words50", title: "Words · 50", group: "Mode", hint: "" },
        { id: "custom",  title: "Type custom text…", group: "Practice", hint: "" },
        { id: "quote",   title: "Type a quote", group: "Practice", hint: "" },
        { id: "zen",     title: "Zen mode — no timer, no fail", group: "Practice", hint: "" },
        { id: "ctext",   title: "Content · plain text", group: "Content", hint: backend.contentType === "text" ? "●" : "" },
        { id: "cpunct",  title: "Content · text with punctuation", group: "Content", hint: backend.contentType === "punctuation" ? "●" : "" },
        { id: "cnums",   title: "Content · text with numbers", group: "Content", hint: backend.contentType === "numbers" ? "●" : "" },
        { id: "csyms",   title: "Content · text with symbols", group: "Content", hint: backend.contentType === "symbols" ? "●" : "" },
        { id: "ccode",   title: "Content · code", group: "Content", hint: backend.contentType === "code" ? "●" : "" },
        { id: "pace",    title: "Toggle pace caret", group: "Options", hint: backend.paceCaret ? "on" : "off" },
        { id: "blind",   title: "Toggle blind mode", group: "Options", hint: backend.blindMode ? "on" : "off" },
        { id: "motion",  title: "Toggle reduced motion", group: "Options", hint: backend.reduceMotion ? "on" : "off" },
        { id: "livekb",  title: "Toggle live keyboard", group: "Options", hint: backend.liveKeyboard ? "on" : "off" },
        { id: "stoperr", title: "Toggle stop on error", group: "Options", hint: backend.stopOnError ? "on" : "off" },
        { id: "nobs",    title: "Toggle confidence (no backspace)", group: "Options", hint: backend.confidenceMode ? "on" : "off" },
        { id: "breaks",  title: "Toggle break reminders", group: "Options", hint: backend.breakReminders ? "on" : "off" },
        { id: "coach",   title: "Open the Coach", group: "Go", hint: "" },
        { id: "diagnosis", title: "Open the Diagnosis", group: "Go", hint: "D" },
        { id: "progress", title: "Open Progress", group: "Go", hint: "" },
        { id: "test",    title: "Back to the test", group: "Go", hint: "" },
        { id: "diag",    title: "Run the diagnostic", group: "Go", hint: "2 min" },
        { id: "help",    title: "Help & metric definitions", group: "Go", hint: "F1" },
        { id: "restart", title: "Restart this test", group: "Session", hint: "Tab" },
        { id: "new",     title: "New test", group: "Session", hint: "" },
        { id: "export",  title: "Export history to JSON", group: "Session", hint: "Ctrl+E" },
        { id: "reset",   title: "Reset all history", group: "Session", hint: "" },
        { id: "quit",    title: "Quit legato", group: "Session", hint: "Ctrl+Q" }
    ]
    property var shown: filter(query.text)
    function filter(q) {
        q = (q || "").toLowerCase().trim();
        if (q.length === 0) return items;
        var out = [];
        for (var i = 0; i < items.length; ++i)
            if (items[i].title.toLowerCase().indexOf(q) >= 0
                || items[i].group.toLowerCase().indexOf(q) >= 0)
                out.push(items[i]);
        return out;
    }
    function run(id) {
        close();
        switch (id) {
        case "time15":  backend.mode = "time"; backend.duration = 15; backend.newTest(); break;
        case "time30":  backend.mode = "time"; backend.duration = 30; backend.newTest(); break;
        case "time60":  backend.mode = "time"; backend.duration = 60; backend.newTest(); break;
        case "time120": backend.mode = "time"; backend.duration = 120; backend.newTest(); break;
        case "words10": backend.mode = "words"; backend.wordCount = 10; backend.newTest(); break;
        case "words25": backend.mode = "words"; backend.wordCount = 25; backend.newTest(); break;
        case "words50": backend.mode = "words"; backend.wordCount = 50; backend.newTest(); break;
        case "custom":  requestCustomText(); break;
        case "quote":   backend.startQuote(); break;
        case "zen":     backend.startZen(); break;
        case "ctext":   backend.contentType = "text"; backend.newTest(); break;
        case "cpunct":  backend.contentType = "punctuation"; backend.newTest(); break;
        case "cnums":   backend.contentType = "numbers"; backend.newTest(); break;
        case "csyms":   backend.contentType = "symbols"; backend.newTest(); break;
        case "ccode":   backend.contentType = "code"; backend.newTest(); break;
        case "pace":    backend.paceCaret = !backend.paceCaret; break;
        case "blind":   backend.blindMode = !backend.blindMode; break;
        case "motion":  backend.reduceMotion = !backend.reduceMotion; break;
        case "livekb":  backend.liveKeyboard = !backend.liveKeyboard; break;
        case "stoperr": backend.stopOnError = !backend.stopOnError; break;
        case "nobs":    backend.confidenceMode = !backend.confidenceMode; break;
        case "breaks":  backend.breakReminders = !backend.breakReminders; break;
        case "coach":   backend.showCoach(); break;
        case "diagnosis": backend.showDiagnosis(); break;
        case "progress": backend.showProgress(); break;
        case "test":    backend.showTest(); break;
        case "diag":    backend.startDiagnostic(); break;
        case "help":    requestHelp(); break;
        case "restart": backend.restart(); break;
        case "new":     backend.newTest(); break;
        case "export":  backend.exportData(); break;
        case "reset":   backend.resetProgress(); break;
        case "quit":    Qt.quit(); break;
        }
    }
    function move(delta) {
        var n = shown.length;
        if (n === 0) return;
        selected = ((selected + delta) % n + n) % n;
    }
    function accept() {
        if (shown.length > 0) run(shown[Math.max(0, Math.min(selected, shown.length - 1))].id);
    }

    // Scrim.
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.5)
        MouseArea { anchors.fill: parent; onClicked: palette.close() }
    }

    Panel {
        elevated: true
        width: Math.min(parent.width - 80, 560)
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(64, parent.height * 0.12)
        height: Math.min(parent.height - y - 48, 54 + list.contentHeight + 2)

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 0
            spacing: 0

            // Filter field.
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 52
                Text {
                    anchors.left: parent.left; anchors.leftMargin: 18
                    anchors.verticalCenter: parent.verticalCenter
                    text: "›"; color: theme.accent
                    font.family: theme.mono; font.pixelSize: 18
                }
                TextInput {
                    id: query
                    anchors.left: parent.left; anchors.leftMargin: 40
                    anchors.right: parent.right; anchors.rightMargin: 18
                    anchors.verticalCenter: parent.verticalCenter
                    color: theme.text
                    font.family: theme.sans; font.pixelSize: 15
                    selectionColor: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.3)
                    clip: true
                    onTextChanged: palette.selected = 0
                    Keys.onDownPressed: palette.move(1)
                    Keys.onUpPressed: palette.move(-1)
                    Keys.onReturnPressed: palette.accept()
                    Keys.onEnterPressed: palette.accept()
                    Keys.onEscapePressed: palette.close()
                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        visible: query.text.length === 0
                        text: "Type a command…"
                        color: theme.dim
                        font: query.font
                    }
                }
            }
            Rectangle { Layout.fillWidth: true; height: 1; color: theme.borderSoft }

            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                model: palette.shown
                currentIndex: palette.selected
                boundsBehavior: Flickable.StopAtBounds
                delegate: Rectangle {
                    width: ListView.view.width
                    height: 38
                    color: index === palette.selected ? theme.panelHi : "transparent"
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 18
                        anchors.rightMargin: 16
                        spacing: 10
                        Rectangle {
                            width: 3; height: 16; radius: 2
                            color: index === palette.selected ? theme.accent : "transparent"
                        }
                        Text {
                            text: modelData.title
                            color: index === palette.selected ? theme.text : theme.muted
                            font.family: theme.sans; font.pixelSize: 13
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                        }
                        Text {
                            text: modelData.group
                            color: theme.dim
                            font.family: theme.mono; font.pixelSize: 9
                            font.capitalization: Font.AllUppercase
                        }
                        Text {
                            visible: modelData.hint.length > 0
                            text: modelData.hint
                            color: theme.dim
                            font.family: theme.mono; font.pixelSize: 10
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onEntered: palette.selected = index
                        onClicked: palette.run(modelData.id)
                    }
                }
            }
        }
    }
}
