import QtQuick
import Pearl

// A plain line. Point at it and it thickens; drag to choose a moment, let go to jump there.
Item {
    id: root
    property real held: -1
    property real line: 2
    property font font: Ink.time
    readonly property real part: held >= 0 ? held : app.duration > 0 ? app.position / app.duration : 0
    height: 24 + 12 + left.height
    Accessible.role: Accessible.Slider
    Accessible.name: "Timeline, " + left.text + " of " + app.clock(app.duration)

    Rectangle {
        id: rail
        y: 12 - height / 2
        width: parent.width
        height: area.containsMouse || root.held >= 0 ? root.line + 4 : root.line
        Behavior on height { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
        color: Ink.faint
        Rectangle { width: parent.width * root.part; height: parent.height; color: app.accent; antialiasing: true
            Behavior on color { ColorAnimation { duration: 320 } } }
    }
    MouseArea {
        id: area
        width: parent.width; height: 24
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        enabled: app.duration > 0
        function at(x) { return Math.max(0, Math.min(1, x / width)) }
        onPressed: (e) => root.held = at(e.x)
        onPositionChanged: (e) => { if (pressed) root.held = at(e.x) }
        onReleased: { app.seek(Math.round(root.held * app.duration)); root.held = -1 }
        onCanceled: root.held = -1
    }
    readonly property int now: Math.floor(root.part * app.duration / 1000)
    Text { id: left; y: 24 + 8; text: app.clock(root.now * 1000); font: root.font; color: Ink.white; renderType: Text.NativeRendering }
    Text { y: 24 + 8; anchors.right: parent.right; text: "−" + app.clock(Math.max(0, Math.floor(app.duration / 1000) - root.now) * 1000); font: root.font; color: Ink.mute; renderType: Text.NativeRendering }
}
