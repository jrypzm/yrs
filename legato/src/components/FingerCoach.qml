import QtQuick
import QtQuick.Layouts

// The moving part of the coach. It expands the lesson's demo keys into a
// sequence, asks the C++ key map which finger owns each one, and animates the
// press on a pair of hands. The same component runs large in the coach and
// small inside a lesson, so the instruction never contradicts the drill.
Item {
    id: coach
    property var keys: []
    property bool compact: false
    property real press: 0
    property int cursor: 0
    property bool playing: true
    readonly property string current: {
        if (sequence.length === 0)
            return "";
        var at = ((cursor % sequence.length) + sequence.length) % sequence.length;
        return String(sequence[at]);
    }
    readonly property var hint: current.length > 0
                                ? backend.curriculum.fingerHint(keyFor(current))
                                : ({})

    implicitHeight: compact ? 112 : 224

    readonly property real handScale: compact ? 0.58 : 0.9
    readonly property var sequence: buildSequence()

    function buildSequence() {
        var out = [];
        for (var i = 0; i < keys.length; ++i) {
            var token = String(keys[i]);
            if (token === "space" || token === " ") {
                out.push(" ");
                continue;
            }
            for (var j = 0; j < token.length; ++j)
                out.push(token.charAt(j));
        }
        return out;
    }

    function keyFor(value) {
        return value === " " ? "space" : value;
    }

    function replay() {
        cursor = 0;
        pressAnimation.restart();
    }

    onKeysChanged: cursor = 0

    function fingerColor(id) {
        switch (id) {
        case "lp": return "#e879a6";
        case "lr": return "#e8a56f";
        case "lm": return "#ddd06f";
        case "li": return "#7fcf8b";
        case "ri": return "#7fa4e8";
        case "rm": return "#b18ce0";
        case "rr": return "#e08ccb";
        case "rp": return "#e88a8a";
        default: return "#6fc3df";
        }
    }

    readonly property string activeFinger: hint.finger || ""
    readonly property color activeColor: fingerColor(activeFinger)

    SequentialAnimation {
        id: pressAnimation
        running: coach.playing && coach.visible && coach.sequence.length > 0
        loops: Animation.Infinite
        PauseAnimation { duration: 620 }
        NumberAnimation { target: coach; property: "press"; to: 1; duration: 90; easing.type: Easing.OutCubic }
        NumberAnimation { target: coach; property: "press"; to: 0; duration: 150; easing.type: Easing.InCubic }
        PauseAnimation { duration: 900 }
        ScriptAction {
            script: coach.cursor = (coach.cursor + 1) % Math.max(1, coach.sequence.length)
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: coach.compact ? 2 : 10

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: coach.compact ? 2 : 18

            HandDiagram {
                Layout.alignment: Qt.AlignVCenter
                side: "left"
                activeFinger: coach.activeFinger
                press: coach.press
                scaleFactor: coach.handScale
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: coach.compact ? 2 : 7

                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    width: coach.compact ? 42 : 70
                    height: width
                    radius: theme.radius > 0 ? theme.radius : 10
                    color: coach.current.length > 0
                           ? Qt.rgba(coach.activeColor.r, coach.activeColor.g, coach.activeColor.b, 0.16)
                           : "transparent"
                    border.width: 2
                    border.color: coach.current.length > 0 ? coach.activeColor : theme.border

                    Text {
                        anchors.centerIn: parent
                        text: coach.current === " " ? "space" : (coach.current || "·")
                        color: theme.text
                        font.family: theme.mono
                        font.pixelSize: coach.current === " " ? (coach.compact ? 9 : 12)
                                                              : (coach.compact ? 18 : 30)
                        font.weight: 600
                    }
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.maximumWidth: coach.width * 0.5
                    text: coach.hint.fingerName || "Rest on home row"
                    color: coach.activeFinger.length > 0 ? coach.activeColor : theme.muted
                    font.family: theme.mono
                    font.pixelSize: coach.compact ? 9 : 11
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                }

                Text {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.maximumWidth: coach.width * 0.6
                    visible: !coach.compact && coach.hint.shift === true
                    text: "Shift with " + (coach.hint.shiftFingerName || "the other hand")
                    color: theme.dim
                    font.family: theme.sans
                    font.pixelSize: 10
                    horizontalAlignment: Text.AlignHCenter
                }
            }

            HandDiagram {
                Layout.alignment: Qt.AlignVCenter
                side: "right"
                activeFinger: coach.activeFinger
                press: coach.press
                scaleFactor: coach.handScale
            }
        }

        // A quiet map of the three rows. Only the keys in the current demo exist;
        // the target key is outlined, the rest stay dim.
        Column {
            Layout.alignment: Qt.AlignHCenter
            visible: !coach.compact
            spacing: 3

            Repeater {
                model: [
                    ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"],
                    ["a", "s", "d", "f", "g", "h", "j", "k", "l", ";"],
                    ["z", "x", "c", "v", "b", "n", "m", ",", ".", "/"]
                ]

                Row {
                    spacing: 3
                    Repeater {
                        model: modelData
                        Rectangle {
                            width: 26
                            height: 20
                            radius: 4
                            property bool isTarget: String(modelData) === String(coach.hint.base || "")
                            color: isTarget ? Qt.rgba(coach.activeColor.r, coach.activeColor.g, coach.activeColor.b, 0.22)
                                            : "transparent"
                            border.width: 1
                            border.color: isTarget ? coach.activeColor : theme.border
                            Text {
                                anchors.centerIn: parent
                                text: modelData
                                color: parent.isTarget ? theme.text : theme.dim
                                font.family: theme.mono
                                font.pixelSize: 9
                            }
                        }
                    }
                }
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: coach.current === " " ? "thumb · space"
                                             : (coach.hint.shift === true
                                                ? "opposite-hand Shift, then " + coach.hint.fingerName
                                                : coach.hint.fingerName || "")
                color: theme.dim
                font.family: theme.mono
                font.pixelSize: 8
            }
        }
    }
}
