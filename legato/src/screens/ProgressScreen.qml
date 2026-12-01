import QtQuick
import QtQuick.Layouts
import "../components"

// The long view: where you are on the road to 150, how you are trending, which
// keys are strong, how often you practise, and the settings — all read-only
// except the small controls at the bottom.
Flickable {
    id: screen
    property var sum: backend.summary
    property var coach: backend.coach
    contentHeight: col.implicitHeight + 56
    boundsBehavior: Flickable.StopAtBounds
    clip: true

    ColumnLayout {
        id: col
        width: screen.width - 56
        x: 28
        y: 28
        spacing: 16

        // ---- Road to 150 ---------------------------------------------------
        Panel {
            Layout.fillWidth: true
            Layout.preferredHeight: 150
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 20
                spacing: 10
                RowLayout {
                    Layout.fillWidth: true
                    ColumnLayout {
                        spacing: 2
                        SectionLabel { text: "The road to 150"; tone: theme.accent }
                        Text {
                            text: "Level " + (coach.level || 0) + " · " + (coach.levelName || "Foundation")
                            color: theme.text; font.family: theme.sans; font.pixelSize: 17; font.weight: Font.Bold
                        }
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: "Gate · " + (coach.gate || "")
                        color: theme.muted; font.family: theme.mono; font.pixelSize: 11
                    }
                }
                RoadBar {
                    Layout.fillWidth: true
                    avg: sum.avgWpm || 0
                    best: sum.bestWpm || 0
                    level: coach.level || 0
                    levelName: coach.levelName || ""
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    Rectangle { width: 6; height: 6; radius: 3; color: theme.accent; Layout.alignment: Qt.AlignVCenter }
                    Text {
                        text: (coach.masteredCount || 0) + " / 26 keys mastered"
                        color: theme.muted; font.family: theme.mono; font.pixelSize: 11
                    }
                    Item { Layout.fillWidth: true }
                    Text {
                        visible: (coach.projection || "").length > 0
                        text: coach.projection || ""
                        color: theme.accent; font.family: theme.sans; font.pixelSize: 12; font.weight: Font.DemiBold
                    }
                }
            }
        }

        // ---- Stat tiles ----------------------------------------------------
        Panel {
            Layout.fillWidth: true
            Layout.preferredHeight: 92
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 24
                anchors.rightMargin: 24
                StatTile { label: "best wpm"; value: sum.bestWpm || 0; tone: theme.accent; Layout.fillWidth: true }
                StatTile { label: "avg · 30d"; value: sum.avgWpm || 0; Layout.fillWidth: true }
                StatTile { label: "accuracy"; value: sum.avgAccuracy || 0; decimals: 1; suffix: "%"; Layout.fillWidth: true }
                StatTile { label: "consistency"; value: sum.avgConsistency || 0; suffix: "%"; Layout.fillWidth: true }
                StatTile { label: "day streak"; value: sum.streak || 0; Layout.fillWidth: true }
                StatTile { label: "today min"; value: sum.todayMinutes || 0; Layout.fillWidth: true }
            }
        }

        // ---- How you type (technique read) --------------------------------
        Panel {
            id: techPanel
            Layout.fillWidth: true
            Layout.preferredHeight: 158
            property var tech: backend.diagnoser.technique
            RowLayout {
                anchors.fill: parent
                anchors.margins: 20
                spacing: 24

                ColumnLayout {
                    Layout.preferredWidth: 150
                    Layout.fillHeight: true
                    spacing: 2
                    SectionLabel { text: "How you type"; tone: theme.accent }
                    Item { Layout.fillHeight: true }
                    RowLayout {
                        spacing: 6
                        Text {
                            text: techPanel.tech.ready ? techPanel.tech.score : "—"
                            color: theme.text
                            font.family: theme.mono; font.pixelSize: 52; font.weight: Font.Bold
                        }
                        Text {
                            text: techPanel.tech.ready ? "/100" : ""
                            color: theme.dim; font.family: theme.mono; font.pixelSize: 16
                            Layout.alignment: Qt.AlignBottom
                            bottomPadding: 10
                        }
                    }
                    Text {
                        text: (techPanel.tech.label || "Warming up")
                        color: theme.accent; font.family: theme.sans; font.pixelSize: 14; font.weight: Font.DemiBold
                    }
                    Item { Layout.fillHeight: true }
                }

                Rectangle { Layout.preferredWidth: 1; Layout.fillHeight: true; color: theme.borderSoft }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: 12
                    Text {
                        Layout.fillWidth: true
                        text: techPanel.tech.summary || "Type a little more and I'll tell you exactly how your hands move."
                        color: theme.text; font.family: theme.sans; font.pixelSize: 13
                        wrapMode: Text.WordWrap
                    }
                    Item { Layout.fillHeight: true }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        visible: techPanel.tech.ready === true
                        Repeater {
                            model: techPanel.tech.signals || []
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2
                                RowLayout {
                                    spacing: 5
                                    Rectangle {
                                        width: 6; height: 6; radius: 3
                                        color: modelData.tone === 2 ? theme.success
                                               : (modelData.tone === 1 ? theme.muted : theme.warning)
                                    }
                                    Text {
                                        text: modelData.value
                                        color: theme.text; font.family: theme.mono; font.pixelSize: 13; font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }
                                }
                                SectionLabel { text: modelData.label }
                            }
                        }
                    }
                }
            }
        }

        // ---- Trend ---------------------------------------------------------
        Panel {
            Layout.fillWidth: true
            Layout.preferredHeight: 180
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 8
                RowLayout {
                    Layout.fillWidth: true
                    SectionLabel { text: "Daily WPM · last 60 days" }
                    Item { Layout.fillWidth: true }
                    Text {
                        text: (sum.daysSincePb !== undefined && sum.daysSincePb < 900)
                              ? ("PB " + sum.daysSincePb + " days ago") : "no PB yet"
                        color: theme.dim; font.family: theme.mono; font.pixelSize: 10
                    }
                }
                TrendChart {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    points: backend.trend
                }
            }
        }

        // ---- Heatmap + weak keys ------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 210
            spacing: 16
            Panel {
                Layout.fillWidth: true
                Layout.fillHeight: true
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 18
                    spacing: 10
                    RowLayout {
                        Layout.fillWidth: true
                        SectionLabel { text: "Keyboard heatmap · speed" }
                        Item { Layout.fillWidth: true }
                        Row {
                            spacing: 5
                            Text { text: "slow"; color: theme.dim; font.family: theme.mono; font.pixelSize: 9; anchors.verticalCenter: parent.verticalCenter }
                            Rectangle { width: 42; height: 8; radius: 4; anchors.verticalCenter: parent.verticalCenter
                                gradient: Gradient { orientation: Gradient.Horizontal
                                    GradientStop { position: 0; color: "#cc3b3b" }
                                    GradientStop { position: 0.5; color: "#f0b35f" }
                                    GradientStop { position: 1; color: "#60d788" } } }
                            Text { text: "fast"; color: theme.dim; font.family: theme.mono; font.pixelSize: 9; anchors.verticalCenter: parent.verticalCenter }
                        }
                    }
                    KeyboardMap {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.fillHeight: true
                        heat: true
                        showNumbers: true
                        stats: backend.keyStatsMap
                        keySize: 28
                    }
                }
            }
            Panel {
                Layout.preferredWidth: 260
                Layout.fillHeight: true
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 18
                    spacing: 10
                    SectionLabel { text: "Weakest keys" }
                    RowLayout {
                        spacing: 8
                        Repeater {
                            model: backend.weakKeys
                            Rectangle {
                                width: 40; height: 40; radius: 9
                                color: theme.track; border.width: 1; border.color: theme.border
                                Text { anchors.centerIn: parent; text: String(modelData).toUpperCase()
                                       color: theme.text; font.family: theme.mono; font.pixelSize: 16; font.weight: Font.DemiBold }
                            }
                        }
                        Text {
                            visible: (backend.weakKeys || []).length === 0
                            text: "Nothing stands out yet."
                            color: theme.dim; font.family: theme.sans; font.pixelSize: 12
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: (backend.weakKeys || []).length > 0
                              ? "A focused drill pulls real words around these three."
                              : "Type more and your slowest keys will surface here."
                        color: theme.muted; font.family: theme.sans; font.pixelSize: 11
                        wrapMode: Text.WordWrap
                    }
                    Item { Layout.fillHeight: true }
                    ActionButton {
                        Layout.fillWidth: true
                        kind: "ghost"
                        label: "Drill weak keys"
                        enabledState: (backend.weakKeys || []).length > 0
                        onClicked: backend.startAction("drill", backend.weakKeys)
                    }
                }
            }
        }

        // ---- Calendar + PB book -------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 190
            spacing: 16
            Panel {
                Layout.fillWidth: true
                Layout.fillHeight: true
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 18
                    spacing: 12
                    SectionLabel { text: "Practice · last 12 weeks" }
                    PracticeCalendar {
                        Layout.alignment: Qt.AlignHCenter
                        minutesByDate: backend.calendarMap
                    }
                    Item { Layout.fillHeight: true }
                }
            }
            Panel {
                Layout.preferredWidth: 300
                Layout.fillHeight: true
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 18
                    spacing: 8
                    SectionLabel { text: "Personal bests" }
                    Flickable {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        contentHeight: pbCol.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        ColumnLayout {
                            id: pbCol
                            width: parent.width
                            spacing: 6
                            Repeater {
                                model: backend.personalBests
                                RowLayout {
                                    Layout.fillWidth: true
                                    Text { text: modelData.modeKey; color: theme.muted; font.family: theme.mono; font.pixelSize: 11; Layout.fillWidth: true }
                                    Text { text: Math.round(modelData.wpm) + " wpm"; color: theme.accent
                                           font.family: theme.mono; font.pixelSize: 12; font.weight: Font.DemiBold }
                                }
                            }
                            Text {
                                visible: (backend.personalBests || []).length === 0
                                text: "No records yet — your bests collect here."
                                color: theme.dim; font.family: theme.sans; font.pixelSize: 12
                            }
                        }
                    }
                }
            }
        }

        // ---- Recent runs ---------------------------------------------------
        Panel {
            Layout.fillWidth: true
            Layout.preferredHeight: 160
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 8
                SectionLabel { text: "Recent runs" }
                Flickable {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentHeight: recCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    ColumnLayout {
                        id: recCol
                        width: parent.width
                        spacing: 4
                        Repeater {
                            model: backend.recent
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 12
                                Text { text: (modelData.modeKey || ""); color: theme.muted
                                       font.family: theme.mono; font.pixelSize: 11; Layout.preferredWidth: 120 }
                                Text { text: Math.round(modelData.wpm) + " wpm"; color: theme.text
                                       font.family: theme.mono; font.pixelSize: 11; Layout.preferredWidth: 80 }
                                Text { text: Math.round(modelData.accuracy) + "%"; color: theme.muted
                                       font.family: theme.mono; font.pixelSize: 11; Layout.preferredWidth: 60 }
                                Text { visible: modelData.pb === true; text: "PB"; color: theme.accent
                                       font.family: theme.mono; font.pixelSize: 10; font.weight: Font.DemiBold }
                                Item { Layout.fillWidth: true }
                                Text { text: (modelData.date || "").substring(0, 10); color: theme.dim
                                       font.family: theme.mono; font.pixelSize: 10 }
                            }
                        }
                        Text {
                            visible: (backend.recent || []).length === 0
                            text: "No runs recorded yet."
                            color: theme.dim; font.family: theme.sans; font.pixelSize: 12
                        }
                    }
                }
            }
        }

        // ---- Settings ------------------------------------------------------
        Panel {
            Layout.fillWidth: true
            Layout.preferredHeight: 214
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 12
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10
                    SectionLabel { text: "Daily goal"; Layout.alignment: Qt.AlignVCenter }
                    Repeater {
                        model: [15, 25, 45, 60]
                        Pill {
                            text: modelData + " min"
                            selected: backend.dailyGoal === modelData
                            subtle: backend.dailyGoal !== modelData
                            onActivated: backend.dailyGoal = modelData
                        }
                    }
                    Item { Layout.fillWidth: true }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 7
                    SectionLabel { text: "Content"; Layout.alignment: Qt.AlignVCenter }
                    Repeater {
                        model: [{ t: "text", l: "plain text" }, { t: "punctuation", l: "punctuation" },
                                { t: "numbers", l: "numbers" }, { t: "symbols", l: "symbols" },
                                { t: "code", l: "code" }]
                        Pill {
                            text: modelData.l
                            selected: backend.contentType === modelData.t
                            subtle: backend.contentType !== modelData.t
                            onActivated: { backend.contentType = modelData.t; backend.newTest() }
                        }
                    }
                    Item { Layout.fillWidth: true }
                }
                Flow {
                    Layout.fillWidth: true
                    spacing: 7
                    Pill { text: "pace caret"; selected: backend.paceCaret; subtle: !backend.paceCaret
                           onActivated: backend.paceCaret = !backend.paceCaret }
                    Pill { text: "live keyboard"; selected: backend.liveKeyboard; subtle: !backend.liveKeyboard
                           onActivated: backend.liveKeyboard = !backend.liveKeyboard }
                    Pill { text: "stop on error"; selected: backend.stopOnError; subtle: !backend.stopOnError
                           onActivated: backend.stopOnError = !backend.stopOnError }
                    Pill { text: "confidence · no ⌫"; selected: backend.confidenceMode; subtle: !backend.confidenceMode
                           onActivated: backend.confidenceMode = !backend.confidenceMode }
                    Pill { text: "break reminders"; selected: backend.breakReminders; subtle: !backend.breakReminders
                           onActivated: backend.breakReminders = !backend.breakReminders }
                    Pill { text: "reduce motion"; selected: backend.reduceMotion; subtle: !backend.reduceMotion
                           onActivated: backend.reduceMotion = !backend.reduceMotion }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    Text {
                        text: "Local only · " + backend.storagePath
                        color: theme.dim; font.family: theme.mono; font.pixelSize: 10
                        elide: Text.ElideMiddle; Layout.fillWidth: true
                    }
                    ActionButton { kind: "ghost"; label: "Export JSON"; keyhint: "Ctrl+E"; onClicked: backend.exportData() }
                    ActionButton { kind: "ghost"; label: "Reset history"; onClicked: backend.resetProgress() }
                }
            }
        }
    }
}
