import QtQuick

// The road to 150: one honest horizontal meter from 0 to 150 WPM, filled to the
// recent average, with the six level gates marked and the personal best flagged.
Item {
    id: road
    property real avg: 0
    property real best: 0
    property int level: 0
    property string levelName: ""
    property var gates: [40, 60, 80, 100, 120, 150]
    property var names: ["Foundation", "Fluency", "Speed", "Fast", "Elite", "Record"]

    function pct(v) { return Math.max(0, Math.min(1, v / 150)); }
    function percentile(v) {
        if (v >= 150) return "top 0.1%";
        if (v >= 120) return "top 0.5%";
        if (v >= 100) return "top 1–2%";
        if (v >= 80) return "fast";
        if (v >= 60) return "above average";
        if (v >= 40) return "about average";
        return "building up";
    }

    implicitHeight: 54

    // Track.
    Rectangle {
        id: track
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 6
        height: 10
        radius: 5
        color: theme.track
        border.width: 1
        border.color: theme.borderSoft

        Rectangle {
            anchors.left: parent.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: parent.width * road.pct(road.avg)
            radius: parent.radius
            color: theme.accent
            Behavior on width { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
        }
    }

    // Personal-best caret.
    Rectangle {
        visible: road.best > 0
        width: 2
        height: 16
        radius: 1
        color: theme.text
        x: track.x + track.width * road.pct(road.best) - 1
        y: track.y - 3
    }

    // Gate ticks + labels.
    Repeater {
        model: road.gates
        Item {
            property real gx: track.x + track.width * road.pct(modelData)
            Rectangle {
                x: parent.gx - 0.5
                y: track.y - 2
                width: 1
                height: 14
                color: road.avg >= modelData ? theme.accent : theme.border
            }
            Text {
                x: Math.min(Math.max(parent.gx - width / 2, 0), track.width - width)
                y: track.y + 18
                text: modelData
                color: road.avg >= modelData ? theme.muted : theme.dim
                font.family: theme.mono
                font.pixelSize: 9
                renderType: Text.NativeRendering
            }
        }
    }

    // Percentile caption, right-aligned above the track.
    Text {
        anchors.right: parent.right
        anchors.bottom: track.top
        anchors.bottomMargin: 4
        text: road.avg > 0 ? road.percentile(road.avg) : ""
        color: theme.dim
        font.family: theme.mono
        font.pixelSize: 10
        renderType: Text.NativeRendering
    }
}
