import QtQuick

// One QWERTY map with two jobs. In HEAT mode it colours every key from red
// (slow) to green (fast) for the Progress heatmap. In DEMO mode it teaches a
// single key: a dashed reach-guide grows from the finger's home key to the
// target, the target key depresses and glows in the finger's colour, and a
// ripple fires at the moment of contact — all driven by `press` so it stays
// frame-locked to the hand.
Item {
    id: kb
    property string highlightKey: ""       // physical key, e.g. "a", ",", "space"
    property string homeKey: ""            // the resting key of the active finger
    property color glowColor: theme.accent
    property real press: 0                  // 0..1, synced to the finger press
    property bool reduceMotion: false
    property bool heat: false
    property var stats: ({})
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

    readonly property real colW: 10 * keySize + 9 * spacing
    implicitWidth: colW
    implicitHeight: (rows.length + 1) * keySize + rows.length * spacing

    function keyCenter(ch) {
        ch = String(ch).toLowerCase();
        for (var r = 0; r < rows.length; ++r) {
            var c = rows[r].indexOf(ch);
            if (c >= 0)
                return Qt.point((width - colW) / 2 + c * (keySize + spacing) + keySize / 2,
                                r * (keySize + spacing) + keySize / 2);
        }
        if (ch === " " || ch === "space")
            return Qt.point(width / 2, rows.length * (keySize + spacing) + keySize / 2);
        return Qt.point(-1, -1);
    }

    function heatColor(k) {
        var s = stats ? stats[k] : undefined;
        if (!s || (s.samples || 0) < 2)
            return theme.track;
        var c = Math.max(0, Math.min(1.1, s.confidence || 0)) / 1.1;
        var lo = Qt.rgba(0.80, 0.23, 0.23, 1);
        var mid = Qt.rgba(0.94, 0.70, 0.37, 1);
        var hi = Qt.rgba(0.38, 0.84, 0.53, 1);
        var col = c < 0.5 ? Qt.rgba(lo.r + (mid.r - lo.r) * c * 2, lo.g + (mid.g - lo.g) * c * 2,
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
                Repeater {
                    model: modelData
                    Rectangle {
                        property bool lit: kb.highlightKey.toLowerCase() === String(modelData)
                        property bool home: kb.homeKey.toLowerCase() === String(modelData)
                        width: kb.keySize
                        height: kb.keySize
                        radius: 6
                        y: lit ? kb.press * 2 : 0
                        scale: lit ? 1 - kb.press * 0.05 : 1
                        color: lit ? Qt.rgba(kb.glowColor.r, kb.glowColor.g, kb.glowColor.b, 0.14 + 0.5 * kb.press)
                               : (home ? Qt.rgba(kb.glowColor.r, kb.glowColor.g, kb.glowColor.b, 0.10)
                                  : (kb.heat ? kb.heatColor(String(modelData)) : theme.panelHi))
                        border.width: lit || home ? 2 : 1
                        border.color: lit ? kb.glowColor
                               : (home ? Qt.rgba(kb.glowColor.r, kb.glowColor.g, kb.glowColor.b, 0.4) : theme.borderSoft)
                        Behavior on color { enabled: !kb.reduceMotion; ColorAnimation { duration: 120 } }

                        // F and J homing bumps.
                        Rectangle {
                            visible: String(modelData) === "f" || String(modelData) === "j"
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 4
                            width: parent.width * 0.4; height: 2; radius: 1
                            color: theme.dim
                        }
                        Text {
                            anchors.centerIn: parent
                            text: String(modelData).toUpperCase()
                            color: lit ? kb.glowColor
                                   : (kb.heat ? Qt.rgba(0, 0, 0, 0.72) : (home ? theme.muted : theme.dim))
                            font.family: theme.mono
                            font.pixelSize: 11
                            font.weight: lit ? Font.DemiBold : Font.Normal
                        }
                    }
                }
            }
        }

        Rectangle {
            id: spaceKey
            property bool lit: kb.highlightKey === "space" || kb.highlightKey === " "
            width: kb.keySize * 5
            height: kb.keySize
            radius: 6
            anchors.horizontalCenter: parent.horizontalCenter
            y: lit ? kb.press * 2 : 0
            color: lit ? Qt.rgba(kb.glowColor.r, kb.glowColor.g, kb.glowColor.b, 0.14 + 0.5 * kb.press) : theme.panelHi
            border.width: lit ? 2 : 1
            border.color: lit ? kb.glowColor : theme.borderSoft
            Text {
                anchors.centerIn: parent; text: "space"
                color: spaceKey.lit ? kb.glowColor : theme.dim
                font.family: theme.mono; font.pixelSize: 10
            }
        }
    }

    // Reach guide + glow + ripple overlay. Canvas is cheap here and avoids
    // re-triangulating shapes every frame.
    Canvas {
        id: overlay
        anchors.fill: parent
        visible: kb.highlightKey.length > 0 && !kb.heat
        onPaint: {
            var ctx = getContext("2d");
            ctx.reset();
            ctx.clearRect(0, 0, width, height);
            var t = kb.keyCenter(kb.highlightKey);
            if (t.x < 0) return;
            var g = kb.glowColor;

            // Soft glow behind the target key.
            if (kb.press > 0.02) {
                var rad = kb.keySize * (0.7 + 0.5 * kb.press);
                var grd = ctx.createRadialGradient(t.x, t.y, 2, t.x, t.y, rad);
                grd.addColorStop(0, Qt.rgba(g.r, g.g, g.b, 0.45 * kb.press));
                grd.addColorStop(1, Qt.rgba(g.r, g.g, g.b, 0));
                ctx.fillStyle = grd;
                ctx.beginPath(); ctx.arc(t.x, t.y, rad, 0, Math.PI * 2); ctx.fill();
            }

            // Dashed reach guide, revealed as the finger reaches.
            var h = kb.homeKey.length > 0 ? kb.keyCenter(kb.homeKey) : Qt.point(-1, -1);
            if (h.x >= 0 && !kb.reduceMotion) {
                var f = Math.min(1, kb.press * 1.4);
                var ex = h.x + (t.x - h.x) * f, ey = h.y + (t.y - h.y) * f;
                ctx.setLineDash([4, 4]);
                ctx.strokeStyle = Qt.rgba(g.r, g.g, g.b, 0.55);
                ctx.lineWidth = 2;
                ctx.beginPath(); ctx.moveTo(h.x, h.y); ctx.lineTo(ex, ey); ctx.stroke();
                ctx.setLineDash([]);
            }

            // Contact ripple near the press peak.
            if (kb.press > 0.5 && !kb.reduceMotion) {
                var rp = (kb.press - 0.5) / 0.5;
                ctx.strokeStyle = Qt.rgba(g.r, g.g, g.b, 0.6 * (1 - rp));
                ctx.lineWidth = 2;
                ctx.beginPath(); ctx.arc(t.x, t.y, kb.keySize * (0.4 + rp * 0.9), 0, Math.PI * 2); ctx.stroke();
            }
        }
        Connections {
            target: kb
            function onPressChanged() { overlay.requestPaint() }
            function onHighlightKeyChanged() { overlay.requestPaint() }
            function onHomeKeyChanged() { overlay.requestPaint() }
        }
        Component.onCompleted: requestPaint()
    }
}
