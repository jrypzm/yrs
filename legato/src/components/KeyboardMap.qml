import QtQuick

Column {
    id: map
    property var stats: ({})
    property real keySize: 36
    property real gap: 4
    property color panelColor: theme.panel
    property color accentColor: theme.accent
    property color errorColor: theme.error
    property color borderColor: theme.border
    property color textColor: theme.text

    spacing: 4

    function mix(base, overlay, amount) {
        var t = Math.max(0, Math.min(1, amount));
        return Qt.rgba(base.r + (overlay.r - base.r) * t,
                       base.g + (overlay.g - base.g) * t,
                       base.b + (overlay.b - base.b) * t,
                       1.0);
    }

    function keyColor(key) {
        var entry = map.stats[key];
        if (!entry)
            return map.panelColor;
        var weakness = Number(entry.weakness);
        var hits = Number(entry.hits);
        var misses = Number(entry.misses);
        if (!isFinite(weakness))
            weakness = 0;
        var missRate = hits + misses > 0 ? misses / (hits + misses) : 0;
        var heat = Math.max(0, Math.min(1, (weakness - 0.95) / 1.1));
        var errorHeat = Math.max(0, Math.min(1, (missRate - 0.02) / 0.16));
        if (heat <= 0 && errorHeat <= 0)
            return map.panelColor;
        var base = mix(map.panelColor, map.accentColor, heat * 0.85);
        return mix(base, map.errorColor, errorHeat * 0.75);
    }

    Repeater {
        model: [
            ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"],
            ["a", "s", "d", "f", "g", "h", "j", "k", "l", ";"],
            ["z", "x", "c", "v", "b", "n", "m", ",", ".", "/"]
        ]

        Row {
            id: keyRow
            property var rowKeys: modelData
            spacing: map.gap

            Repeater {
                model: keyRow.rowKeys

                Rectangle {
                    width: map.keySize
                    height: map.keySize
                    radius: 6
                    color: map.keyColor(modelData)
                    border.width: 1
                    border.color: map.stats[modelData] ? "transparent" : map.borderColor
                    Text {
                        anchors.centerIn: parent
                        text: modelData
                        color: map.textColor
                        font.family: theme.mono
                        font.pixelSize: 12
                        opacity: map.stats[modelData] ? 0.95 : 0.55
                    }
                }
            }
        }
    }

    Item {
        width: map.keySize * 10 + map.gap * 9
        height: map.keySize
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: map.keySize * 6 + map.gap * 5
            height: map.keySize
            radius: 6
            color: map.keyColor("space")
            border.width: 1
            border.color: map.stats["space"] ? "transparent" : map.borderColor
            Text {
                anchors.centerIn: parent
                text: "space"
                color: map.textColor
                font.family: theme.mono
                font.pixelSize: 11
                opacity: map.stats["space"] ? 0.95 : 0.55
            }
        }
    }
}
