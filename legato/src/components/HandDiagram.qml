import QtQuick

// A shaded, anatomically-proportioned hand. Colour encodes the finger ROLE
// (same hue on both hands, Okabe–Ito so it stays distinct for colour-blind
// viewers); a small number on each fingertip carries the same information
// without relying on colour. The active finger reaches up toward its key,
// brightens and glows; the rest dim and rest. Idle, the whole hand breathes.
Item {
    id: hand
    property string side: "left"          // left | right
    property string activeFinger: ""       // lp lr lm li ri rm rr rp thumb
    property real press: 0                  // 0 rest .. 1 reaching/pressing
    property real lean: 0                   // -1..1 horizontal lean toward the key
    property bool reduceMotion: false
    property real unit: 1.0

    implicitWidth: 150 * unit
    implicitHeight: 210 * unit

    // Okabe–Ito role palette — colour = finger, mirrored across hands.
    function roleColor(id) {
        switch (id) {
        case "lp": case "rp": return "#3390d8";   // pinky  (blue, lifted a touch for dark UI)
        case "lr": case "rr": return "#1bb089";   // ring   (bluish-green)
        case "lm": case "rm": return "#e8a33c";   // middle (orange)
        case "li": case "ri": return "#e8663c";   // index  (vermillion)
        case "thumb": return "#9aa0a6";           // thumb  (neutral)
        default: return theme.dim;
        }
    }
    function glyphFor(id) {
        switch (id) {
        case "lp": case "rp": return "1";
        case "lr": case "rr": return "2";
        case "lm": case "rm": return "3";
        case "li": case "ri": return "4";
        case "thumb": return "T";
        default: return "";
        }
    }
    function isActive(id) { return hand.activeFinger === id; }

    // Finger geometry (left hand, pinky→index); mirrored for the right. Lengths
    // and widths follow real proportion (middle longest, pinky shortest/outer),
    // and the knuckles sit on a gentle arc.
    // tipY = fingertip top; every finger runs down to y≈164, tucking into the
    // palm so the hand reads as one piece. Outer fingers are shorter (higher tip
    // number, lower reach); the middle is longest.
    readonly property real fingerFoot: 164
    readonly property var leftFingers: [
        { id: "lp", x: 15, w: 21, tipY: 96 },
        { id: "lr", x: 40, w: 24, tipY: 56 },
        { id: "lm", x: 69, w: 26, tipY: 42 },
        { id: "li", x: 99, w: 25, tipY: 62 }
    ]
    readonly property var rightFingers: [
        { id: "ri", x: 26, w: 25, tipY: 62 },
        { id: "rm", x: 56, w: 26, tipY: 42 },
        { id: "rr", x: 86, w: 24, tipY: 56 },
        { id: "rp", x: 114, w: 21, tipY: 96 }
    ]
    readonly property var fingers: side === "left" ? leftFingers : rightFingers

    // Idle breathing.
    property real breath: 0
    SequentialAnimation on breath {
        running: hand.activeFinger === "" && !hand.reduceMotion
        loops: Animation.Infinite
        NumberAnimation { to: 1; duration: 1400; easing.type: Easing.InOutSine }
        NumberAnimation { to: 0; duration: 1400; easing.type: Easing.InOutSine }
    }

    Item {
        anchors.fill: parent
        transform: [
            Scale { xScale: hand.unit; yScale: hand.unit },
            Translate { y: -hand.breath * 2.0 }
        ]

        // Palm — a soft shaded mound.
        Rectangle {
            x: 8; y: 150; width: 134; height: 56
            radius: 26
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.09) }
                GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.03) }
            }
            border.width: 1
            border.color: theme.border
        }
        Rectangle {
            x: 32; y: 198; width: 86; height: 24; radius: 12
            color: Qt.rgba(1, 1, 1, 0.04)
            border.width: 1; border.color: theme.borderSoft
        }

        // Thumb on the inner edge.
        Item {
            property bool on: hand.isActive("thumb")
            width: 26; height: 48
            x: hand.side === "left" ? 116 : 8
            y: 150 + (parent && on ? -hand.press * 5 : 0)
            rotation: hand.side === "left" ? 32 : -32
            opacity: hand.activeFinger === "" ? 0.82 : (on ? 1.0 : 0.38)
            Behavior on opacity { NumberAnimation { duration: 150 } }
            Rectangle {
                anchors.fill: parent
                radius: 13
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.lighter(hand.roleColor("thumb"), 1.35) }
                    GradientStop { position: 1.0; color: hand.roleColor("thumb") }
                }
                border.width: parent.on ? 2 : 0
                border.color: Qt.lighter(hand.roleColor("thumb"), 1.4)
            }
        }

        // Fingers.
        Repeater {
            model: hand.fingers
            Item {
                id: fingerItem
                property bool on: hand.isActive(modelData.id)
                property color col: hand.roleColor(modelData.id)
                width: modelData.w
                height: hand.fingerFoot - modelData.tipY
                x: modelData.x + (on ? hand.lean * 10 : 0)
                y: modelData.tipY - (on ? hand.press * 12 : 0)
                opacity: hand.activeFinger === "" ? 0.9 : (on ? 1.0 : 0.34)
                Behavior on opacity { NumberAnimation { duration: 150 } }
                Behavior on x { enabled: !hand.reduceMotion; NumberAnimation { duration: 120 } }
                Behavior on y { enabled: !hand.reduceMotion; NumberAnimation { duration: 120 } }

                // Soft glow halo under the active fingertip.
                Rectangle {
                    visible: fingerItem.on
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: -10
                    width: parent.width + 18
                    height: width
                    radius: width / 2
                    color: "transparent"
                    border.width: 3
                    border.color: Qt.rgba(fingerItem.col.r, fingerItem.col.g, fingerItem.col.b,
                                          0.18 + 0.5 * hand.press)
                }

                // The finger capsule, vertically shaded.
                Rectangle {
                    anchors.fill: parent
                    radius: parent.width / 2
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.lighter(fingerItem.col, 1.4) }
                        GradientStop { position: 0.55; color: fingerItem.col }
                        GradientStop { position: 1.0; color: Qt.darker(fingerItem.col, 1.15) }
                    }
                    border.width: fingerItem.on ? 1.5 : 0
                    border.color: Qt.lighter(fingerItem.col, 1.5)

                    // Nail cap.
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 5
                        width: parent.width * 0.62
                        height: parent.width * 0.52
                        radius: width / 2
                        color: Qt.rgba(1, 1, 1, 0.28)
                    }
                    // Two knuckle creases.
                    Rectangle { anchors.horizontalCenter: parent.horizontalCenter
                        y: parent.width * 0.9; width: parent.width * 0.82; height: 1.5; radius: 1
                        color: Qt.rgba(0, 0, 0, 0.16) }
                    Rectangle { anchors.horizontalCenter: parent.horizontalCenter
                        y: parent.width * 1.7; width: parent.width * 0.82; height: 1.5; radius: 1
                        color: Qt.rgba(0, 0, 0, 0.16) }
                }

                // Fingertip number — the colour-free redundant channel.
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: parent.height + 2
                    text: hand.glyphFor(modelData.id)
                    color: fingerItem.on ? fingerItem.col : theme.dim
                    font.family: theme.mono
                    font.pixelSize: 9
                    font.weight: Font.DemiBold
                }
            }
        }
    }
}
