import QtQuick
import QtQuick.Layouts
import "../components"

Item {
    id: screen
    property var res: backend.result
    property var cards: backend.insights

    function number(value, digits) {
        var n = Number(value);
        if (!isFinite(n))
            n = 0;
        return n.toFixed(digits);
    }

    function kindColor(kind) {
        switch (kind) {
        case "win": return theme.success;
        case "warn": return theme.error;
        case "focus": return theme.accent;
        default: return theme.muted;
        }
    }

    function actionLabel(action) {
        switch (action) {
        case "drill": return "Drill";
        case "chunks": return "Chunks";
        case "accuracy": return "Accuracy";
        case "burst": return "Bursts";
        case "endurance": return "Endurance";
        case "test60": return "Test";
        case "review": return "Review";
        default: return "Start";
        }
    }

    function primaryLabel() {
        if (res.testKind === "diagnostic")
            return res.diagnosticDone === true ? "Build my plan" : "Continue diagnostic";
        if (res.testKind === "lesson")
            return res.lessonPassed === true ? "Next lesson" : "Back to coach";
        return "Next drill";
    }

    ColumnLayout {
        width: Math.min(parent.width - 96, 1040)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 18
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 22
        spacing: 16

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Text {
                text: "Results"
                color: theme.text
                font.family: theme.sans
                font.pixelSize: 18
                font.weight: 600
            }
            Text {
                text: res.label || backend.modeLabel
                color: theme.dim
                font.family: theme.mono
                font.pixelSize: 11
            }
            Rectangle {
                visible: res.pb === true
                width: pbText.implicitWidth + 18
                height: 24
                radius: 6
                color: "transparent"
                border.width: 1
                border.color: theme.accent
                Text {
                    id: pbText
                    anchors.centerIn: parent
                    text: "PERSONAL BEST"
                    color: theme.accent
                    font.family: theme.mono
                    font.pixelSize: 9
                    font.letterSpacing: 1.1
                }
            }
            Rectangle {
                visible: res.valid === false
                width: pausedText.implicitWidth + 18
                height: 24
                radius: 6
                color: "transparent"
                border.width: 1
                border.color: theme.border
                Text {
                    id: pausedText
                    anchors.centerIn: parent
                    text: "PAUSED · NO PB"
                    color: theme.muted
                    font.family: theme.mono
                    font.pixelSize: 9
                    font.letterSpacing: 1.1
                }
            }
            Item { Layout.fillWidth: true }
            ActionButton {
                label: "Progress"
                kind: "quiet"
                onClicked: backend.showProgress()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 20

            RowLayout {
                Layout.alignment: Qt.AlignBottom
                spacing: 8
                Text {
                    text: screen.number(res.wpm, 0)
                    color: theme.text
                    font.family: theme.mono
                    font.pixelSize: 104
                    font.weight: 600
                }
                Text {
                    text: "wpm"
                    color: theme.dim
                    font.family: theme.mono
                    font.pixelSize: 14
                    Layout.alignment: Qt.AlignBottom
                    Layout.bottomMargin: 18
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignBottom
                spacing: 8
                Text {
                    Layout.fillWidth: true
                    text: res.vsAverage > 0
                          ? "+" + screen.number(res.vsAverage, 1) + " vs your 30-day average"
                          : res.vsAverage < 0
                            ? screen.number(res.vsAverage, 1) + " vs your 30-day average"
                            : (res.pb === true ? "A new mark in " + (res.label || "this mode") : "Baseline recorded")
                    color: res.vsAverage >= 0 ? theme.success : theme.muted
                    font.family: theme.sans
                    font.pixelSize: 12
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    MetricCard {
                        Layout.fillWidth: true
                        compact: true
                        label: "Raw"
                        value: screen.number(res.rawWpm, 1)
                        sub: "all keystrokes"
                    }
                    MetricCard {
                        Layout.fillWidth: true
                        compact: true
                        label: "Accuracy"
                        value: screen.number(res.accuracy, 1) + "%"
                        sub: (res.errors || 0) + " errors"
                        valueColor: res.accuracy < 97 ? theme.error : theme.text
                    }
                    MetricCard {
                        Layout.fillWidth: true
                        compact: true
                        label: "Consistency"
                        value: screen.number(res.consistency, 0) + "%"
                        sub: "second to second"
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 112
            visible: res.testKind !== "lesson" && res.testKind !== "diagnostic"
            radius: theme.radius > 0 ? theme.radius : 10
            color: theme.panel
            border.width: 1
            border.color: theme.border

            WpmChart {
                anchors.fill: parent
                anchors.margins: 14
                samples: res.samples || []
                lineColor: theme.accent
                gridColor: theme.border
            }
            Text {
                anchors.left: parent.left
                anchors.leftMargin: 16
                anchors.top: parent.top
                anchors.topMargin: 10
                text: "WPM PER SECOND"
                color: theme.dim
                font.family: theme.mono
                font.pixelSize: 9
                font.letterSpacing: 1.2
            }
            Text {
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.top: parent.top
                anchors.topMargin: 10
                text: screen.number(res.duration, 0) + "s"
                color: theme.dim
                font.family: theme.mono
                font.pixelSize: 9
            }
        }

        // Lesson and diagnostic results answer one question: did the user move
        // forward, and what exactly happens next?
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 112
            visible: res.testKind === "lesson" || res.testKind === "diagnostic"
            radius: theme.radius > 0 ? theme.radius : 10
            color: theme.panel
            border.width: 1
            border.color: res.lessonPassed === true || res.diagnosticDone === true
                          ? theme.accent : theme.border

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 20
                spacing: 18

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Text {
                        text: res.testKind === "diagnostic"
                              ? "DIAGNOSTIC " + (res.diagnosticStep || 1) + "/"
                                + (res.diagnosticTotal || 4) + " · " + (res.diagnosticTitle || "")
                              : "LESSON · " + (res.lessonTitle || "")
                        color: theme.accent
                        font.family: theme.mono
                        font.pixelSize: 9
                        font.letterSpacing: 1.2
                    }

                    Text {
                        Layout.fillWidth: true
                        text: res.testKind === "diagnostic"
                              ? (res.diagnosticDone === true
                                 ? "Profile built. Your lessons and drills now follow your hands."
                                 : "Next: " + (res.diagnosticNextTitle || "next step"))
                              : (res.lessonPassed === true
                                 ? "Passed. The next lesson is open."
                                 : "Not yet. The gate is " + (res.lessonPassText || "accuracy"))
                        color: theme.text
                        font.family: theme.sans
                        font.pixelSize: 15
                        font.weight: 600
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: res.testKind === "diagnostic"
                              ? "I keep the mistake pairs and transitions from every test; this screen only shows the current step."
                              : (res.lessonAimMet === true
                                 ? "Star target met. Keep it clean before moving on."
                                 : (res.lessonPassed === true
                                    ? "Passed at " + screen.number(res.accuracy, 1) + "%. Repeat it once if it felt lucky."
                                    : "Repeat the lesson; slow down until the misses disappear."))
                        color: theme.muted
                        font.family: theme.sans
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }

                ColumnLayout {
                    spacing: 4
                    Text {
                        Layout.alignment: Qt.AlignRight
                        text: res.testKind === "lesson"
                              ? (res.lessonPassed === true ? "✓ PASS" : "○ RETRY")
                              : (res.diagnosticDone === true ? "✓ COMPLETE" : "STEP " + (res.diagnosticStep || 1))
                        color: res.lessonPassed === true || res.diagnosticDone === true
                               ? theme.success : theme.muted
                        font.family: theme.mono
                        font.pixelSize: 11
                        font.weight: 600
                    }
                    Text {
                        Layout.alignment: Qt.AlignRight
                        text: res.testKind === "lesson"
                              ? "gate " + (res.lessonPassText || "")
                              : "local only"
                        color: theme.dim
                        font.family: theme.mono
                        font.pixelSize: 9
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text {
                text: "WHAT TO FIX"
                color: theme.dim
                font.family: theme.mono
                font.pixelSize: 10
                font.letterSpacing: 1.4
            }
            Item { Layout.fillWidth: true }
            Text {
                text: "one recommendation, not a dashboard"
                color: theme.dim
                font.family: theme.sans
                font.pixelSize: 11
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 122
            Layout.maximumHeight: 122
            spacing: 12

            Repeater {
                model: screen.cards

                Rectangle {
                    id: insight
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: theme.radius > 0 ? theme.radius : 10
                    color: theme.panel
                    border.width: 1
                    border.color: insightMouse.containsMouse ? theme.accent : theme.border

                    MouseArea {
                        id: insightMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: backend.startAction(modelData.action)
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 6

                        RowLayout {
                            spacing: 8
                            Rectangle {
                                width: 6
                                height: 6
                                radius: 3
                                color: screen.kindColor(modelData.kind)
                            }
                            Text {
                                Layout.fillWidth: true
                                text: modelData.title
                                color: theme.text
                                font.family: theme.sans
                                font.pixelSize: 12
                                font.weight: 600
                                elide: Text.ElideRight
                            }
                        }
                        Text {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            text: modelData.detail
                            color: theme.muted
                            font.family: theme.sans
                            font.pixelSize: 11
                            wrapMode: Text.WordWrap
                            lineHeight: 1.2
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }
                        ActionButton {
                            label: screen.actionLabel(modelData.action)
                            kind: "quiet"
                            onClicked: backend.startAction(modelData.action)
                        }
                    }
                }
            }
        }

        Item { Layout.fillHeight: true }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            ActionButton {
                label: screen.primaryLabel()
                kind: "primary"
                onClicked: backend.continueFromResults()
            }
            ActionButton {
                label: "Try again"
                kind: "ghost"
                onClicked: backend.restart()
            }
            ActionButton {
                label: "New test"
                kind: "quiet"
                onClicked: backend.newTest()
            }
            Item { Layout.fillWidth: true }
            Text {
                text: "enter next   ·   tab again   ·   esc menu"
                color: theme.dim
                font.family: theme.mono
                font.pixelSize: 10
            }
        }
    }
}
