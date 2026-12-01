import QtQuick
import QtQuick.Layouts

// The animated teacher. It expands a lesson's demo keys into a sequence, asks
// the C++ key map which finger owns each one, and plays a phased reach on a
// keyboard-over-hands stage: the finger lifts, a dashed guide grows from its
// home key to the target, the key depresses and glows in the finger's colour,
// then everything returns home. Timing follows the "teach" cadence from the
// research (~1s/key, soft landing, a dwell at the key). On the test screen it
// runs compact and live, pinned to the next expected key.
Item {
    id: coach
    property var keys: []
    property bool compact: false
    property string liveKey: ""
    property bool playing: true
    property real press: 0
    property int cursor: 0
    property bool reduceMotion: backend.reduceMotion

    readonly property var sequence: buildSequence()
    readonly property string current: liveKey.length > 0
                                      ? liveKey
                                      : (sequence.length > 0
                                         ? String(sequence[((cursor % sequence.length) + sequence.length) % sequence.length])
                                         : "")
    readonly property var hint: current.length > 0
                                ? backend.curriculum.fingerHint(keyFor(current))
                                : ({})

    implicitHeight: compact ? 56 : 300

    function isControl(t) {
        t = String(t).toLowerCase();
        return t === "backspace" || t === "enter" || t === "return" || t === "tab"
            || t === "shift" || t === "lshift" || t === "rshift" || t === "capslock"
            || t === "caps" || t === "esc";
    }
    function buildSequence() {
        var out = [];
        for (var i = 0; i < keys.length; ++i) {
            var token = String(keys[i]);
            if (token === "space" || token === " ") { out.push(" "); continue; }
            if (isControl(token)) { out.push(token); continue; }
            for (var j = 0; j < token.length; ++j) out.push(token.charAt(j));
        }
        return out;
    }
    readonly property bool hasControl: {
        for (var i = 0; i < sequence.length; ++i)
            if (isControl(String(sequence[i]))) return true;
        return false;
    }
    function keyFor(v) { return v === " " ? "space" : v; }
    function keycapText() {
        if (hint.label !== undefined) return hint.label;
        return current === " " ? "␣" : current.toUpperCase();
    }
    function roleColor(id) {
        switch (id) {
        case "lp": case "rp": return "#3390d8";
        case "lr": case "rr": return "#1bb089";
        case "lm": case "rm": return "#e8a33c";
        case "li": case "ri": return "#e8663c";
        case "thumb": return "#9aa0a6";
        default: return theme.dim;
        }
    }
    function homeFor(id) {
        switch (id) {
        case "lp": return "a"; case "lr": return "s"; case "lm": return "d"; case "li": return "f";
        case "ri": return "j"; case "rm": return "k"; case "rr": return "l"; case "rp": return ";";
        case "thumb": return "space"; default: return "";
        }
    }
    function activeFor(side) {
        if (current.length === 0) return "";
        var f = hint.finger || "";
        if (f === "thumb") return "thumb";
        var want = side === "left" ? "l" : "r";
        if (f.charAt(0) === want) return f;
        if (hint.shift && hint.shiftFinger && hint.shiftFinger.charAt(0) === want) return hint.shiftFinger;
        return "";
    }
    readonly property color activeColor: roleColor(hint.finger || "")
    function replay() { cursor = 0; pressCycle.restart(); }

    onKeysChanged: cursor = 0
    onCurrentChanged: if (!compact) pressCycle.restart(); else livePulse.restart();

    // Teach cadence: lift+land (OutCubic) → dwell at the key → return (InOutCubic)
    // → rest, then advance.
    SequentialAnimation {
        id: pressCycle
        running: !coach.compact && coach.playing && coach.liveKey.length === 0
                 && coach.visible && coach.sequence.length > 0
        loops: Animation.Infinite
        NumberAnimation { target: coach; property: "press"; to: 1
                          duration: coach.reduceMotion ? 1 : 380; easing.type: Easing.OutCubic }
        PauseAnimation { duration: coach.reduceMotion ? 500 : 160 }
        NumberAnimation { target: coach; property: "press"; to: 0
                          duration: coach.reduceMotion ? 1 : 300; easing.type: Easing.InOutCubic }
        PauseAnimation { duration: 240 }
        ScriptAction { script: coach.cursor = (coach.cursor + 1) % Math.max(1, coach.sequence.length) }
    }
    SequentialAnimation {
        id: livePulse
        NumberAnimation { target: coach; property: "press"; to: 1; duration: 80; easing.type: Easing.OutCubic }
        NumberAnimation { target: coach; property: "press"; to: 0; duration: 220; easing.type: Easing.InCubic }
    }
    Component.onCompleted: if (!compact) pressCycle.restart()

    // ---- Compact strip (test screen live hint) ----------------------------
    RowLayout {
        visible: coach.compact
        anchors.fill: parent
        spacing: 12
        Rectangle {
            Layout.preferredWidth: 38; Layout.preferredHeight: 38
            radius: 8
            color: Qt.rgba(coach.activeColor.r, coach.activeColor.g, coach.activeColor.b, 0.16)
            border.width: 1.5; border.color: coach.activeColor
            Text {
                anchors.centerIn: parent
                text: coach.keycapText()
                color: coach.activeColor
                font.family: theme.mono; font.pixelSize: 17; font.weight: Font.DemiBold
            }
        }
        ColumnLayout {
            spacing: 1
            RowLayout {
                spacing: 7
                Rectangle { width: 9; height: 9; radius: 4.5; color: coach.activeColor }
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

    // ---- Full stage: keyboard above, hands reaching up below --------------
    ColumnLayout {
        visible: !coach.compact
        anchors.fill: parent
        spacing: 2

        KeyboardMap {
            id: demoKeys
            Layout.alignment: Qt.AlignHCenter
            keySize: coach.hasControl ? 15 : 21
            full: coach.hasControl
            highlightKey: coach.hint.base || ""
            homeKey: coach.homeFor(coach.hint.finger || "")
            glowColor: coach.activeColor
            press: coach.press
            reduceMotion: coach.reduceMotion
        }

        Item { Layout.fillHeight: true; Layout.preferredHeight: 4 }

        RowLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignHCenter
            spacing: 2
            HandDiagram {
                side: "left"; unit: 0.62
                activeFinger: coach.activeFor("left")
                press: coach.press; reduceMotion: coach.reduceMotion
                Layout.alignment: Qt.AlignHCenter | Qt.AlignTop
            }
            ColumnLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 5
                Rectangle {
                    Layout.alignment: Qt.AlignHCenter
                    width: 48; height: 48; radius: 11
                    color: Qt.rgba(coach.activeColor.r, coach.activeColor.g, coach.activeColor.b, 0.14)
                    border.width: 2; border.color: coach.activeColor
                    Text {
                        anchors.centerIn: parent
                        text: coach.keycapText()
                        color: coach.activeColor
                        font.family: theme.mono; font.pixelSize: 22; font.weight: Font.DemiBold
                    }
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: coach.hint.fingerName || "Home row"
                    color: theme.text; font.family: theme.sans; font.pixelSize: 12; font.weight: Font.DemiBold
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.maximumWidth: 150
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    visible: coach.hint.shift === true
                    text: "+ " + (coach.hint.shiftFingerName || "opposite pinky") + " on Shift"
                    color: theme.muted; font.family: theme.sans; font.pixelSize: 10
                }
            }
            HandDiagram {
                side: "right"; unit: 0.62
                activeFinger: coach.activeFor("right")
                press: coach.press; reduceMotion: coach.reduceMotion
                Layout.alignment: Qt.AlignHCenter | Qt.AlignTop
            }
        }
    }
}
