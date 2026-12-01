import QtQuick
import QtQuick.Layouts
import "../components"

// Where a run becomes a decision. A big honest number, the shape of the run, at
// most three things worth fixing, and exactly one button that matters.
Item {
    id: screen
    property var res: backend.result
    property bool lesson: res.testKind === "lesson"
    property bool diagnostic: res.testKind === "diagnostic"

    property real heroShown: 0
    onResChanged: heroAnim.restart()
    Component.onCompleted: heroAnim.restart()
    NumberAnimation { id: heroAnim; target: screen; property: "heroShown"
                      from: 0; to: (res.wpm || 0); duration: 640; easing.type: Easing.OutCubic }

    function num(v, d) { return (v || 0).toFixed(d === undefined ? 0 : d); }
    function kindColor(k) {
        if (k === "win") return theme.success;
        if (k === "warn") return theme.error;
        if (k === "plus") return theme.warning;
        return theme.accent;
    }
    function primaryLabel() {
        if (diagnostic) return res.diagnosticDone === true ? "Build my plan" : "Continue diagnostic";
        if (lesson) return res.lessonPassed === true ? "Next lesson" : "Back to coach";
        return "Next · " + (backend.recommendation.title || "60-second test");
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 32
        spacing: 16

        // ---- Hero + chart --------------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 232
            spacing: 18

            Panel {
                Layout.preferredWidth: 340
                Layout.fillHeight: true
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 22
                    spacing: 2
                    RowLayout {
                        Layout.fillWidth: true
                        SectionLabel { text: res.label || "result"; tone: theme.accent }
                        Item { Layout.fillWidth: true }
                        Rectangle {
                            visible: res.pb === true
                            width: pbt.implicitWidth + 16; height: 20; radius: 10
                            color: theme.accent
                            Text { id: pbt; anchors.centerIn: parent; text: "PERSONAL BEST"
                                   color: theme.accentForeground; font.family: theme.mono; font.pixelSize: 9; font.weight: Font.DemiBold }
                        }
                        Rectangle {
                            visible: res.valid === false
                            width: iv.implicitWidth + 16; height: 20; radius: 10
                            color: theme.track; border.width: 1; border.color: theme.borderSoft
                            Text { id: iv; anchors.centerIn: parent; text: "PAUSED · NO PB"
                                   color: theme.dim; font.family: theme.mono; font.pixelSize: 9 }
                        }
                    }
                    Item { Layout.fillHeight: true }
                    Text {
                        text: Math.round(screen.heroShown)
                        color: theme.text
                        font.family: theme.mono; font.pixelSize: 92; font.weight: Font.Bold
                    }
                    RowLayout {
                        spacing: 8
                        Text { text: "WPM"; color: theme.muted; font.family: theme.mono; font.pixelSize: 13; font.weight: Font.DemiBold }
                        Text {
                            visible: res.pb !== true && (res.previousBest || 0) > 0
                            text: "· best " + screen.num(res.previousBest)
                            color: theme.dim; font.family: theme.mono; font.pixelSize: 12
                        }
                        Text {
                            visible: res.pb === true && (res.previousBest || 0) > 0
                            text: "· +" + screen.num((res.wpm || 0) - (res.previousBest || 0), 1) + " over your best"
                            color: theme.success; font.family: theme.mono; font.pixelSize: 12
                        }
                    }
                    Item { Layout.fillHeight: true }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 26
                        StatTile { label: "raw"; value: res.rawWpm || 0; tone: theme.muted }
                        StatTile { label: "accuracy"; value: res.accuracy || 0; decimals: 1; suffix: "%"
                                   tone: (res.accuracy || 0) >= 97 ? theme.success : theme.text }
                        StatTile { label: "consistency"; value: res.consistency || 0; suffix: "%"; tone: theme.muted }
                    }
                }
            }

            Panel {
                Layout.fillWidth: true
                Layout.fillHeight: true
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 18
                    spacing: 8
                    RowLayout {
                        Layout.fillWidth: true
                        SectionLabel { text: "Speed · per second" }
                        Item { Layout.fillWidth: true }
                        Text {
                            visible: (res.errors || 0) > 0
                            text: res.errors + " errors"
                            color: theme.error; font.family: theme.mono; font.pixelSize: 10
                        }
                    }
                    SpeedChart {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        samples: res.samples || []
                        errors: res.errorSamples || []
                    }
                }
            }
        }

        // ---- Lesson / diagnostic verdict ----------------------------------
        Panel {
            Layout.fillWidth: true
            Layout.preferredHeight: 64
            visible: screen.lesson || screen.diagnostic
            border.color: (res.lessonPassed === true || res.diagnosticDone === true) ? theme.accent : theme.borderSoft
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 20
                spacing: 14
                Rectangle {
                    width: 30; height: 30; radius: 15
                    color: (res.lessonPassed === true || res.diagnosticDone === true)
                           ? Qt.rgba(theme.success.r, theme.success.g, theme.success.b, 0.16) : theme.track
                    Text {
                        anchors.centerIn: parent
                        text: (res.lessonPassed === true || res.diagnosticDone === true) ? "✓" : "○"
                        color: (res.lessonPassed === true || res.diagnosticDone === true) ? theme.success : theme.dim
                        font.pixelSize: 15
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Text {
                        color: theme.text; font.family: theme.sans; font.pixelSize: 14; font.weight: Font.DemiBold
                        text: screen.diagnostic
                              ? (res.diagnosticDone === true ? "Diagnostic complete — your plan is ready."
                                 : "Step " + (res.diagnosticStep || 1) + " of " + (res.diagnosticTotal || 4) + " done.")
                              : (res.lessonPassed === true ? "Passed. The next lesson is open."
                                 : "Not yet — the gate is " + (res.lessonPassText || "accuracy") + ".")
                    }
                    Text {
                        Layout.fillWidth: true
                        color: theme.muted; font.family: theme.sans; font.pixelSize: 11
                        elide: Text.ElideRight
                        text: screen.diagnostic
                              ? (res.diagnosticDone === true ? "Your lessons and drills now follow your hands."
                                 : "Next: " + (res.diagnosticNextTitle || ""))
                              : (res.lessonAimMet === true ? "Star target met — keep it clean before moving on."
                                 : "Repeat it once if it felt lucky.")
                    }
                }
            }
        }

        // ---- What to fix ---------------------------------------------------
        SectionLabel { text: "What to fix"; visible: (res.insights || []).length > 0 }
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 108
            spacing: 14
            Repeater {
                model: res.insights || []
                Panel {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 16
                        spacing: 4
                        RowLayout {
                            spacing: 7
                            Rectangle { width: 7; height: 7; radius: 3.5; color: screen.kindColor(modelData.kind) }
                            Text {
                                text: modelData.title
                                color: theme.text; font.family: theme.sans; font.pixelSize: 13; font.weight: Font.DemiBold
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            text: modelData.detail
                            color: theme.muted; font.family: theme.sans; font.pixelSize: 12
                            wrapMode: Text.WordWrap
                        }
                        ActionButton {
                            kind: "quiet"
                            label: modelData.action === "accuracy" ? "accuracy drill →"
                                   : modelData.action === "chunks" ? "chunk drill →"
                                   : modelData.action === "endurance" ? "endurance →"
                                   : modelData.action === "test60" ? "60s test →" : "drill →"
                            onClicked: backend.startAction(modelData.action, [])
                        }
                    }
                }
            }
        }

        Item { Layout.fillHeight: true }

        // ---- Actions -------------------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            ActionButton {
                kind: "primary"
                label: screen.primaryLabel()
                keyhint: "Enter"
                onClicked: backend.continueFromResults()
            }
            ActionButton { kind: "ghost"; label: "Try again"; keyhint: "Tab"; onClicked: backend.restart() }
            ActionButton {
                kind: "ghost"; label: "Retry misses"
                visible: (res.errors || 0) > 0 && res.testKind !== "diagnostic"
                onClicked: backend.retryMistakes()
            }
            ActionButton { kind: "ghost"; label: "New test"; onClicked: backend.newTest() }
            Item { Layout.fillWidth: true }
            ActionButton { kind: "ghost"; label: "Progress"; onClicked: backend.showProgress() }
            ActionButton { kind: "ghost"; label: "Coach"; onClicked: backend.showCoach() }
        }
    }
}
