import QtQuick
import QtQuick.Layouts
import "../components"
import Legato 1.0

// The product. One typing surface, centred, with just enough chrome around it:
// the mode bar when idle, a thin live readout when running, and a single quiet
// recommendation underneath. During a lesson or the diagnostic a banner on top
// shows which finger the next key wants.
Item {
    id: screen
    property bool lesson: backend.testKind === "lesson"
    property bool diagnostic: backend.testKind === "diagnostic"
    property bool plainTest: backend.testKind === "test"
    property var rec: backend.recommendation

    function fmtTime(s) {
        var m = Math.floor(s / 60), r = s % 60;
        return m + ":" + (r < 10 ? "0" + r : r);
    }

    // ---- Top: mode bar / live readout / lesson banner ---------------------
    Item {
        id: header
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 26
        height: 92

        // Lesson / diagnostic banner.
        Panel {
            id: lessonBanner
            visible: (screen.lesson || screen.diagnostic)
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            width: Math.min(parent.width - 80, 640)
            height: 76
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                spacing: 16
                ColumnLayout {
                    spacing: 3
                    Layout.fillWidth: true
                    SectionLabel {
                        tone: theme.accent
                        text: screen.lesson
                              ? ("Lesson · " + (backend.lessonLive.title || ""))
                              : ("Diagnostic · " + (backend.diagnostic.title || ""))
                    }
                    Text {
                        Layout.fillWidth: true
                        text: screen.lesson
                              ? (backend.lessonLive.subtitle || "")
                              : "Type naturally — I'm listening to your hands."
                        color: theme.muted
                        font.family: theme.sans; font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                    Text {
                        visible: screen.lesson
                        text: "Gate · " + (backend.lessonLive.passText || "")
                        color: theme.dim
                        font.family: theme.mono; font.pixelSize: 10
                    }
                }
                FingerCoach {
                    Layout.preferredWidth: 220
                    Layout.fillHeight: true
                    compact: true
                    liveKey: screen.lesson ? (backend.lessonLive.expected || "") : ""
                    visible: screen.lesson
                }
            }
        }

        // Mode bar (idle plain test).
        Row {
            id: modeBar
            visible: screen.plainTest && !backend.running
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 8
            spacing: 6

            Pill { text: "time"; selected: backend.mode === "time"; subtle: backend.mode !== "time"
                   onActivated: { backend.mode = "time"; backend.newTest() } }
            Pill { text: "words"; selected: backend.mode === "words"; subtle: backend.mode !== "words"
                   onActivated: { backend.mode = "words"; backend.newTest() } }
            Rectangle { width: 1; height: 20; color: theme.borderSoft; anchors.verticalCenter: parent.verticalCenter }

            Repeater {
                model: backend.mode === "time" ? [15, 30, 60, 120] : [10, 25, 50]
                Pill {
                    text: String(modelData)
                    selected: backend.mode === "time" ? backend.duration === modelData
                                                      : backend.wordCount === modelData
                    onActivated: {
                        if (backend.mode === "time") backend.duration = modelData;
                        else backend.wordCount = modelData;
                        backend.newTest();
                    }
                }
            }
            Rectangle { width: 1; height: 20; color: theme.borderSoft; anchors.verticalCenter: parent.verticalCenter }
            Repeater {
                model: [{ t: "text", l: "text" }, { t: "punctuation", l: "punct" },
                        { t: "numbers", l: "numbers" }, { t: "symbols", l: "symbols" },
                        { t: "code", l: "code" }]
                Pill {
                    text: modelData.l
                    selected: backend.contentType === modelData.t
                    subtle: backend.contentType !== modelData.t
                    onActivated: { backend.contentType = modelData.t; backend.newTest() }
                }
            }
            Rectangle { width: 1; height: 20; color: theme.borderSoft; anchors.verticalCenter: parent.verticalCenter }
            Pill { text: "pace"; selected: backend.paceCaret; subtle: !backend.paceCaret
                   onActivated: backend.paceCaret = !backend.paceCaret }
        }

        // Live readout (running).
        RowLayout {
            visible: backend.running || (!screen.plainTest && backend.status !== "finished")
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: screen.lesson || screen.diagnostic ? 82 : 14
            spacing: 26

            ColumnLayout {
                spacing: 0
                visible: (backend.mode === "time" || !screen.plainTest) && backend.testKind !== "zen"
                Text {
                    text: screen.fmtTime(backend.remainingSeconds)
                    color: theme.accent
                    font.family: theme.mono; font.pixelSize: 22; font.weight: Font.DemiBold
                }
                SectionLabel { text: "left" }
            }
            ColumnLayout {
                spacing: 0
                visible: backend.testKind === "zen"
                Text {
                    text: screen.fmtTime(backend.elapsedSeconds)
                    color: theme.accent
                    font.family: theme.mono; font.pixelSize: 22; font.weight: Font.DemiBold
                }
                SectionLabel { text: "zen · Enter to finish" }
            }
            ColumnLayout {
                spacing: 0
                visible: backend.mode === "words" && screen.plainTest
                Text {
                    text: backend.wordIndex + " / " + backend.wordCount
                    color: theme.accent
                    font.family: theme.mono; font.pixelSize: 22; font.weight: Font.DemiBold
                }
                SectionLabel { text: "words" }
            }
            ColumnLayout {
                spacing: 0
                visible: !backend.blindMode
                Text {
                    // Hold the reading for the first second so a single fast
                    // keystroke doesn't flash a wild number.
                    text: backend.elapsedSeconds >= 1 ? Math.round(backend.liveWpm) : "—"
                    color: theme.text
                    font.family: theme.mono; font.pixelSize: 22; font.weight: Font.DemiBold
                }
                SectionLabel { text: "wpm" }
            }
            ColumnLayout {
                spacing: 0
                visible: !backend.blindMode
                Text {
                    text: Math.round(backend.liveAccuracy) + "%"
                    color: backend.liveAccuracy >= 97 ? theme.success
                           : (backend.liveAccuracy >= 92 ? theme.text : theme.warning)
                    font.family: theme.mono; font.pixelSize: 22; font.weight: Font.DemiBold
                }
                SectionLabel { text: "acc" }
            }
        }
    }

    // ---- The surface ------------------------------------------------------
    TypingView {
        id: view
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: header.bottom
        anchors.bottom: liveKb.visible ? liveKb.top : footer.top
        anchors.bottomMargin: liveKb.visible ? 8 : 0
        anchors.leftMargin: 40
        anchors.rightMargin: 40
        source: backend.engine
        accent: theme.accent
        textColor: theme.text
        dimColor: theme.dim
        faintColor: theme.faint
        errorColor: theme.error
        fontFamily: theme.mono
        fontSize: 30
        paceWpm: backend.paceWpm
    }

    // Optional live keyboard: lights the next key you need to press.
    KeyboardMap {
        id: liveKb
        visible: backend.liveKeyboard && backend.testKind !== "diagnostic"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: footer.top
        anchors.bottomMargin: 10
        keySize: 26
        highlightKey: backend.expectedKey
        glowColor: theme.accent
    }

    // Thin progress line.
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: liveKb.visible ? liveKb.top : footer.top
        anchors.bottomMargin: liveKb.visible ? 6 : 0
        height: 2
        color: "transparent"
        Rectangle {
            height: parent.height
            width: parent.width * backend.progress
            color: theme.accent
            opacity: backend.running ? 0.9 : 0
            Behavior on width { NumberAnimation { duration: 120 } }
        }
    }

    // ---- Footer: recommendation + hints -----------------------------------
    Item {
        id: footer
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottomMargin: 22
        height: 48

        RowLayout {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 10
            opacity: backend.running ? 0 : 1
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 180 } }

            Rectangle { width: 6; height: 6; radius: 3; color: theme.accent; Layout.alignment: Qt.AlignVCenter }
            Text {
                text: "Next · " + (screen.rec.title || "Take a 60-second test")
                color: theme.muted
                font.family: theme.sans; font.pixelSize: 12
            }
            ActionButton {
                kind: "quiet"
                label: "go →"
                onClicked: backend.applyRecommendation()
            }
        }

        RowLayout {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 16
            opacity: backend.running ? 0.6 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 180 } }
            Text { text: "Tab  restart"; color: theme.dim; font.family: theme.mono; font.pixelSize: 10 }
            Text { text: "Esc  menu"; color: theme.dim; font.family: theme.mono; font.pixelSize: 10 }
        }
    }
}
