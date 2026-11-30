import QtQuick
import QtQuick.Layouts
import "../components"
import Legato 1.0

Item {
    id: screen
    signal requestFocus()

    function clock(seconds) {
        var safe = Math.max(0, Math.round(seconds));
        var minutes = Math.floor(safe / 60);
        var rest = safe % 60;
        return minutes + ":" + (rest < 10 ? "0" : "") + rest;
    }

    function actionLabel(action) {
        switch (action) {
        case "baseline": return "Take baseline";
        case "drill": return "Start drill";
        case "chunks": return "Chunk drill";
        case "accuracy": return "Accuracy set";
        case "burst": return "Speed bursts";
        case "endurance": return "Endurance";
        case "test60": return "60s test";
        case "review": return "Review";
        default: return "Start";
        }
    }

    ColumnLayout {
        width: Math.min(parent.width - 80, 1000)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: 10
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 18
        spacing: 0

        // Mode selector when idle, live numbers when the clock is moving.
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 44

            Row {
                anchors.centerIn: parent
                spacing: 7
                visible: backend.testKind === "test" && !backend.running && backend.status !== "paused"

                Text {
                    height: 30
                    text: "time"
                    color: theme.dim
                    font.family: theme.mono
                    font.pixelSize: 11
                    verticalAlignment: Text.AlignVCenter
                }
                Repeater {
                    model: [15, 30, 60, 120]
                    ChoicePill {
                        label: modelData + "s"
                        selected: backend.mode === "time" && backend.duration === modelData
                        onClicked: {
                            backend.mode = "time";
                            backend.duration = modelData;
                        }
                    }
                }
                Item { width: 12; height: 1 }
                Text {
                    height: 30
                    text: "words"
                    color: theme.dim
                    font.family: theme.mono
                    font.pixelSize: 11
                    verticalAlignment: Text.AlignVCenter
                }
                Repeater {
                    model: [10, 25, 50]
                    ChoicePill {
                        label: String(modelData)
                        selected: backend.mode === "words" && backend.wordCount === modelData
                        onClicked: {
                            backend.mode = "words";
                            backend.wordCount = modelData;
                        }
                    }
                }
                Item { width: 12; height: 1 }
                ChoicePill {
                    label: "punct"
                    selected: backend.punctuation
                    onClicked: backend.punctuation = !backend.punctuation
                }
                ChoicePill {
                    label: "nums"
                    selected: backend.numbers
                    onClicked: backend.numbers = !backend.numbers
                }
            }

            Row {
                anchors.centerIn: parent
                spacing: 22
                visible: backend.running || backend.status === "paused"

                Text {
                    height: 34
                    text: backend.status === "paused" ? "paused" : screen.clock(backend.elapsedSeconds)
                    color: backend.status === "paused" ? theme.muted : theme.dim
                    font.family: theme.mono
                    font.pixelSize: 12
                    verticalAlignment: Text.AlignVCenter
                }
                Text {
                    height: 34
                    text: Math.round(backend.liveWpm)
                    color: theme.text
                    font.family: theme.mono
                    font.pixelSize: 24
                    font.weight: 600
                    verticalAlignment: Text.AlignVCenter
                }
                Text {
                    height: 34
                    text: "wpm"
                    color: theme.dim
                    font.family: theme.mono
                    font.pixelSize: 10
                    verticalAlignment: Text.AlignVCenter
                }
                Text {
                    height: 34
                    text: Math.round(backend.liveAccuracy) + "%"
                    color: theme.muted
                    font.family: theme.mono
                    font.pixelSize: 12
                    verticalAlignment: Text.AlignVCenter
                }
                Text {
                    height: 34
                    text: backend.modeLabel
                    color: theme.dim
                    font.family: theme.mono
                    font.pixelSize: 11
                    verticalAlignment: Text.AlignVCenter
                }
            }

            Row {
                anchors.centerIn: parent
                spacing: 10
                visible: backend.testKind !== "test" && backend.testKind !== "lesson"
                         && backend.testKind !== "diagnostic" && !backend.running

                Text {
                    text: backend.modeLabel.toUpperCase()
                    color: theme.accent
                    font.family: theme.mono
                    font.pixelSize: 10
                    font.letterSpacing: 1.4
                }
                ActionButton {
                    label: "standard test"
                    kind: "quiet"
                    onClicked: backend.newTest()
                }
            }
        }

        Item { Layout.preferredHeight: 18 }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            visible: backend.testKind === "lesson" || backend.testKind === "diagnostic"
            radius: 8
            color: "#17171d"
            border.width: 1
            border.color: theme.border

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 12
                spacing: 12

                Text {
                    text: backend.testKind === "lesson" ? "LESSON" : "DIAGNOSTIC"
                    color: theme.accent
                    font.family: theme.mono
                    font.pixelSize: 9
                    font.letterSpacing: 1.2
                }
                Text {
                    Layout.fillWidth: true
                    text: backend.testKind === "lesson"
                          ? (backend.lessonLive.title || backend.modeLabel)
                          : backend.modeLabel
                    color: theme.text
                    font.family: theme.sans
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }
                Text {
                    visible: backend.testKind === "lesson"
                    text: backend.lessonLive.passText || ""
                    color: theme.dim
                    font.family: theme.mono
                    font.pixelSize: 9
                }
                Rectangle {
                    visible: backend.testKind === "lesson" && backend.running
                    width: 28
                    height: 28
                    radius: 6
                    color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.16)
                    border.width: 1
                    border.color: theme.accent
                    Text {
                        anchors.centerIn: parent
                        text: backend.lessonLive.display === "space"
                              ? "␣" : (backend.lessonLive.display || "")
                        color: theme.text
                        font.family: theme.mono
                        font.pixelSize: 13
                        font.weight: 600
                    }
                }
                Text {
                    visible: backend.testKind === "lesson" && backend.running
                    text: backend.lessonLive.fingerName || ""
                    color: theme.muted
                    font.family: theme.mono
                    font.pixelSize: 9
                }
            }
        }

        TypingView {
            id: typingView
            Layout.fillWidth: true
            Layout.preferredHeight: 220
            source: backend.engine
            accent: theme.accent
            textColor: theme.text
            dimColor: theme.dim
            errorColor: theme.error
            fontFamily: theme.mono
            fontSize: 28

            MouseArea {
                anchors.fill: parent
                onClicked: screen.requestFocus()
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 34

            Rectangle {
                width: 220
                height: 3
                radius: 2
                anchors.centerIn: parent
                color: theme.border
                Rectangle {
                    width: parent.width * backend.progress
                    height: parent.height
                    radius: 2
                    color: theme.accent
                    Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                }
            }

            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: backend.mode === "time"
                      ? screen.clock(backend.remainingSeconds) + " left"
                      : "word " + (backend.wordIndex + 1)
                color: theme.dim
                font.family: theme.mono
                font.pixelSize: 10
                visible: backend.testKind === "test"
            }
        }

        Item { Layout.fillHeight: true }

        // One recommendation, never a menu of advice.
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 94
            radius: theme.radius > 0 ? theme.radius : 12
            color: theme.panel
            border.width: 1
            border.color: theme.border
            visible: !backend.running && backend.testKind === "test"

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 20
                anchors.rightMargin: 16
                spacing: 18

                Rectangle {
                    width: 4
                    Layout.fillHeight: true
                    Layout.topMargin: 18
                    Layout.bottomMargin: 18
                    radius: 2
                    color: theme.accent
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 5
                    Text {
                        text: "NEXT  ·  " + (backend.recommendation.title || "Take a baseline").toUpperCase()
                        color: theme.accent
                        font.family: theme.mono
                        font.pixelSize: 10
                        font.letterSpacing: 1.2
                    }
                    Text {
                        Layout.fillWidth: true
                        text: backend.recommendation.detail || "A 60-second test gives us the starting point."
                        color: theme.muted
                        font.family: theme.sans
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                }

                ColumnLayout {
                    spacing: 3
                    Text {
                        Layout.alignment: Qt.AlignRight
                        text: backend.recommendation.minutes ? backend.recommendation.minutes + " min" : ""
                        color: theme.dim
                        font.family: theme.mono
                        font.pixelSize: 10
                    }
                    ActionButton {
                        label: screen.actionLabel(backend.recommendation.action)
                        kind: "primary"
                        onClicked: backend.applyRecommendation()
                    }
                }
            }
        }

        Item { Layout.preferredHeight: 12 }

        RowLayout {
            Layout.fillWidth: true
            spacing: 14
            Text {
                text: "tab restart"
                color: theme.dim
                font.family: theme.mono
                font.pixelSize: 10
            }
            Text {
                text: "esc menu"
                color: theme.dim
                font.family: theme.mono
                font.pixelSize: 10
            }
            Text {
                text: "f1 help"
                color: theme.dim
                font.family: theme.mono
                font.pixelSize: 10
            }
            Item { Layout.fillWidth: true }
            Text {
                text: "accuracy gate 97%"
                color: theme.dim
                font.family: theme.mono
                font.pixelSize: 10
            }
        }
    }
}
