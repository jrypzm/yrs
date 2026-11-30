import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../components"

Item {
    id: screen

    property var summary: backend.summary
    property var coach: backend.coach
    property var trend: backend.trend
    property var recent: backend.recent
    property var records: backend.personalBests
    property var keys: backend.keyStatsMap
    property var weak: backend.weakKeys
    property bool confirmReset: false
    property color accentColor: theme.accent

    function number(value, digits) {
        var n = Number(value);
        if (!isFinite(n))
            n = 0;
        return n.toFixed(digits);
    }

    function cellColor(minutes) {
        var m = Number(minutes);
        if (!isFinite(m) || m <= 0)
            return theme.panel;
        var amount = Math.min(0.85, 0.16 + m / 45);
        return Qt.rgba(screen.accentColor.r, screen.accentColor.g, screen.accentColor.b, amount);
    }

    function dayOffsetDate(index) {
        var date = new Date();
        date.setDate(date.getDate() - (83 - index));
        return Qt.formatDate(date, "yyyy-MM-dd");
    }

    function dayMinutes(index) {
        return Number(backend.calendarMap[screen.dayOffsetDate(index)] || 0);
    }

    function shortDate(iso) {
        if (!iso)
            return "";
        return iso.substring(5, 10);
    }

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: content.implicitHeight + 44
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        ColumnLayout {
            id: content
            width: Math.min(flick.width - 96, 1040)
            x: (flick.width - width) / 2
            y: 10
            spacing: 16

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                ColumnLayout {
                    spacing: 4
                    Text {
                        text: "ROAD TO 150"
                        color: theme.dim
                        font.family: theme.mono
                        font.pixelSize: 10
                        font.letterSpacing: 1.5
                    }
                    RowLayout {
                        spacing: 10
                        Text {
                            text: screen.number(coach.avgWpm, 0)
                            color: theme.text
                            font.family: theme.mono
                            font.pixelSize: 46
                            font.weight: 600
                        }
                        ColumnLayout {
                            spacing: 1
                            Text { text: "WPM average"; color: theme.muted; font.family: theme.sans; font.pixelSize: 11 }
                            Text { text: "level " + (coach.levelName || "Foundation"); color: theme.accent; font.family: theme.mono; font.pixelSize: 10 }
                        }
                    }
                    Text {
                        text: coach.gate ? "next gate: " + coach.gate : "take a test to set the first gate"
                        color: theme.muted
                        font.family: theme.sans
                        font.pixelSize: 12
                    }
                }

                Item { Layout.fillWidth: true }

                ColumnLayout {
                    spacing: 2
                    Text {
                        Layout.alignment: Qt.AlignRight
                        text: screen.number(coach.pb, 0)
                        color: theme.accent
                        font.family: theme.mono
                        font.pixelSize: 30
                        font.weight: 600
                    }
                    Text {
                        Layout.alignment: Qt.AlignRight
                        text: "personal best"
                        color: theme.dim
                        font.family: theme.mono
                        font.pixelSize: 9
                        font.letterSpacing: 1.0
                    }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 42

                Rectangle {
                    id: road
                    width: parent.width
                    height: 7
                    radius: 3
                    color: theme.border
                    anchors.top: parent.top
                    Rectangle {
                        width: road.width * Math.min(1, screen.number(coach.avgWpm, 2) / 150)
                        height: parent.height
                        radius: 3
                        color: theme.accent
                        Behavior on width { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                    }
                }

                Repeater {
                    model: [40, 60, 80, 100, 120, 150]
                    Item {
                        width: 40
                        height: 26
                        x: Math.min(road.width - width, Math.max(0, road.width * modelData / 150 - width / 2))
                        y: 11
                        Rectangle {
                            width: 1
                            height: 5
                            x: parent.width / 2
                            color: screen.number(coach.avgWpm, 0) >= modelData ? theme.accent : theme.border
                        }
                        Text {
                            anchors.top: parent.top
                            anchors.topMargin: 7
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: modelData
                            color: screen.number(coach.avgWpm, 0) >= modelData ? theme.muted : theme.dim
                            font.family: theme.mono
                            font.pixelSize: 9
                        }
                    }
                }
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 3
                columnSpacing: 10
                rowSpacing: 10

                MetricCard {
                    Layout.fillWidth: true
                    compact: true
                    label: "Personal best"
                    value: screen.number(coach.pb, 0)
                    sub: "any recorded run"
                }
                MetricCard {
                    Layout.fillWidth: true
                    compact: true
                    label: "Accuracy"
                    value: screen.number(coach.accuracy, 1) + "%"
                    sub: "30-day average"
                    valueColor: coach.accuracy > 0 && coach.accuracy < 97 ? theme.error : theme.text
                }
                MetricCard {
                    Layout.fillWidth: true
                    compact: true
                    label: "Consistency"
                    value: screen.number(coach.consistency, 0) + "%"
                    sub: "steadiness"
                }
                MetricCard {
                    Layout.fillWidth: true
                    compact: true
                    label: "Streak"
                    value: (coach.streak || 0) + "d"
                    sub: "days in a row"
                }
                MetricCard {
                    Layout.fillWidth: true
                    compact: true
                    label: "Today"
                    value: (coach.todayMinutes || 0) + "m"
                    sub: "of " + (coach.dailyGoal || 25) + " min goal"
                }
                MetricCard {
                    Layout.fillWidth: true
                    compact: true
                    label: "Since PB"
                    value: screen.number(coach.daysSincePb, 0) + "d"
                    sub: coach.plateau ? "time to change something" : "still moving"
                    valueColor: coach.plateau ? theme.accent : theme.text
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 178
                radius: theme.radius > 0 ? theme.radius : 10
                color: theme.panel
                border.width: 1
                border.color: theme.border

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 6

                    RowLayout {
                        Layout.fillWidth: true
                        Text { text: "TREND"; color: theme.dim; font.family: theme.mono; font.pixelSize: 9; font.letterSpacing: 1.3 }
                        Item { Layout.fillWidth: true }
                        Text { text: trend.length > 0 ? trend.length + " active days" : "no data yet"; color: theme.dim; font.family: theme.mono; font.pixelSize: 9 }
                    }

                    TrendChart {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        points: screen.trend
                        lineColor: theme.accent
                        gridColor: theme.border
                        visible: screen.trend.length >= 2
                    }

                    Text {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        visible: screen.trend.length < 2
                        text: "Two days of testing will draw a line here."
                        color: theme.dim
                        font.family: theme.sans
                        font.pixelSize: 12
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 16

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 232
                    radius: theme.radius > 0 ? theme.radius : 10
                    color: theme.panel
                    border.width: 1
                    border.color: theme.border

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 16
                        spacing: 8

                        Text { text: "WEAK KEYS"; color: theme.dim; font.family: theme.mono; font.pixelSize: 9; font.letterSpacing: 1.3 }
                        Text {
                            text: screen.weak.length > 0 ? "the next drill uses these" : "nothing slow enough to call out"
                            color: theme.muted
                            font.family: theme.sans
                            font.pixelSize: 11
                        }
                        Repeater {
                            model: screen.weak
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 10
                                Rectangle {
                                    width: 30
                                    height: 30
                                    radius: 6
                                    color: "#22222a"
                                    border.width: 1
                                    border.color: theme.border
                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData
                                        color: theme.accent
                                        font.family: theme.mono
                                        font.pixelSize: 14
                                        font.weight: 600
                                    }
                                }
                                ColumnLayout {
                                    spacing: 1
                                    Text {
                                        text: screen.keys[modelData] ? Math.round(screen.keys[modelData].emaMs) + " ms" : "no timing"
                                        color: theme.text
                                        font.family: theme.mono
                                        font.pixelSize: 11
                                    }
                                    Text {
                                        text: screen.keys[modelData]
                                              ? Math.round(100 * screen.keys[modelData].misses
                                                           / Math.max(1, screen.keys[modelData].hits + screen.keys[modelData].misses)) + "% missed"
                                              : ""
                                        color: theme.dim
                                        font.family: theme.sans
                                        font.pixelSize: 10
                                    }
                                }
                                Item { Layout.fillWidth: true }
                            }
                        }
                        Item { Layout.fillHeight: true }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 232
                    radius: theme.radius > 0 ? theme.radius : 10
                    color: theme.panel
                    border.width: 1
                    border.color: theme.border

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 16
                        spacing: 10
                        RowLayout {
                            Layout.fillWidth: true
                            Text { text: "KEYBOARD"; color: theme.dim; font.family: theme.mono; font.pixelSize: 9; font.letterSpacing: 1.3 }
                            Item { Layout.fillWidth: true }
                            Text { text: "accent = slow · red = errors"; color: theme.dim; font.family: theme.mono; font.pixelSize: 9 }
                        }
                        KeyboardMap {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.fillWidth: true
                            stats: screen.keys
                            keySize: 31
                            gap: 3
                        }
                        Item { Layout.fillHeight: true }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 16

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 232
                    radius: theme.radius > 0 ? theme.radius : 10
                    color: theme.panel
                    border.width: 1
                    border.color: theme.border

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 16
                        spacing: 8
                        RowLayout {
                            Layout.fillWidth: true
                            Text { text: "PRACTICE CALENDAR"; color: theme.dim; font.family: theme.mono; font.pixelSize: 9; font.letterSpacing: 1.3 }
                            Item { Layout.fillWidth: true }
                            Text { text: "12 weeks"; color: theme.dim; font.family: theme.mono; font.pixelSize: 9 }
                        }
                        Grid {
                            columns: 12
                            rows: 7
                            flow: Grid.TopToBottom
                            columnSpacing: 4
                            rowSpacing: 4
                            Repeater {
                                model: 84
                                Rectangle {
                                    width: 14
                                    height: 14
                                    radius: 3
                                    color: screen.cellColor(screen.dayMinutes(index))
                                    border.width: screen.dayMinutes(index) > 0 ? 0 : 1
                                    border.color: theme.border
                                }
                            }
                        }
                        Item { Layout.fillHeight: true }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 232
                    radius: theme.radius > 0 ? theme.radius : 10
                    color: theme.panel
                    border.width: 1
                    border.color: theme.border

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 16
                        spacing: 6
                        Text { text: "TODAY'S PLAN"; color: theme.dim; font.family: theme.mono; font.pixelSize: 9; font.letterSpacing: 1.3 }
                        Repeater {
                            model: backend.plan
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                Text {
                                    text: (index + 1 < 10 ? "0" : "") + (index + 1)
                                    color: theme.dim
                                    font.family: theme.mono
                                    font.pixelSize: 9
                                }
                                Text {
                                    Layout.fillWidth: true
                                    text: modelData.title + " · " + modelData.minutes + "m"
                                    color: theme.muted
                                    font.family: theme.sans
                                    font.pixelSize: 11
                                    elide: Text.ElideRight
                                }
                                ActionButton {
                                    label: "Start"
                                    kind: "quiet"
                                    onClicked: backend.startPlanBlock(index)
                                }
                            }
                        }
                        Item { Layout.fillHeight: true }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 104
                radius: theme.radius > 0 ? theme.radius : 10
                color: theme.panel
                border.width: 1
                border.color: theme.border

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 6
                    RowLayout {
                        Layout.fillWidth: true
                        Text { text: "RECENT"; color: theme.dim; font.family: theme.mono; font.pixelSize: 9; font.letterSpacing: 1.3 }
                        Item { Layout.fillWidth: true }
                        Text {
                            text: records.length > 0 ? "PB book: " + records.map(function(r) { return r.modeKey + " " + Math.round(r.wpm); }).join("  ·  ") : ""
                            color: theme.dim
                            font.family: theme.mono
                            font.pixelSize: 9
                            elide: Text.ElideRight
                            Layout.maximumWidth: 620
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: screen.recent.length === 0
                        text: "No tests yet. The first one is the baseline."
                        color: theme.dim
                        font.family: theme.sans
                        font.pixelSize: 11
                    }
                    Repeater {
                        model: screen.recent.slice(0, 2)
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10
                            Text { text: screen.shortDate(modelData.date); color: theme.dim; font.family: theme.mono; font.pixelSize: 10; Layout.preferredWidth: 58 }
                            Text { text: modelData.label || modelData.modeKey; color: theme.muted; font.family: theme.mono; font.pixelSize: 10; Layout.preferredWidth: 130; elide: Text.ElideRight }
                            Text { text: screen.number(modelData.wpm, 0) + " wpm"; color: theme.text; font.family: theme.mono; font.pixelSize: 11; Layout.preferredWidth: 74 }
                            Text { text: screen.number(modelData.accuracy, 1) + "%"; color: modelData.accuracy < 97 ? theme.error : theme.muted; font.family: theme.mono; font.pixelSize: 10; Layout.preferredWidth: 56 }
                            Text { text: modelData.pb ? "PB" : ""; color: theme.accent; font.family: theme.mono; font.pixelSize: 9 }
                            Item { Layout.fillWidth: true }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 112
                radius: theme.radius > 0 ? theme.radius : 10
                color: theme.panel
                border.width: 1
                border.color: theme.border

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 14

                    ColumnLayout {
                        spacing: 5
                        Text { text: "SETTINGS"; color: theme.dim; font.family: theme.mono; font.pixelSize: 9; font.letterSpacing: 1.3 }
                        RowLayout {
                            spacing: 6
                            Text { text: "daily goal"; color: theme.muted; font.family: theme.sans; font.pixelSize: 11 }
                            Repeater {
                                model: [15, 25, 45, 60]
                                ChoicePill {
                                    label: modelData + "m"
                                    selected: backend.dailyGoal === modelData
                                    onClicked: backend.dailyGoal = modelData
                                }
                            }
                        }
                        Text {
                            text: backend.storagePath
                            color: theme.dim
                            font.family: theme.mono
                            font.pixelSize: 9
                            elide: Text.ElideMiddle
                            Layout.maximumWidth: 420
                        }
                    }
                    Item { Layout.fillWidth: true }
                    ColumnLayout {
                        spacing: 6
                        ActionButton {
                            label: "Export data"
                            kind: "ghost"
                            onClicked: backend.exportData()
                        }
                        ActionButton {
                            label: screen.confirmReset ? "Click again to erase" : "Reset history"
                            kind: "quiet"
                            onClicked: {
                                if (screen.confirmReset) {
                                    backend.resetProgress();
                                    screen.confirmReset = false;
                                } else {
                                    screen.confirmReset = true;
                                    resetTimer.restart();
                                }
                            }
                        }
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                Layout.topMargin: 2
                text: "150 WPM is roughly the top 0.1% of typists. No accounts, no network: this file is yours. Accuracy opens each gate; speed is the reward."
                color: theme.dim
                font.family: theme.sans
                font.pixelSize: 10
                wrapMode: Text.WordWrap
            }
        }
    }

    Timer {
        id: resetTimer
        interval: 3500
        onTriggered: screen.confirmReset = false
    }
}
