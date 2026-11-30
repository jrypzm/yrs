import QtQuick

// A stylised, colour-coded hand. It is deliberately a diagram, not clip art:
// each finger owns a colour, the active finger dips, and the thumb is drawn on
// the inside edge so left and right are never ambiguous.
Item {
    id: hand
    property string side: "left"
    property string activeFinger: ""
    property real press: 0
    property real scaleFactor: 1
    property color skinColor: "#1a1a20"
    property color outlineColor: theme.border

    implicitWidth: Math.round(190 * scaleFactor)
    implicitHeight: Math.round(154 * scaleFactor)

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
        default: return "#6fc3df";
        }
    }

    function isActive(id) {
        if (hand.activeFinger === "thumb")
            return id === "lt" || id === "rt";
        return hand.activeFinger === id;
    }

    readonly property var fingerSpecs: hand.side === "left"
        ? [
            { id: "lp", x: 44, y: 50, w: 16, h: 42 },
            { id: "lr", x: 68, y: 33, w: 17, h: 56 },
            { id: "lm", x: 92, y: 24, w: 18, h: 65 },
            { id: "li", x: 118, y: 30, w: 18, h: 59 }
        ]
        : [
            { id: "ri", x: 54, y: 30, w: 18, h: 59 },
            { id: "rm", x: 80, y: 24, w: 18, h: 65 },
            { id: "rr", x: 105, y: 33, w: 17, h: 56 },
            { id: "rp", x: 130, y: 50, w: 16, h: 42 }
        ]

    readonly property var thumbSpec: hand.side === "left"
        ? { id: "lt", x: 128, y: 86, w: 18, h: 45, rot: 52 }
        : { id: "rt", x: 44, y: 86, w: 18, h: 45, rot: -52 }

    Item {
        id: art
        width: 190
        height: 154
        scale: hand.scaleFactor
        transformOrigin: Item.TopLeft

        // Wrist and palm sit behind the fingers so the joins disappear.
        Rectangle {
            x: hand.side === "left" ? 74 : 68
            y: 126
            width: 50
            height: 24
            radius: 9
            color: hand.skinColor
            border.width: 1
            border.color: hand.outlineColor
            antialiasing: true
        }

        Rectangle {
            x: hand.side === "left" ? 40 : 50
            y: 80
            width: 100
            height: 58
            radius: 25
            color: hand.skinColor
            border.width: 1
            border.color: hand.outlineColor
            antialiasing: true
        }

        Repeater {
            model: hand.fingerSpecs

            Item {
                x: modelData.x
                y: 0
                width: modelData.w
                height: 140

                Rectangle {
                    id: finger
                    x: 0
                    y: modelData.y + (hand.isActive(modelData.id) ? hand.press * 8 : 0)
                    width: modelData.w
                    height: modelData.h
                    radius: width / 2
                    color: hand.colorFor(modelData.id)
                    opacity: hand.isActive(modelData.id) ? 1 : 0.48
                    antialiasing: true

                    Behavior on y { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 140 } }
                }

                Rectangle {
                    x: finger.x - 4
                    y: finger.y - 4
                    width: finger.width + 8
                    height: finger.width + 8
                    radius: width / 2
                    visible: hand.isActive(modelData.id)
                    color: "transparent"
                    border.width: 2
                    border.color: hand.colorFor(modelData.id)
                    opacity: 0.75
                }
            }
        }

        Item {
            x: hand.thumbSpec.x
            y: hand.thumbSpec.y
            width: hand.thumbSpec.w
            height: hand.thumbSpec.h
            rotation: hand.thumbSpec.rot
            transformOrigin: Item.TopLeft

            Rectangle {
                id: thumb
                width: hand.thumbSpec.w
                height: hand.thumbSpec.h + (hand.isActive("thumb") ? hand.press * 7 : 0)
                radius: width / 2
                color: hand.colorFor("lt")
                opacity: hand.isActive("thumb") ? 1 : 0.48
                antialiasing: true

                Behavior on height { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 140 } }
            }
        }
    }
}
