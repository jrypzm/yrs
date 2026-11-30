import QtQuick

// A stylised top-down hand, colour-coded by finger. Not clip art: each finger
// owns a colour, the active finger dips and lights up, the others rest dim, and
// the thumb is drawn on the inner edge so left and right are never ambiguous.
Item {
    id: hand
    property string side: "left"          // left | right
    property string activeFinger: ""       // lp lr lm li ri rm rr rp thumb
    property real press: 0                  // 0..1
    property real unit: 1.0                 // scale factor

    // Base canvas is 150 x 200 design units.
    implicitWidth: 150 * unit
    implicitHeight: 200 * unit

    function colorFor(id) {
        switch (id) {
        case "lp": return "#e879a6";
        case "lr": return "#e8a56f";
        case "lm": return "#ddd06f";
        case "li": return "#7fcf8b";
        case "ri": return "#7fa4e8";
        case "rm": return "#b18ce0";
        case "rr": return "#e08ccb";
        case "rp": return "#e88a8a";
        case "thumb": return "#6fc3df";
        default: return theme.dim;
        }
    }
    function isActive(id) { return hand.activeFinger === id; }

    // Finger geometry for the left hand (pinky → index); mirrored for the right.
    readonly property var leftFingers: [
        { id: "lp", x: 16, w: 22, len: 58 },
        { id: "lr", x: 42, w: 24, len: 86 },
        { id: "lm", x: 72, w: 25, len: 100 },
        { id: "li", x: 103, w: 24, len: 82 }
    ]
    readonly property var rightFingers: [
        { id: "ri", x: 23, w: 24, len: 82 },
        { id: "rm", x: 53, w: 25, len: 100 },
        { id: "rr", x: 84, w: 24, len: 86 },
        { id: "rp", x: 112, w: 22, len: 58 }
    ]
    readonly property var fingers: side === "left" ? leftFingers : rightFingers
    readonly property real palmTop: 132

    Item {
        anchors.fill: parent
        transform: Scale { xScale: hand.unit; yScale: hand.unit }

        // Palm.
        Rectangle {
            x: 10; y: hand.palmTop; width: 130; height: 58
            radius: 26
            color: Qt.rgba(1, 1, 1, 0.05)
            border.width: 1
            border.color: theme.border
        }
        // Wrist.
        Rectangle {
            x: 34; y: 182; width: 82; height: 22
            radius: 11
            color: Qt.rgba(1, 1, 1, 0.04)
            border.width: 1
            border.color: theme.borderSoft
        }

        // Thumb, on the inner edge.
        Rectangle {
            property bool on: hand.isActive("thumb")
            width: 26
            height: 46
            radius: 13
            x: hand.side === "left" ? 118 : 6
            y: 150 + (on ? hand.press * 6 : 0)
            rotation: hand.side === "left" ? 34 : -34
            color: hand.colorFor("thumb")
            opacity: on ? 1.0 : 0.42
            border.width: on ? 2 : 0
            border.color: Qt.lighter(hand.colorFor("thumb"), 1.3)
            Behavior on opacity { NumberAnimation { duration: 120 } }
        }

        // Fingers.
        Repeater {
            model: hand.fingers
            Rectangle {
                property bool on: hand.isActive(modelData.id)
                width: modelData.w
                height: modelData.len + (on ? 10 : 0)
                radius: modelData.w / 2
                x: modelData.x
                y: (hand.palmTop + 6) - height + (on ? hand.press * 7 : 0)
                color: hand.colorFor(modelData.id)
                opacity: on ? 1.0 : 0.4
                border.width: on ? 2 : 0
                border.color: Qt.lighter(hand.colorFor(modelData.id), 1.3)
                Behavior on opacity { NumberAnimation { duration: 120 } }
                Behavior on height { NumberAnimation { duration: 90 } }

                // Glow ring on the active fingertip.
                Rectangle {
                    visible: parent.on
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: -7
                    width: parent.width + 12
                    height: width
                    radius: width / 2
                    color: "transparent"
                    border.width: 2
                    border.color: Qt.rgba(hand.colorFor(modelData.id).r,
                                          hand.colorFor(modelData.id).g,
                                          hand.colorFor(modelData.id).b,
                                          0.35 + 0.45 * hand.press)
                }
            }
        }
    }
}
