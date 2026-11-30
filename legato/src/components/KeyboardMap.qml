import QtQuick

// One QWERTY map that does double duty: it highlights the key a lesson is
// demonstrating, and — in heat mode — colours every key from red (slow) to
// green (fast) by the trainer's confidence, so the Progress screen shows where
// the hands are strong at a glance.
Item {
    id: kb
    property string highlightKey: ""       // physical key, e.g. "a", ",", "space"
    property bool heat: false
    property var stats: ({})                // key -> { confidence, samples, ... }
    property real keySize: 26
    property real spacing: 4
    property bool showNumbers: false

    readonly property var rows: showNumbers
        ? [["1","2","3","4","5","6","7","8","9","0"],
           ["q","w","e","r","t","y","u","i","o","p"],
           ["a","s","d","f","g","h","j","k","l",";"],
           ["z","x","c","v","b","n","m",",",".","/"]]
        : [["q","w","e","r","t","y","u","i","o","p"],
           ["a","s","d","f","g","h","j","k","l",";"],
           ["z","x","c","v","b","n","m",",",".","/"]]

    implicitWidth: 10 * keySize + 9 * spacing
    implicitHeight: (rows.length + 1) * keySize + rows.length * spacing

    function heatColor(k) {
        var s = stats ? stats[k] : undefined;
        if (!s || (s.samples || 0) < 2)
            return theme.track;
        var c = Math.max(0, Math.min(1.1, s.confidence || 0)) / 1.1;
        // red (#cc3b3b) -> amber -> green (#60d788)
        var lo = Qt.rgba(0.80, 0.23, 0.23, 1);
        var mid = Qt.rgba(0.94, 0.70, 0.37, 1);
        var hi = Qt.rgba(0.38, 0.84, 0.53, 1);
        var col = c < 0.5 ? Qt.rgba(lo.r + (mid.r - lo.r) * c * 2,
                                    lo.g + (mid.g - lo.g) * c * 2,
                                    lo.b + (mid.b - lo.b) * c * 2, 1)
                          : Qt.rgba(mid.r + (hi.r - mid.r) * (c - 0.5) * 2,
                                    mid.g + (hi.g - mid.g) * (c - 0.5) * 2,
                                    mid.b + (hi.b - mid.b) * (c - 0.5) * 2, 1);
        return Qt.rgba(col.r, col.g, col.b, 0.82);
    }

    Column {
        spacing: kb.spacing
        anchors.horizontalCenter: parent.horizontalCenter

        Repeater {
            model: kb.rows
            Row {
                spacing: kb.spacing
                anchors.horizontalCenter: parent.horizontalCenter
                property int rowIndex: index
                Repeater {
                    model: modelData
                    Rectangle {
                        property bool lit: kb.highlightKey.toLowerCase() === String(modelData)
                        width: kb.keySize
                        height: kb.keySize
                        radius: 6
                        color: lit ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.18)
                                   : (kb.heat ? kb.heatColor(String(modelData)) : theme.panelHi)
                        border.width: lit ? 2 : 1
                        border.color: lit ? theme.accent : theme.borderSoft
                        Behavior on color { ColorAnimation { duration: 140 } }

                        Text {
                            anchors.centerIn: parent
                            text: String(modelData).toUpperCase()
                            color: lit ? theme.accent
                                       : (kb.heat ? Qt.rgba(0, 0, 0, 0.72) : theme.muted)
                            font.family: theme.mono
                            font.pixelSize: 11
                            font.weight: lit ? Font.DemiBold : Font.Normal
                            renderType: Text.NativeRendering
                        }
                    }
                }
            }
        }

        // Space bar.
        Rectangle {
            id: spaceKey
            property bool lit: kb.highlightKey === "space" || kb.highlightKey === " "
            width: kb.keySize * 5
            height: kb.keySize
            radius: 6
            anchors.horizontalCenter: parent.horizontalCenter
            color: lit ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.18) : theme.panelHi
            border.width: lit ? 2 : 1
            border.color: lit ? theme.accent : theme.borderSoft
            Behavior on color { ColorAnimation { duration: 140 } }
            Text {
                anchors.centerIn: parent
                text: "space"
                color: spaceKey.lit ? theme.accent : theme.dim
                font.family: theme.mono
                font.pixelSize: 10
                renderType: Text.NativeRendering
            }
        }
    }
}
