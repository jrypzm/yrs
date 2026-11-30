import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"

// The visible teacher: a course on the left, one lesson at a time on the
// right, and a diagnosis built from the user's own typing. Nothing here asks
// the user to interpret a dashboard; it names the bottleneck and hands them
// the next drill.
Item {
    id: screen
    property int tab: backend.coachTab
    readonly property var curriculum: backend.curriculum
    readonly property var lesson: backend.curriculum.selectedLesson || ({})
    readonly property var profile: backend.diagnosis

    function statusColor(status) {
        switch (status) {
        case "mastered": return theme.success;
        case "passed": return theme.success;
        case "next": return theme.accent;
        case "open": return theme.muted;
        default: return theme.dim;
        }
    }

    function statusMark(status) {
        switch (status) {
        case "mastered": return "★";
        case "passed": return "✓";
        case "next": return "→";
        case "open": return "·";
        default: return "○";
        }
    }

    function startSelected() {
        if (lesson.index === undefined || lesson.index === null)
            return;
        backend.startLesson(lesson.index);
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 32
        anchors.rightMargin: 32
        anchors.topMargin: 14
        anchors.bottomMargin: 16
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Text {
                text: "Coach"
                color: theme.text
                font.family: theme.sans
                font.pixelSize: 20
                font.weight: 600
            }
            Text {
                text: (backend.curriculum.completedCount || 0) + " of "
                      + (backend.curriculum.totalLessons || 0) + " lessons passed"
                color: theme.dim
                font.family: theme.mono
                font.pixelSize: 10
            }

            Item { Layout.fillWidth: true }

            Rectangle {
                width: 190
                height: 32
                radius: 8
                color: "transparent"
                border.width: 1
                border.color: theme.border

                Row {
                    anchors.fill: parent
                    anchors.margins: 2
                    spacing: 2
                    Rectangle {
                        width: 92
                        height: parent.height
                        radius: 6
                        color: screen.tab === 0 ? theme.accent : "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: "Plan"
                            color: screen.tab === 0 ? theme.accentForeground : theme.muted
                            font.family: theme.sans
                            font.pixelSize: 11
                            font.weight: 600
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: backend.coachTab = 0 }
                    }
                    Rectangle {
                        width: 92
                        height: parent.height
                        radius: 6
                        color: screen.tab === 1 ? theme.accent : "transparent"
                        Text {
                            anchors.centerIn: parent
                            text: "Diagnosis"
                            color: screen.tab === 1 ? theme.accentForeground : theme.muted
                            font.family: theme.sans
                            font.pixelSize: 11
                            font.weight: 600
                        }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: backend.coachTab = 1 }
                    }
                }
            }

            ActionButton {
                label: "Recommended"
                kind: "quiet"
                onClicked: {
                    backend.curriculum.selectRecommended();
                    backend.showCoach();
                }
            }
        }

        // ---------------------------------------------------------------- plan
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 14
            visible: screen.tab === 0

            Rectangle {
                Layout.preferredWidth: 326
                Layout.fillHeight: true
                radius: theme.radius > 0 ? theme.radius : 12
                color: theme.panel
                border.width: 1
                border.color: theme.border

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 3
                        Repeater {
                            model: backend.curriculum.levels
                            Rectangle {
                                Layout.fillWidth: true
                                height: 30
                                radius: 6
                                color: modelData.number === backend.curriculum.selectedLevel
                                       ? theme.accent
                                       : (modelData.unlocked === false ? "transparent" : "#191920")
                                border.width: 1
                                border.color: modelData.number === backend.curriculum.selectedLevel
                                              ? theme.accent : theme.border
                                opacity: modelData.unlocked === false ? 0.4 : 1
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.number
                                    color: modelData.number === backend.curriculum.selectedLevel
                                           ? theme.accentForeground : theme.muted
                                    font.family: theme.mono
                                    font.pixelSize: 11
                                    font.weight: 600
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: backend.curriculum.selectLevel(modelData.number)
                                }
                            }
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: {
                            var found = null;
                            var levels = backend.curriculum.levels;
                            for (var i = 0; i < levels.length; ++i)
                                if (levels[i].number === backend.curriculum.selectedLevel)
                                    found = levels[i];
                            return found ? found.name + " · " + found.tagline : "";
                        }
                        color: theme.text
                        font.family: theme.sans
                        font.pixelSize: 12
                        font.weight: 600
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: {
                            var found = null;
                            var levels = backend.curriculum.levels;
                            for (var i = 0; i < levels.length; ++i)
                                if (levels[i].number === backend.curriculum.selectedLevel)
                                    found = levels[i];
                            return found ? found.description : "";
                        }
                        color: theme.dim
                        font.family: theme.sans
                        font.pixelSize: 10
                        wrapMode: Text.WordWrap
                        lineHeight: 1.25
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }

                    Rectangle { Layout.fillWidth: true; height: 1; color: theme.border; opacity: 0.7 }

                    ListView {
                        id: lessonList
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 3
                        model: {
                            var out = [];
                            var all = backend.curriculum.lessons;
                            for (var i = 0; i < all.length; ++i)
                                if (all[i].level === backend.curriculum.selectedLevel)
                                    out.push(all[i]);
                            return out;
                        }

                        delegate: Rectangle {
                            width: lessonList.width
                            height: 52
                            radius: 7
                            color: backend.curriculum.selectedIndex === modelData.index
                                   ? "#202028" : "transparent"
                            border.width: 1
                            border.color: backend.curriculum.selectedIndex === modelData.index
                                          ? theme.accent : "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 9
                                anchors.rightMargin: 9
                                spacing: 8
                                Text {
                                    text: screen.statusMark(modelData.status)
                                    color: screen.statusColor(modelData.status)
                                    font.family: theme.mono
                                    font.pixelSize: 12
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 1
                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.title
                                        color: modelData.unlocked ? theme.text : theme.dim
                                        font.family: theme.sans
                                        font.pixelSize: 12
                                        font.weight: modelData.status === "next" ? 600 : 400
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.passText
                                        color: theme.dim
                                        font.family: theme.mono
                                        font.pixelSize: 9
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: backend.curriculum.selectLesson(modelData.index)
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        ActionButton {
                            label: "↑↓ lessons"
                            kind: "quiet"
                            onClicked: backend.curriculum.stepLesson(1)
                        }
                        ActionButton {
                            label: "←→ stages"
                            kind: "quiet"
                            onClicked: backend.curriculum.stepLevel(1)
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: theme.radius > 0 ? theme.radius : 12
                color: theme.panel
                border.width: 1
                border.color: theme.border

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 18
                    spacing: 10

                    ScrollView {
                        id: detailScroll
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                        ColumnLayout {
                            width: Math.max(360, detailScroll.availableWidth)
                            spacing: 11

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            Text {
                                text: lesson.unlocked === false
                                      ? "LOCKED · LEVEL " + (lesson.level || 0)
                                      : "LEVEL " + (lesson.level || 0) + " · " + (lesson.levelName || "")
                                color: lesson.unlocked === false ? theme.dim : theme.accent
                                font.family: theme.mono
                                font.pixelSize: 9
                                font.letterSpacing: 1.2
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: lesson.status || ""
                                color: screen.statusColor(lesson.status)
                                font.family: theme.mono
                                font.pixelSize: 9
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: lesson.title || "Pick a lesson"
                            color: theme.text
                            font.family: theme.sans
                            font.pixelSize: 23
                            font.weight: 600
                            wrapMode: Text.WordWrap
                        }

                        Text {
                            Layout.fillWidth: true
                            text: lesson.subtitle || ""
                            color: theme.muted
                            font.family: theme.sans
                            font.pixelSize: 12
                            wrapMode: Text.WordWrap
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 1
                            color: theme.border
                            opacity: 0.7
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "WHY"
                            color: theme.accent
                            font.family: theme.mono
                            font.pixelSize: 9
                            font.letterSpacing: 1.3
                        }
                        Text {
                            Layout.fillWidth: true
                            text: lesson.why || ""
                            color: theme.muted
                            font.family: theme.sans
                            font.pixelSize: 12
                            lineHeight: 1.32
                            wrapMode: Text.WordWrap
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "HOW"
                            color: theme.accent
                            font.family: theme.mono
                            font.pixelSize: 9
                            font.letterSpacing: 1.3
                        }
                        Text {
                            Layout.fillWidth: true
                            text: lesson.how || ""
                            color: theme.text
                            font.family: theme.sans
                            font.pixelSize: 12
                            lineHeight: 1.32
                            wrapMode: Text.WordWrap
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "WATCH FOR"
                            color: theme.accent
                            font.family: theme.mono
                            font.pixelSize: 9
                            font.letterSpacing: 1.3
                        }
                        Text {
                            Layout.fillWidth: true
                            text: lesson.watch || ""
                            color: theme.muted
                            font.family: theme.sans
                            font.pixelSize: 11
                            lineHeight: 1.28
                            wrapMode: Text.WordWrap
                        }

                        FingerCoach {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 224
                            keys: lesson.demoKeys || []
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 56
                            radius: 8
                            color: "#1a1a21"
                            border.width: 1
                            border.color: theme.border

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 14
                                spacing: 18
                                ColumnLayout {
                                    spacing: 2
                                    Text {
                                        text: "PASS"
                                        color: theme.dim
                                        font.family: theme.mono
                                        font.pixelSize: 8
                                        font.letterSpacing: 1.2
                                    }
                                    Text {
                                        text: lesson.passText || ""
                                        color: theme.text
                                        font.family: theme.mono
                                        font.pixelSize: 10
                                    }
                                }
                                ColumnLayout {
                                    spacing: 2
                                    visible: (lesson.aimWpm || 0) > 0
                                    Text {
                                        text: "STAR TARGET"
                                        color: theme.dim
                                        font.family: theme.mono
                                        font.pixelSize: 8
                                        font.letterSpacing: 1.2
                                    }
                                    Text {
                                        text: (lesson.aimWpm || 0) + " WPM"
                                        color: theme.accent
                                        font.family: theme.mono
                                        font.pixelSize: 10
                                    }
                                }
                                Item { Layout.fillWidth: true }
                                ColumnLayout {
                                    spacing: 2
                                    Text {
                                        text: "HISTORY"
                                        color: theme.dim
                                        font.family: theme.mono
                                        font.pixelSize: 8
                                        font.letterSpacing: 1.2
                                    }
                                    Text {
                                        text: (lesson.attempts || 0) > 0
                                              ? Math.round(lesson.bestWpm || 0) + " wpm · "
                                                + Math.round(lesson.bestAccuracy || 0) + "% · "
                                                + (lesson.attempts || 0) + " tries"
                                              : "not attempted"
                                        color: theme.muted
                                        font.family: theme.mono
                                        font.pixelSize: 10
                                    }
                                }
                            }
                        }

                        }
                    }

                    Rectangle { Layout.fillWidth: true; height: 1; color: theme.border; opacity: 0.7 }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        ActionButton {
                            label: lesson.passed === true ? "Practise again" : "Start lesson"
                            kind: "primary"
                            enabled: lesson.unlocked !== false
                            onClicked: screen.startSelected()
                        }
                        ActionButton {
                            label: "Next lesson"
                            kind: "ghost"
                            onClicked: backend.nextLesson()
                        }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: lesson.unlocked === false ? (lesson.lockReason || "") : "enter starts · tab restarts"
                            color: theme.dim
                            font.family: theme.mono
                            font.pixelSize: 9
                        }
                    }
                }
            }
        }

        // ----------------------------------------------------------- diagnosis
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 14
            visible: screen.tab === 1

            Rectangle {
                Layout.preferredWidth: 312
                Layout.fillHeight: true
                radius: theme.radius > 0 ? theme.radius : 12
                color: theme.panel
                border.width: 1
                border.color: theme.border

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 10

                    Text {
                        text: "WHAT I SEE"
                        color: theme.accent
                        font.family: theme.mono
                        font.pixelSize: 9
                        font.letterSpacing: 1.3
                    }

                    Text {
                        Layout.fillWidth: true
                        text: backend.diagnostic.done
                              ? (profile.weakestFingerName
                                 ? profile.weakestFingerName + " is the current limiter."
                                 : "No single finger is dominating.")
                              : "I need to see your hands move."
                        color: theme.text
                        font.family: theme.sans
                        font.pixelSize: 16
                        font.weight: 600
                        wrapMode: Text.WordWrap
                    }

                    Text {
                        Layout.fillWidth: true
                        text: backend.diagnostic.done
                              ? "Built from " + (profile.tests || 0) + " tests, "
                                + (profile.keystrokes || 0) + " keystrokes and "
                                + ((profile.mistakePairs || []).length) + " wrong-key pairs."
                              : "Four short tests tell me which finger is slow, which reaches fail, and whether accuracy or speed is the real limiter. About two minutes."
                        color: theme.muted
                        font.family: theme.sans
                        font.pixelSize: 11
                        lineHeight: 1.3
                        wrapMode: Text.WordWrap
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        MetricCard {
                            Layout.fillWidth: true
                            compact: true
                            label: "Accuracy"
                            value: Math.round(profile.accuracy || 0) + "%"
                            sub: (profile.keystrokes || 0) + " keys seen"
                        }
                        MetricCard {
                            Layout.fillWidth: true
                            compact: true
                            label: "Median"
                            value: Math.round(profile.medianMs || 0) + "ms"
                            sub: "per key"
                        }
                    }

                    Rectangle { Layout.fillWidth: true; height: 1; color: theme.border; opacity: 0.7 }

                    Text {
                        Layout.fillWidth: true
                        text: "PRESCRIPTION"
                        color: theme.dim
                        font.family: theme.mono
                        font.pixelSize: 9
                        font.letterSpacing: 1.3
                    }

                    Text {
                        Layout.fillWidth: true
                        text: backend.prescription.title || "Run the diagnostic"
                        color: theme.text
                        font.family: theme.sans
                        font.pixelSize: 13
                        font.weight: 600
                        wrapMode: Text.WordWrap
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        text: backend.prescription.detail || "Then I will name the first drill."
                        color: theme.muted
                        font.family: theme.sans
                        font.pixelSize: 11
                        lineHeight: 1.3
                        wrapMode: Text.WordWrap
                        verticalAlignment: Text.AlignTop
                    }

                    ActionButton {
                        Layout.fillWidth: true
                        label: backend.diagnostic.done ? "Start prescription" : "Run diagnostic"
                        kind: "primary"
                        onClicked: backend.startPrescription()
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "diagnostic " + (backend.diagnostic.done ? "complete" : "not complete")
                        color: theme.dim
                        font.family: theme.mono
                        font.pixelSize: 9
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: theme.radius > 0 ? theme.radius : 12
                color: theme.panel
                border.width: 1
                border.color: theme.border

                ScrollView {
                    id: diagnosisScroll
                    anchors.fill: parent
                    anchors.margins: 18
                    clip: true
                    ScrollBar.horizontal.policy: ScrollBar.AlwaysOff

                    ColumnLayout {
                        width: Math.max(340, diagnosisScroll.availableWidth)
                        spacing: 10

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: "DIAGNOSIS"
                                color: theme.accent
                                font.family: theme.mono
                                font.pixelSize: 9
                                font.letterSpacing: 1.3
                            }
                            Item { Layout.fillWidth: true }
                            Text {
                                text: "ranked by what costs you most"
                                color: theme.dim
                                font.family: theme.sans
                                font.pixelSize: 10
                            }
                        }

                        Repeater {
                            model: backend.diagnoses

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: Math.max(96, diagnoseColumn.implicitHeight + 28)
                                radius: 9
                                color: "#1a1a21"
                                border.width: 1
                                border.color: modelData.severity >= 3 ? theme.accent : theme.border

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 14
                                    spacing: 12

                                    ColumnLayout {
                                        id: diagnoseColumn
                                        Layout.fillWidth: true
                                        spacing: 4
                                        RowLayout {
                                            spacing: 7
                                            Rectangle {
                                                width: 6
                                                height: 6
                                                radius: 3
                                                color: modelData.severity >= 3 ? theme.error
                                                     : modelData.severity === 2 ? theme.accent : theme.success
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.title
                                                color: theme.text
                                                font.family: theme.sans
                                                font.pixelSize: 13
                                                font.weight: 600
                                                elide: Text.ElideRight
                                            }
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.detail
                                            color: theme.muted
                                            font.family: theme.sans
                                            font.pixelSize: 11
                                            lineHeight: 1.28
                                            wrapMode: Text.WordWrap
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.evidence
                                            color: theme.dim
                                            font.family: theme.mono
                                            font.pixelSize: 9
                                            elide: Text.ElideRight
                                        }
                                    }

                                    ActionButton {
                                        label: modelData.kind === "diagnostic" ? "Run" : "Practise"
                                        kind: modelData.severity >= 3 ? "primary" : "ghost"
                                        onClicked: backend.startDiagnosis(index)
                                    }
                                }
                            }
                        }

                        Item { Layout.preferredHeight: 4 }

                        Text {
                            Layout.fillWidth: true
                            text: "FINGER PROFILE"
                            color: theme.accent
                            font.family: theme.mono
                            font.pixelSize: 9
                            font.letterSpacing: 1.3
                        }

                        Repeater {
                            model: profile.fingers || []

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10
                                Text {
                                    Layout.preferredWidth: 92
                                    text: modelData.name
                                    color: modelData.score > 1.15 ? theme.text : theme.muted
                                    font.family: theme.sans
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }
                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 5
                                    radius: 3
                                    color: "#24242c"
                                    Rectangle {
                                        width: parent.width * Math.max(0.03, Math.min(1, (modelData.meanMs || 0) / Math.max(1, (profile.medianMs || 220) * 1.8)))
                                        height: parent.height
                                        radius: 3
                                        color: modelData.score > 1.15 ? theme.error
                                             : modelData.score > 0.98 ? theme.accent : theme.success
                                    }
                                }
                                Text {
                                    Layout.preferredWidth: 106
                                    text: Math.round(modelData.meanMs || 0) + "ms · "
                                          + Math.round(modelData.accuracy || 0) + "% · "
                                          + (modelData.keys || "")
                                    color: theme.dim
                                    font.family: theme.mono
                                    font.pixelSize: 9
                                    elide: Text.ElideRight
                                }
                            }
                        }

                        Text {
                            visible: (profile.fingers || []).length === 0
                            Layout.fillWidth: true
                            text: "No finger data yet. Type a test and this fills in."
                            color: theme.dim
                            font.family: theme.sans
                            font.pixelSize: 11
                        }
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 16
            Text {
                text: screen.tab === 0 ? "↑↓ lesson" : "diagnosis is local and private"
                color: theme.dim
                font.family: theme.mono
                font.pixelSize: 9
            }
            Text {
                text: screen.tab === 0 ? "←→ stage" : ""
                color: theme.dim
                font.family: theme.mono
                font.pixelSize: 9
            }
            Text {
                text: screen.tab === 0 ? "enter start" : "nothing leaves this machine"
                color: theme.dim
                font.family: theme.mono
                font.pixelSize: 9
            }
            Item { Layout.fillWidth: true }
            Text {
                text: "the 150 WPM path is a best effort, not a promise"
                color: theme.dim
                font.family: theme.sans
                font.pixelSize: 9
            }
        }
    }
}
