import QtQuick
import QtQuick.Layouts

// The moving part of the coach. It expands a lesson's demo keys into a sequence,
// asks the C++ key map which finger owns each one, and animates the press on a
// pair of hands with the target keycap and a mini keyboard. The same component
// runs large in the Coach and small on the test screen, where `liveKey` pins it
// to the next expected key instead of auto-playing.
Item {
    id: coach
    property var keys: []
    property bool compact: false
    property string liveKey: ""        // when set, show exactly this key (no autoplay)
    property bool playing: true
    property real press: 0
    property int cursor: 0

    readonly property var sequence: buildSequence()
    readonly property string current: liveKey.length > 0
                                      ? liveKey
                                      : (sequence.length > 0
                                         ? String(sequence[((cursor % sequence.length) + sequence.length) % sequence.length])
                                         : "")
    readonly property var hint: current.length > 0
                                ? backend.curriculum.fingerHint(keyFor(current))
                                : ({})

    implicitHeight: compact ? 56 : 232

    function buildSequence() {
        var out = [];
        for (var i = 0; i < keys.length; ++i) {
            var token = String(keys[i]);
            if (token === "space" || token === " ") { out.push(" "); continue; }
            for (var j = 0; j < token.length; ++j) out.push(token.charAt(j));
        }
        return out;
    }
    function keyFor(v) { return v === " " ? "space" : v; }
    function colorFor(id) {
        switch (id) {
        case "lp": return "#e879a6"; case "lr": return "#e8a56f";
        case "lm": return "#ddd06f"; case "li": return "#7fcf8b";
        case "ri": return "#7fa4e8"; case "rm": return "#b18ce0";
        case "rr": return "#e08ccb"; case "rp": return "#e88a8a";
        case "thumb": return "#6fc3df"; default: return theme.dim;
        }
    }
    function activeFor(side) {
        if (current.length === 0) return "";
        var f = hint.finger || "";
        if (f === "thumb") return "thumb";
        var want = side === "left" ? "l" : "r";
        if (f.charAt(0) === want) return f;
        if (hint.shift && hint.shiftFinger && hint.shiftFinger.charAt(0) === want)
            return hint.shiftFinger;
        return "";
    }
    function replay() { cursor = 0; pressAnim.restart(); }

    onKeysChanged: cursor = 0
    onCurrentChanged: pressAnim.restart()
    Component.onCompleted: pressAnim.restart()

    SequentialAnimation {
        id: pressAnim
        NumberAnimation { target: coach; property: "press"; to: 1; duration: 90; easing.type: Easing.OutCubic }
        NumberAnimation { target: coach; property: "press"; to: 0; duration: 170; easing.type: Easing.InCubic }
    }

    Timer {
        interval: 760
        running: coach.playing && coach.liveKey.length === 0 && coach.visible && coach.sequence.length > 1
        repeat: true
        onTriggered: coach.cursor = (coach.cursor + 1) % coach.sequence.length
    }

    // ---- Compact strip (test screen live hint) ----------------------------
    RowLayout {
        visible: coach.compact
        anchors.fill: parent
        spacing: 12

        Rectangle {
            Layout.preferredWidth: 38; Layout.preferredHeight: 38
            radius: 8
            color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.14)
            border.width: 1.5; border.color: theme.accent
            Text {
                anchors.centerIn: parent
                text: coach.current === " " ? "␣" : coach.current.toUpperCase()
                color: theme.accent
                font.family: theme.mono; font.pixelSize: 17; font.weight: Font.DemiBold
            }
        }
        ColumnLayout {
            spacing: 1
            RowLayout {
                spacing: 7
                Rectangle { width: 9; height: 9; radius: 4.5; color: coach.colorFor(coach.hint.finger || "") }
                Text {
                    text: coach.hint.fingerName || "Rest on home row"
                    color: theme.text; font.family: theme.sans; font.pixelSize: 13; font.weight: Font.DemiBold
                }
            }
            Text {
                visible: coach.hint.shift === true
                text: "Hold Shift with " + (coach.hint.shiftFingerName || "the other hand")
                color: theme.muted; font.family: theme.sans; font.pixelSize: 11
            }
        }
        Item { Layout.fillWidth: true }
    }

    // ---- Full demo (coach lesson) -----------------------------------------
    ColumnLayout {
        visible: !coach.compact
        anchors.fill: parent
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 6

            HandDiagram {
                side: "left"
                unit: 0.68
                activeFinger: coach.activeFor("left")
                press: coach.press
                Layout.alignment: Qt.AlignHCenter
            }

            ColumnLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 8
                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    width: 60; height: 60; radius: 12
                    color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.14)
                    border.width: 2; border.color: theme.accent
                    Text {
                        anchors.centerIn: parent
                        text: coach.current === " " ? "␣" : coach.current.toUpperCase()
                        color: theme.accent
                        font.family: theme.mono; font.pixelSize: 26; font.weight: Font.DemiBold
                    }
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: coach.hint.fingerName || "Home row"
                    color: theme.text
                    font.family: theme.sans; font.pixelSize: 13; font.weight: Font.DemiBold
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.maximumWidth: 150
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    visible: coach.hint.shift === true
                    text: "+ " + (coach.hint.shiftFingerName || "opposite pinky") + " on Shift"
                    color: theme.muted
                    font.family: theme.sans; font.pixelSize: 11
                }
            }

            HandDiagram {
                side: "right"
                unit: 0.68
                activeFinger: coach.activeFor("right")
                press: coach.press
                Layout.alignment: Qt.AlignHCenter
            }
        }

        KeyboardMap {
            Layout.alignment: Qt.AlignHCenter
            keySize: 19
            highlightKey: coach.hint.base || ""
        }
    }
}
