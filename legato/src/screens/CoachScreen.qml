import QtQuick
import QtQuick.Layouts
import "../components"

// The teacher. Plan is the 28-lesson course with an animated finger demo for the
// selected lesson; Diagnosis is what the app has learned about your hands and
// the one thing to drill next. Keyboard: ↑/↓ lessons, ←/→ stages, Enter start,
// D diagnostic (handled in Main).
Item {
    id: screen
    property var lesson: backend.curriculum.selectedLesson || ({})
    property var profile: backend.diagnosis
    property var diag: backend.diagnostic
    property var presc: backend.prescription

    function statusColor(s) {
        if (s === "mastered") return theme.accent;
        if (s === "passed") return theme.success;
        if (s === "next") return theme.accent;
        if (s === "locked") return theme.faint;
        return theme.muted;
    }
    function statusMark(s) {
        if (s === "mastered") return "★";
        if (s === "passed") return "✓";
        if (s === "locked") return "🔒";
        if (s === "next") return "›";
        return "·";
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 28
        spacing: 16

        // ---- Header + tabs -------------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            spacing: 18
            ColumnLayout {
                spacing: 3
                Layout.fillWidth: true
                Text { text: "Coach"; color: theme.text; font.family: theme.sans; font.pixelSize: 22; font.weight: Font.Bold }
                Text {
                    Layout.fillWidth: true
                    text: "No honest coach can guarantee 150 WPM — this one leaves nothing to guesswork: "
                          + (backend.curriculum.totalLessons || 29) + " lessons, measurable gates, one next action."
                    color: theme.muted; font.family: theme.sans; font.pixelSize: 12
                    wrapMode: Text.WordWrap
                }
            }
            ColumnLayout {
                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                spacing: 4
                Text {
                    Layout.alignment: Qt.AlignRight
                    text: (backend.curriculum.completedCount || 0) + " / " + (backend.curriculum.totalLessons || 28)
                    color: theme.accent; font.family: theme.mono; font.pixelSize: 20; font.weight: Font.DemiBold
                }
                SectionLabel { Layout.alignment: Qt.AlignRight; text: "lessons passed" }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Repeater {
                model: [{ t: "Plan", i: 0 }, { t: "Diagnosis", i: 1 }]
                Rectangle {
                    Layout.preferredWidth: 120
                    Layout.preferredHeight: 34
                    radius: 9
                    color: backend.coachTab === modelData.i ? theme.accent : theme.panel
                    border.width: 1
                    border.color: backend.coachTab === modelData.i ? theme.accent : theme.borderSoft
                    Text {
                        anchors.centerIn: parent
                        text: modelData.t
                        color: backend.coachTab === modelData.i ? theme.accentForeground : theme.muted
                        font.family: theme.sans; font.pixelSize: 13; font.weight: Font.DemiBold
                    }
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: backend.coachTab = modelData.i }
                }
            }
            Item { Layout.fillWidth: true }
            ActionButton {
                visible: backend.coachTab === 1
                kind: "ghost"
                label: screen.diag.done ? "Re-run diagnostic" : (screen.diag.started ? "Continue diagnostic" : "Run diagnostic")
                keyhint: "D"
                onClicked: backend.startDiagnostic()
            }
        }

        // ================= PLAN =============================================
        RowLayout {
            visible: backend.coachTab === 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 16

            // Course rail.
            Panel {
                Layout.preferredWidth: 320
                Layout.fillHeight: true
                Flickable {
                    anchors.fill: parent
                    anchors.margins: 10
                    contentHeight: railCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    ColumnLayout {
                        id: railCol
                        width: parent.width
                        spacing: 4
                        Repeater {
                            model: backend.curriculum.levels
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                property var stage: modelData
                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.topMargin: index > 0 ? 10 : 2
                                    Layout.leftMargin: 6
                                    spacing: 7
                                    Text {
                                        text: stage.number + "."
                                        color: theme.dim; font.family: theme.mono; font.pixelSize: 10
                                    }
                                    Text {
                                        text: stage.name
                                        color: stage.unlocked ? theme.text : theme.dim
                                        font.family: theme.sans; font.pixelSize: 12; font.weight: Font.DemiBold
                                    }
                                    Item { Layout.fillWidth: true }
                                    Text {
                                        text: stage.passed + "/" + stage.total
                                        color: theme.dim; font.family: theme.mono; font.pixelSize: 9
                                    }
                                }
                                Repeater {
                                    model: {
                                        var all = backend.curriculum.lessons, out = [];
                                        for (var i = 0; i < all.length; ++i)
                                            if (all[i].level === stage.number) out.push(all[i]);
                                        return out;
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 30
                                        radius: 7
                                        property bool sel: backend.curriculum.selectedIndex === modelData.index
                                        color: sel ? theme.panelHi : (rowMouse.containsMouse ? Qt.rgba(1,1,1,0.03) : "transparent")
                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 8
                                            anchors.rightMargin: 10
                                            spacing: 9
                                            Rectangle {
                                                width: 3; height: 15; radius: 2
                                                color: sel ? theme.accent : "transparent"
                                            }
                                            Text {
                                                text: screen.statusMark(modelData.status)
                                                color: screen.statusColor(modelData.status)
                                                font.family: theme.mono; font.pixelSize: 11
                                                Layout.preferredWidth: 14
                                            }
                                            Text {
                                                Layout.fillWidth: true
                                                text: modelData.title
                                                color: modelData.unlocked ? (sel ? theme.text : theme.muted) : theme.dim
                                                font.family: theme.sans; font.pixelSize: 12
                                                elide: Text.ElideRight
                                            }
                                        }
                                        MouseArea {
                                            id: rowMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: backend.curriculum.selectLesson(modelData.index)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Lesson detail.
            Panel {
                Layout.fillWidth: true
                Layout.fillHeight: true
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 20
                    spacing: 12

                    RowLayout {
                        Layout.fillWidth: true
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 3
                            SectionLabel {
                                tone: screen.lesson.unlocked === false ? theme.dim : theme.accent
                                text: (screen.lesson.unlocked === false ? "Locked · " : "")
                                      + "Stage " + (screen.lesson.level || 0) + " · " + (screen.lesson.levelName || "")
                            }
                            Text {
                                text: screen.lesson.title || "Pick a lesson"
                                color: theme.text; font.family: theme.sans; font.pixelSize: 19; font.weight: Font.Bold
                            }
                            Text {
                                Layout.fillWidth: true
                                text: screen.lesson.subtitle || ""
                                color: theme.muted; font.family: theme.sans; font.pixelSize: 12
                                wrapMode: Text.WordWrap
                            }
                        }
                        Rectangle {
                            visible: (screen.lesson.status || "") !== ""
                            width: st.implicitWidth + 18; height: 24; radius: 12
                            color: screen.lesson.status === "locked" ? theme.track
                                   : Qt.rgba(screen.statusColor(screen.lesson.status).r,
                                             screen.statusColor(screen.lesson.status).g,
                                             screen.statusColor(screen.lesson.status).b, 0.16)
                            Text {
                                id: st; anchors.centerIn: parent
                                text: (screen.lesson.status || "").toUpperCase()
                                color: screen.statusColor(screen.lesson.status)
                                font.family: theme.mono; font.pixelSize: 9; font.weight: Font.DemiBold
                            }
                        }
                    }

                    // Prose + demo side by side.
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 18

                        Flickable {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.preferredWidth: 360
                            contentWidth: width
                            contentHeight: prose.implicitHeight
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds
                            Column {
                                id: prose
                                width: parent.width
                                spacing: 11
                                Repeater {
                                    model: [
                                        { l: "Why it matters", t: screen.lesson.why || "" },
                                        { l: "How to do it", t: screen.lesson.how || "" },
                                        { l: "Watch for", t: screen.lesson.watch || "" }
                                    ]
                                    ColumnLayout {
                                        width: prose.width
                                        spacing: 3
                                        visible: modelData.t.length > 0
                                        SectionLabel { text: modelData.l }
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.t
                                            color: theme.muted; font.family: theme.sans; font.pixelSize: 13
                                            lineHeight: 1.35
                                            wrapMode: Text.WordWrap
                                        }
                                    }
                                }
                            }
                        }

                        ColumnLayout {
                            Layout.preferredWidth: 286
                            Layout.fillHeight: true
                            spacing: 10
                            Panel {
                                elevated: true
                                Layout.fillWidth: true
                                Layout.preferredHeight: 250
                                FingerCoach {
                                    anchors.fill: parent
                                    anchors.margins: 12
                                    keys: screen.lesson.demoKeys || []
                                    playing: screen.lesson.index !== undefined
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                Rectangle {
                                    Layout.fillWidth: true; height: 44; radius: 9
                                    color: theme.track; border.width: 1; border.color: theme.borderSoft
                                    ColumnLayout {
                                        anchors.centerIn: parent
                                        spacing: 0
                                        Text {
                                            Layout.alignment: Qt.AlignHCenter
                                            text: (screen.lesson.passAccuracy || 97) + "%"
                                            color: theme.text; font.family: theme.mono; font.pixelSize: 15; font.weight: Font.DemiBold
                                        }
                                        SectionLabel { Layout.alignment: Qt.AlignHCenter; text: "gate" }
                                    }
                                }
                                Rectangle {
                                    Layout.fillWidth: true; height: 44; radius: 9
                                    color: theme.track; border.width: 1; border.color: theme.borderSoft
                                    visible: (screen.lesson.aimWpm || 0) > 0
                                    ColumnLayout {
                                        anchors.centerIn: parent
                                        spacing: 0
                                        Text {
                                            Layout.alignment: Qt.AlignHCenter
                                            text: "★ " + (screen.lesson.aimWpm || 0)
                                            color: theme.warning; font.family: theme.mono; font.pixelSize: 15; font.weight: Font.DemiBold
                                        }
                                        SectionLabel { Layout.alignment: Qt.AlignHCenter; text: "star wpm" }
                                    }
                                }
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 12
                        ActionButton {
                            kind: "primary"
                            label: screen.lesson.passed === true ? "Practise again" : "Start lesson"
                            keyhint: "Enter"
                            enabledState: screen.lesson.unlocked !== false
                            onClicked: backend.startLesson(screen.lesson.index)
                        }
                        Text {
                            visible: screen.lesson.unlocked === false
                            text: screen.lesson.lockReason || ""
                            color: theme.dim; font.family: theme.sans; font.pixelSize: 11
                            Layout.alignment: Qt.AlignVCenter
                        }
                        Text {
                            visible: (screen.lesson.attempts || 0) > 0 && screen.lesson.unlocked !== false
                            text: (screen.lesson.attempts || 0) + " tries · best "
                                  + Math.round(screen.lesson.bestWpm || 0) + " wpm · "
                                  + Math.round(screen.lesson.bestAccuracy || 0) + "%"
                            color: theme.dim; font.family: theme.mono; font.pixelSize: 10
                            Layout.alignment: Qt.AlignVCenter
                        }
                        Item { Layout.fillWidth: true }
                    }
                }
            }
        }

        // ================= DIAGNOSIS ========================================
        RowLayout {
            visible: backend.coachTab === 1
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 16

            // Left: per-finger profile.
            Panel {
                Layout.preferredWidth: 360
                Layout.fillHeight: true
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 18
                    spacing: 10
                    SectionLabel { text: "Your ten fingers" }
                    Text {
                        Layout.fillWidth: true
                        text: screen.diag.done
                              ? ((screen.profile.weakestFingerName || "No finger")
                                 + " is the current limiter.")
                              : "Run the four-step diagnostic so I can hear each finger move."
                        color: theme.text; font.family: theme.sans; font.pixelSize: 13; font.weight: Font.DemiBold
                        wrapMode: Text.WordWrap
                    }
                    Flickable {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentHeight: fingerCol.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        ColumnLayout {
                            id: fingerCol
                            width: parent.width
                            spacing: 7
                            Repeater {
                                model: screen.profile.fingers || []
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8
                                    Text {
                                        Layout.preferredWidth: 78
                                        text: modelData.name
                                        color: theme.muted; font.family: theme.sans; font.pixelSize: 11
                                        elide: Text.ElideRight
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 12; radius: 6
                                        color: theme.track
                                        Rectangle {
                                            height: parent.height; radius: 6
                                            width: parent.width * Math.max(0.04, Math.min(1,
                                                   (modelData.meanMs || 0) / Math.max(1, (screen.profile.medianMs || 220) * 1.8)))
                                            color: (modelData.score || 0) > 1.3 ? theme.error
                                                   : ((modelData.score || 0) > 1.12 ? theme.warning : theme.success)
                                        }
                                    }
                                    Text {
                                        Layout.preferredWidth: 46
                                        horizontalAlignment: Text.AlignRight
                                        text: Math.round(modelData.meanMs || 0) + "ms"
                                        color: theme.dim; font.family: theme.mono; font.pixelSize: 10
                                    }
                                }
                            }
                            Text {
                                visible: (screen.profile.fingers || []).length === 0
                                text: "No finger data yet."
                                color: theme.dim; font.family: theme.sans; font.pixelSize: 12
                            }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 16
                        ColumnLayout { spacing: 0
                            Text { text: Math.round(screen.profile.accuracy || 0) + "%"; color: theme.text
                                   font.family: theme.mono; font.pixelSize: 16; font.weight: Font.DemiBold }
                            SectionLabel { text: "accuracy" } }
                        ColumnLayout { spacing: 0
                            Text { text: (screen.profile.keystrokes || 0); color: theme.text
                                   font.family: theme.mono; font.pixelSize: 16; font.weight: Font.DemiBold }
                            SectionLabel { text: "keys seen" } }
                        ColumnLayout { spacing: 0
                            Text { text: Math.round(screen.profile.medianMs || 0) + "ms"; color: theme.text
                                   font.family: theme.mono; font.pixelSize: 16; font.weight: Font.DemiBold }
                            SectionLabel { text: "median" } }
                    }
                }
            }

            // Right: prescription + ranked findings.
            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 12

                Panel {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 92
                    border.color: theme.accent
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 18
                        anchors.rightMargin: 18
                        spacing: 14
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 2
                            SectionLabel { text: "Prescription"; tone: theme.accent }
                            Text {
                                Layout.fillWidth: true
                                text: screen.presc.title || "Run the diagnostic"
                                color: theme.text; font.family: theme.sans; font.pixelSize: 15; font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }
                            Text {
                                Layout.fillWidth: true
                                text: screen.presc.detail || "Four short tests, then I name your first drill."
                                color: theme.muted; font.family: theme.sans; font.pixelSize: 11
                                wrapMode: Text.WordWrap; maximumLineCount: 2; elide: Text.ElideRight
                            }
                        }
                        ActionButton {
                            kind: "primary"
                            label: screen.presc.kind === "diagnostic" ? "Start" : "Drill it"
                            onClicked: backend.startPrescription()
                        }
                    }
                }

                // Where the mistakes actually go — intended vs. what you pressed.
                Panel {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 60
                    visible: (screen.profile.mistakePairs || []).length > 0
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14; anchors.rightMargin: 14
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        SectionLabel { text: "Your top mix-ups · intended → typed" }
                        Flow {
                            Layout.fillWidth: true
                            spacing: 7
                            Repeater {
                                model: {
                                    var m = (screen.profile.mistakePairs || []).slice();
                                    m.sort(function (a, b) { return (b.count || 0) - (a.count || 0); });
                                    return m.slice(0, 8);
                                }
                                Rectangle {
                                    width: chip.implicitWidth + 16; height: 22; radius: 11
                                    color: theme.track; border.width: 1; border.color: theme.borderSoft
                                    Text {
                                        id: chip
                                        anchors.centerIn: parent
                                        text: {
                                            var p = String(modelData.key).split(">");
                                            if (p.length !== 2) return "";
                                            var lab = function (k) { return k === " " ? "␣" : String(k).toUpperCase(); };
                                            return lab(p[0]) + " → " + lab(p[1]) + "  ×" + (modelData.count || 0);
                                        }
                                        color: theme.muted; font.family: theme.mono; font.pixelSize: 11
                                    }
                                }
                            }
                        }
                    }
                }

                SectionLabel { text: "Why you're slow — ranked" }
                Flickable {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentHeight: findCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    ColumnLayout {
                        id: findCol
                        width: parent.width
                        spacing: 10
                        Repeater {
                            model: backend.diagnoses
                            Panel {
                                Layout.fillWidth: true
                                Layout.preferredHeight: findBody.implicitHeight + 26
                                border.color: (modelData.severity || 0) >= 3 ? theme.accent : theme.borderSoft
                                ColumnLayout {
                                    id: findBody
                                    anchors.left: parent.left; anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.leftMargin: 16; anchors.rightMargin: 16
                                    spacing: 4
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8
                                        Rectangle {
                                            width: 7; height: 7; radius: 3.5
                                            color: (modelData.severity || 0) >= 3 ? theme.error
                                                   : ((modelData.severity || 0) === 2 ? theme.warning : theme.success)
                                        }
                                        Text {
                                            Layout.fillWidth: true
                                            text: modelData.title
                                            color: theme.text; font.family: theme.sans; font.pixelSize: 14; font.weight: Font.DemiBold
                                            wrapMode: Text.WordWrap
                                        }
                                        Text {
                                            text: modelData.evidence || ""
                                            color: theme.dim; font.family: theme.mono; font.pixelSize: 9
                                        }
                                    }
                                    Text {
                                        Layout.fillWidth: true
                                        text: modelData.detail
                                        color: theme.muted; font.family: theme.sans; font.pixelSize: 12
                                        wrapMode: Text.WordWrap
                                    }
                                    ActionButton {
                                        kind: "quiet"
                                        label: (modelData.action || "Drill this") + " →"
                                        onClicked: backend.startDiagnosis(index)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
